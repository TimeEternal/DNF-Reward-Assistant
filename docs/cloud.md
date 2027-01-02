# 云端托管

[`cloud/app.py`](../cloud/app.py) 创建 FastAPI 服务，根路径提供 [`static/index.html`](../cloud/static/index.html)（配套文案表 [`static/strings.js`](../cloud/static/strings.js)）单页管理控制台。`CloudRuntime` 在应用 `lifespan` 启动时初始化 [`CloudStorage`](../cloud/storage.py)、进程级共享 `httpx.AsyncClient` 连接池和 APScheduler（统一按 `Asia/Shanghai` 解释定时配置）。客户端在「我的 → 云端定时托管」通过 [`CloudSyncService`](../lib/data/services/cloud_sync_service.dart) 接入。

```mermaid
flowchart TD
  CLI["三端客户端 / Web 控制台"] --> API["FastAPI 路由层 (cloud/app.py)"]
  API --> RT["CloudRuntime (asyncio.Lock + APScheduler)"]
  RT --> POOL["共享连接池 (httpx.AsyncClient: keepalive=20, max=40)"]
  RT --> ENG["同构异步引擎 (cloud/engine.py: STEP_HANDLERS / STEP_REQUEST_BUILDERS)"]
  ENG --> POOL
  RT --> IYUU["分账号战报归组推送 (cloud/iyuu.py)"]
  IYUU --> POOL
  API --> STORE["CloudStorage (validate_activities_payload + _next_expiry_at 快速路径)"]
  RT --> STORE
  STORE --> DISK["asyncio.to_thread 原子 JSON 落盘 (.tmp + os.replace)"]
```

## 客户端与服务端边界

| 接口 | 用途 |
| --- | --- |
| `GET /api/health`、`GET /api/activities` | 公开健康检查与活动规则读取（读取前通过到期快速路径按需清理已过期活动）。发布活动 JSON 时应只含可公开的通用规则。 |
| `POST /api/hosting/sync`、`GET /api/accounts`、`PATCH /api/accounts/{uin}`、`DELETE /api/accounts/{uin}` | 上传同步账号与托管凭据（默认在线实测双通道登录态）、查询脱敏托管列表、更新账号开关/备注/IYUU Token/兑换优先级、取消托管。 |
| `POST /api/accounts/{uin}/check-auth` | 在线探测指定托管账号的官网/心悦与 DNF 助手双通道登录态（支持 90 天授权无感续期并自动回写新 `token`）。 |
| `POST /api/run`、`GET /api/status`、`GET /api/history` | 手动触发单号或全量异步执行、查询定时状态与内存实时进度、查看最近 60 批次历史战报。 |
| `PUT /api/settings`、`PUT /api/activities`、`POST /api/activities/reset`、`POST /api/iyuu/test` | 更新密钥与定时参数、严格校验并发布活动规则、恢复内置默认规则、发送 IYUU 微信测试通知。 |

除公开路由（`/`、`/strings.js`、`/api/health`、`/api/activities`）外，所有管理 API 均通过 `X-API-Key` 请求头并使用 `hmac.compare_digest` 校验密钥。客户端保存服务器地址时只拉取规则，点击「同步凭据并启动托管」才会上传账号信息与 Cookie。API 请求或响应字段变更涉及 `app.py`、客户端 [`CloudSyncService`](../lib/data/services/cloud_sync_service.dart) 和网页控制台时，应同步核对。

## 同构协议引擎与扩展接缝

[`cloud/engine.py`](../cloud/engine.py) 与客户端 Dart 协议层保持完全同构的数据模型、签名算法与扩展注册表：

- **`STEP_REQUEST_BUILDERS` 与 `build_step_request()`**：按规范化步骤类型分发构建 `ams`、`ide`、`ceiba`、`http` 请求。支持完整模板变量（含 `areaName`、`openid`、`access_token`、`appid`、`g_tk` 等），并对 `ceiba.extraData` 及 `http`（`POST` / `PUT` / `PATCH` 且 `bodyType == "json"` 时的结构化对象/数组 `body`）执行 `_interpolate_dynamic` 递归模板替换。
- **`StepExecutionContext` 与 `STEP_HANDLERS`**：封装单步运行所需的 `account`、`activity`、`step`、`client`、`cookie_jar`、`t0`、`timestamp`、`on_sub_log` 及 `ctx.result(...)` 辅助方法，统一注册 `ams`、`ide`、`ide_bind`、`ceiba`、`chronicle`、`helper_act`、`http` 七类异步处理器。`execute_activity_step()` 与 `run_activities_batch()` 均支持传入可选 `step_handlers` 字典覆盖或扩展特定步骤处理器。
- **内存 `CookieJar` 主机缓存与无感续期**：云端 `CookieJar` 同样缓存每个目标域名的合并 Cookie 字典并在写入或吸收响应 `Set-Cookie` 时自动失效；当 `chronicle` 或 `helper_act` 步骤遇到短期助手 `token` 失效时，`run_activities_batch()` 与 `probe_account_auth()` 会调用 `refresh_helper_token_silently()` 自动换取新凭据（校验账号身份一致后通知 `CloudStorage` 持久化）并无缝重试当前步骤。

## 连接池、调度与战报推送

- **`CloudRuntime` 共享 `httpx.AsyncClient` 连接池**：`CloudRuntime.get_http_client()` 懒加载并复用由 `create_shared_http_client()` 创建的异步连接池（`max_keepalive_connections=20`、`max_connections=40`）。定时批次执行、单号手动执行、同步时在线验活以及 IYUU 推送共用该客户端，避免每步新建 TLS 握手开销；FastAPI 关闭时由 `close_http_client()` 统一关闭连接池。
- **串行批次与实时进度**：`CloudRuntime.run_hosted_accounts()` 是定时 Cron 任务和 `POST /api/run` 的共同入口。单个进程通过 `asyncio.Lock` 串行执行批次，逐一处理目标账号，实时将步骤计数、刚获取的奖励列表与最近 40 条滚动日志更新到内存 `runtime.progress` 供控制台轮询，批次完成后写入历史记录。
- **编年 043 与助手活动**：云端编年任务 043 复用与客户端一致的动态资讯菜单、频道、正文读取及 5 秒阅读上报链路；`helper_act` 同样支持服务端可配置 `actions`、`extraParams`、`currencyField`、`remainTimesField`、`directCompleteTaskTypes` 及按托管账号 `exchangePriorities` 执行的截断式优先级兑换。详见[活动规则与执行](activities.md)。
- **分账号 IYUU 微信推送**：[`iyuu.py`](../cloud/iyuu.py) 通过 `group_reports_by_iyuu_token()` 严格按每个托管账号绑定的 IYUU Token 归组格式化战报（未绑定 Token 的账号不推送），全局 `iyuuNotifyMode` 控制推送策略（`always` / `error_only` / `off`）。

## 数据目录与无阻塞原子存储

[`CloudStorage`](../cloud/storage.py) 在 `DATA_DIR` 下管理持久化 JSON（容器内默认 `/data`）。首次启动自动生成随机 `apiKey`，并从 [`default_activities.json`](../cloud/default_activities.json) 初始化有效活动规则。

- **发布前严格 Schema 校验**：`PUT /api/activities` 调用 `validate_activities_payload()` 与 `validate_activity_step()`，校验唯一活动 ID、步骤 `kind` 别名规范化、`delayMs >= 0`、`maxRetries`（`0..10`）、各协议必填字段及 `exchangeCatalog` 唯一 `key`，并在入库前剔除已过期活动。
- **`_next_expiry_at` 到期清理快速路径**：`CloudStorage` 在内存中维护当前规则集的最早截止时刻 `_next_expiry_at`；除每日 `00:01`（`Asia/Shanghai`）定时清理任务外，高频的 `GET /api/activities`、`GET /api/status` 与执行前检查在当前时间尚未到达 `_next_expiry_at` 时直接无锁快速返回，无需重复扫描或写盘。
- **`asyncio.to_thread` 原子 JSON 落盘**：所有运行期变更通过 `_write_json_atomic_async()` 将同步的 `.tmp` 临时文件写入与 `os.replace` 原子重命名卸载到 `asyncio.to_thread` 线程池中执行，保证断电/崩溃文件完整性且不阻塞异步事件循环。

| 文件 | 内容 |
| --- | --- |
| `config.json` | API Key、定时开关与 `scheduleTimes`、随机延迟参数和 `iyuuNotifyMode` 推送模式。 |
| `accounts.json` | 托管账号配置（含默认角色与 `exchangePriorities`）、Cookie、账号级 IYUU Token、在线登录态检测结果与最近运行摘要。 |
| `activities.json` | 当前发布的规则及版本号、`source`（`default` / `custom`）元数据。支持 `expiresAt` 到期自动清理并递增版本号。 |
| `history.json` | 最近 60 个运行批次战报与推送结果。 |

本地调试可使用空的 `cloud/data/dev`（已被 Git 忽略）。首次启动、虚拟环境配置与 API 回归测试步骤见[开发环境](development.md)。
