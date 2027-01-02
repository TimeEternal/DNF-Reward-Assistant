# 活动规则与执行

在「我的」顶部开启「每天自动领取」，点击「领取时间」右侧的时间按钮，可分别选择北京时间的时、分、秒（默认 23:00:00）。客户端到达该时间后依次为已登录的本地账号执行当前启用的活动。定时执行与首页「领取当前账号」共用执行流程，保持当前选中的账号，并分别保存战报。Windows 窗口隐藏到系统托盘时，客户端仍可定时领取。双击托盘图标恢复窗口，右键图标后选「退出」可结束客户端。如果到达领取时间时已有任务或应用稍后恢复，可在当天午夜前补跑。每个账号在配置文件中记录已开始定时执行的日期，重启客户端或调整领取时间后也会沿用当天的记录。

Windows 用户可另外在「我的」开启「开机自动启动」，登录 Windows 后客户端自动驻留系统托盘。本地定时领取由独立的自动领取开关和全局 `dailyClaimTimeSeconds` 设置控制，旧配置缺少该字段时使用 23:00:00。

## 规则校验与执行架构

```mermaid
flowchart TD
  RAW["活动规则 JSON (本地导入 / 云端发布)"] --> VAL["严格 Schema 校验 (validateActivityStepJson / validate_activities_payload)"]
  VAL --> EXP["到期过滤与迁移补全 (expiresAt / UTC+8)"]
  EXP --> RUN["批量调度 (ActivityRunner / run_activities_batch)"]
  RUN --> CTX["执行上下文 (StepExecutionContext)"]
  CTX --> H_DIR["请求构建器 (defaultRequestBuilders / STEP_REQUEST_BUILDERS)"]
  H_DIR --> REQ["AMS / IDE / Ceiba (extraData) / HTTP (bodyJson)"]
  CTX --> H_BIND["IDE 自动绑角 (ide_bind)"]
  CTX --> H_CHR["编年有礼 4.0 (chronicle + 043 资讯阅读)"]
  CTX --> H_ACT["助手通用活动 (helper_act + 截断式优先级兑换)"]
```

[`activity_models.dart`](../lib/domain/models/activity_models.dart) 定义 `ActivityConfig` 和 `ActivityStep`。活动拥有稳定的 `id`、分类、启用状态、可选截止时间 `expiresAt`（`YYYY-MM-DD` 或 ISO 时间，按北京时间 `UTC+8` 解释，留空表示长期有效）和有序步骤。每个步骤按 `StepKind` 选择对应的类型化配置，当前支持 `ams`、`ide`、`ide_bind`、`ceiba`、`chronicle`、`helper_act` 和 `http` 七种协议。结果模型、设置默认值及旧 JSON 的兼容读取见 [`run_models.dart`](../lib/domain/models/run_models.dart)。

新增或下线具体限时活动优先只维护服务端 [`cloud/default_activities.json`](../cloud/default_activities.json)，客户端与云端引擎只扩充通用协议能力；玩家的兑换优先级偏好按账号保存在 `AccountProfile.exchangePriorities`，云端下发更新规则时不会覆盖，同步云端托管时随账号配置一并上传。

到期活动会在启动加载、云端/JSON 导入、执行前、应用恢复前台及后台定时器触发时自动清理并写回配置；旧版未带 `expiresAt` 字段但标题含 `(12.23止)` 等截止标记的活动会在升级迁移或兼容导入时通过 `inferActivityExpiresAtFromName()` 自动补全截止日期。采集页的内置活动入口也会自动隐藏已过期条目。

## 活动 JSON Schema 严格校验

客户端导入（`parseAndValidateActivitiesPayload` / `validateActivityStepJson`，位于 [`activity_models.dart`](../lib/domain/models/activity_models.dart)）与云端规则发布（`validate_activities_payload` / `validate_activity_step`，位于 [`cloud/storage.py`](../cloud/storage.py)）执行一致的 Schema 校验，不合法时立即返回可定位到具体活动与步骤的中文诊断错误：

- **顶层载荷结构**：支持活动数组 `[...]` 或包含 `activities` 数组的对象 `{"activities": [...]}`；列表不能为空，每项必须包含非空字符串 `id`、`name` 与数组 `steps`，且活动 `id` 在同一载荷内不得重复；若包含 `expiresAt`，必须符合 `YYYY-MM-DD` 或合法 ISO-8601 日期时间。
- **步骤公共约束**：
  - `id`、`name` 必填且去除首尾空白后非空；
  - `kind` 必须属于已知协议类型（通过 `StepKind.tryFromWire` / `normalize_step_kind` 解析，兼容 `ide_bind` / `idebind` 与 `helper_act` / `helperact` 写法）；
  - `delayMs`（可选）：必须为非负有限整数（`delayMs >= 0`），用于覆盖单步执行后的等待时长；
  - `maxRetries`（可选）：必须为 `0..10` 范围内的整数（`0 <= maxRetries <= 10`），用于覆盖频控退避重试上限。
- **各协议分段必填校验**：

| `kind` | 分段键名 | 严格校验规则 |
| --- | --- | --- |
| `ams` | `ams` | 必须为对象，且包含非空 `iActivityId`、`iFlowId` |
| `ide` | `ide` | 必须为对象，且包含非空 `iChartId`、`sIdeToken` |
| `ide_bind` | `ideBind` | 必须为对象，且包含非空 `queryChartId`、`queryToken`、`commitChartId`、`commitToken` |
| `ceiba` | `ceiba` | 必须为对象，且包含非空 `actId`、`flowId` |
| `chronicle` | `chronicle` | 可选；若存在则必须为对象（支持 `reportBehaviors`、`claimTasks`、`claimSign`、`claimLevelRewards` 布尔开关） |
| `helper_act` | `helperAct` | 必须为对象且包含非空 `activityId`；若提供 `exchangeCatalog`，必须为对象数组，每项须含非空 `key` 与 `label` 且 `key` 不可重复 |
| `http` | `http` | 必须为对象，且 `url` 为带主机名的合法 `http://` 或 `https://` 地址 |

## 模板变量插值、`ceiba.extraData` 与结构化 `http.bodyJson`

在 [`ams_engine.dart`](../lib/data/services/ams_engine.dart) 与 [`cloud/engine.py`](../cloud/engine.py) 的请求构建阶段，`ams`、`ide`、`ceiba`、`http` 共用同一套 `{{变量名}}` 模板插值上下文：

- **支持变量**：`uin`、`area`、`areaId`、`areaName`、`roleId`、`roleName`、`skey`、`p_skey`、`openid`、`access_token`、`appid`、`g_tk`、`timestamp`。其中 `openid` 与 `access_token` 优先取目标域 Cookie，缺失时自动回退至 `account.helperAuth` 保存的 90 天授权凭据；`appid` 默认回退至 `101491592`。
- **心悦 `ceiba` 递归 `extraData` 插值**：`CeibaStepConfig.extraData` 支持任意层级的嵌套 JSON 对象与数组。构建 `WPEIndex` 请求时，引擎通过 `_interpolateDynamic` / `_interpolate_dynamic` 递归替换 `extraData` 内所有字符串叶节点中的模板变量（例如 `areaName`、`roleId`、`openid`），再与默认 `"ceiba_plat_id": "android"` 合并序列化进外层 `data` 字符串。
- **通用 `http` 的 `POST` / `PUT` / `PATCH` 请求体与 `bodyJson`**：
  - 当 `method` 为 `POST`、`PUT` 或 `PATCH` 时，按 `bodyType` 构建请求体并自动补充缺省 `Content-Type`；
  - `bodyType: "form"`：对表单字典键值执行模板插值并编码为 `application/x-www-form-urlencoded; charset=UTF-8`；
  - `bodyType: "json"`：JSON 规则中的 `body` 既可写成字符串（存入 `bodyRaw`），也可直接写成结构化 JSON 对象或数组（反序列化为 `HttpStepConfig.bodyJson`）。执行时引擎递归遍历整个 `bodyJson` 树完成模板变量（如 `{{areaName}}`、`{{openid}}`、`{{access_token}}`、`{{appid}}`）替换后再输出紧凑 JSON，无需手写转义字符串；
  - `bodyType: "raw"`：对 `bodyRaw` 原始文本执行模板插值。

## `helper_act` 服务端可配置参数与截断式优先级兑换

[`helper_act_engine.dart`](../lib/data/services/helper_act_engine.dart) 与 [`cloud/engine.py`](../cloud/engine.py) 实现了面向 `dzhu.qq.com/zangyi/activity/act` 体系的通用助手活动引擎，新活动通常只需在服务端 JSON 中声明 `HelperActStepConfig` 字段即可适配：

- **基础路由与身份回退**：通过 `baseUrl`、`routePrefix`（如 `treasure`）、`activityId`、`source`、`gameId`、`cGameId`、`referer` 组装请求并附带 `Clsq-Verify` 头；若账号尚未保存默认 `roleId` / `areaId`，自动调用 `HelperNativeApiClient` 查询 `/game/mainroles` 回退至助手主角色。
- **服务端 JSON 扩展参数**：
  - `actions`（`Map<String, String>`）：按动作键名重映射后端路由名，可按需覆盖默认的 `getInfo`、`taskComplete`、`pickUpTaskReward`、`lottery`、`pickUpCumReward`、`exchange`；
  - `extraParams`（`Map<String, String>`）：附加到每次活动 POST 表单的自定义字段，支持 `{{uin}}`、`{{userId}}`、`{{area}}`、`{{areaId}}`、`{{roleId}}`、`{{activityId}}`、`{{timestamp}}` 插值；
  - `currencyField` 与 `remainTimesField`：指定 `getInfo` / `lottery` 返回数据中的积分字段名与剩余抽奖次数字段名；未指定或字段缺失时依次回退检索 `stone` / `point` / `points` / `score` / `coin` 与 `remainTimes` / `leftTimes` / `lotteryTimes`；
  - `directCompleteTaskTypes`（`List<String>`）：自定义可直接调用 `taskComplete` 完成的任务 `type` 列表（默认包含 `share`、`sign`、`daily_sign`、`visit`、`browse_page`，亦可配合 `shareTaskFallbackId`）；`dz_view` / `click_jump` 类浏览任务则自动结合可选 `topicId` 拉取助手动态并执行点赞后复核任务状态。
- **四阶段自动化与截断式优先级兑换**：
  1. `completeTasks`：完成并领取所有可领日常/周常任务券；
  2. `doLottery`：在 `maxLotteryDraws`（默认 `50`）上限内循环快速抽奖直至次数耗尽；
  3. `claimCumRewards`：自动领取已达标的累计抽奖里程碑奖励；
  4. `autoExchange`：调用 `resolveOrderedExchangeCatalog()` 将规则下发的 `exchangeCatalog` 与当前账号在 [`exchange_priority_sheet.dart`](../lib/ui/features/dashboard/exchange_priority_sheet.dart) 保存的 `AccountProfile.exchangePriorities[activityId]` 合并排序。兑换时优先按 `rewardId` 精确匹配，其次按 `matchKeyword` / `label` 的精确或前缀匹配（避免如 `5Q币` 误匹配 `50Q币`）。若当前高优目标已全服售罄或达个人上限则自动顺延下一顺位；若高优目标仍可兑换但当前积分不足，当 `truncateExchange: true`（默认开启）时立即截断停止后续低顺位兑换，为高优目标攒分。

## 编年有礼搭档与 043 资讯浏览

客户端账号列表的「编年搭档互绑」允许选择两条已保存且助手登录有效的 QQ 账号。控制器固定双方账号会话，通过 [`chronicle_engine.dart`](../lib/data/services/chronicle_engine.dart) 共用编年请求签名，先查询活动资格、邀请标识（`getcheatguardbinding`）和搭档状态（`getusertasklist`），然后调用 `binduserpartner` 绑定，并再次查询双方关系。已有其他搭档时提示用户检查官方活动页面，重复操作已互绑的账号会确认当前关系。绑定由用户确认，官方保存搭档关系，后续本地和云端的编年领奖流程都使用服务器上的实际状态。

账号详情的「我的搭档」复用签名和 `getusertasklist` 查询所选账号的 `hasPartner`、`pUserId` 与 `pNickname`，支持自动更新与手动刷新，按助手用户 ID 匹配本地 QQ。登录态失效、网络异常等无法确认时显示待确认。

编年任务 043「浏览1篇内容」根据 DNF 助手官方 Android 4.15.0 的资讯页面请求执行。本地适配在 [`chronicle_content.dart`](../lib/data/services/chronicle_content.dart)，云端对应逻辑在 [`cloud/engine.py`](../cloud/engine.py)：

- `game/setting` 读取游戏菜单配置，定位资讯页按钮（类型 `10002`）；`game/newsconfig` 取得当前游戏及子频道。
- 官方原生请求包含稳定的 `cDeviceId` 和发行渠道 `cChannelId=2`（缺少 `cDeviceId` 时 `game/setting` 返回 `-20011`）。客户端和云端通过 [`protocol_utils.dart`](../lib/data/services/protocol_utils.dart) 的 `deriveHelperNativeClientId` / `derive_helper_device_id` 由稳定账号 ID 与助手用户 ID 派生 32 位标识，不读取本机硬件信息。
- `game/listinfov2` 使用实际频道 ID 和频道类型查询内容，按协议类型构造普通或推荐列表请求，从返回的 `list` 选取具备有效 `iInfoId` 的非视频图文资讯。
- `report/reportexposure`（`info_click`）记录所选内容，`game/detailinfov2` 读取正文。读取成功后等待 5 秒并按实际经过的毫秒数提交 `game/inforeportapp` 阅读记录，推荐频道按配置补充 `info_view` 曝光，滚动字段保持为零。
- 正文读取失败时跳过该次行为上报；成功后上报任务 043，重新查询 `getusertasklist` 获取官方状态，仅在 `mStatus=2` 时领取经验。

## 规则来源与持久化

| 来源 | 代码与行为 |
| --- | --- |
| 客户端内置 | [`builtin_activities.dart`](../lib/data/services/builtin_activities.dart) 为首次启动与本地迁移提供默认规则。[`ConfigStore`](../lib/data/services/config_store.dart) 中的 `kDataVersion` 控制存量配置迁移与到期字段补全。 |
| 用户编辑或导入 | [`AppController`](../lib/ui/app_controller.dart) 接收可视化编辑器的改动与 JSON 导入。导入前通过 `parseAndValidateActivitiesPayload()` 做严格 Schema 校验并自动剔除已过期活动。 |
| 活动采集器 | [`SnifferPage`](../lib/ui/features/sniffer/sniffer_page.dart) 与 [`request_analyzer.dart`](../lib/data/services/request_analyzer.dart) 生成步骤草稿，可保存为新活动或追加到现有活动。 |
| 云端下发 | [`CloudSyncService`](../lib/data/services/cloud_sync_service.dart) 拉取活动。`ConfigStore.applyCloudActivities()` 以云端活动列表为基准，保留同 ID 的本地活动开关与云端未包含且未过期的 `captured-` 活动，替换其他未被返回的本地活动。 |

[`cloud/default_activities.json`](../cloud/default_activities.json) 是云端初始化和恢复默认规则的来源。修改两端共用的内置活动时，应同时核对 [`builtin_activities.dart`](../lib/data/services/builtin_activities.dart) 和这份 JSON。现有云端数据卷在 `source == "default"` 且默认文件更新时会在启动时同步更新，若已改为 `custom` 则继续保持自定义规则直至通过控制台发布或恢复默认规则。

## 本地执行链路

1. 首页由 `AppController.runAll()` 或 `runSingle()` 先清理新到期的活动，再进入 `_runTargets()`。批量运行选择已启用的活动与步骤；单项运行允许临时运行已关闭的活动，但仍会跳过关闭的步骤。
2. [`activity_runner.dart`](../lib/data/services/activity_runner.dart) 的 `runActivitiesBatch()` 顺序调度步骤，维护进度、实时日志、取消令牌（`CancelToken`）和频控退避重试；当助手步骤返回 `authExpired` 时自动尝试一次 90 天授权静默续期并原地重试。开启 `stopOnAuthExpired` 时，认证失效会结束当前活动的剩余步骤，随后继续处理其他独立通道的活动。
3. [`ams_engine.dart`](../lib/data/services/ams_engine.dart) 构造 `StepExecutionContext` 并通过 `defaultStepHandlers` 注册表分发步骤执行，普通网关步骤通过 `defaultRequestBuilders` 构建请求。[`DirectHttpClient`](../lib/data/services/direct_http_client.dart) 负责直连传输、UTF-8/GBK 解码与 `Set-Cookie` 吸收，[`response_parser.dart`](../lib/data/services/response_parser.dart) 单遍归类响应、复用 `ParsedApiResponse.data` 并提取奖励。
4. 控制器将进度、日志和 `RunSummary` 提供给首页与战报抽屉，完成后写入对应账号的本地历史（保留最近 30 批次）。变更结果分类时，应同时核对本地 UI、云端统计和 IYUU 推送文字。

## 修改落点

- 修改活动名称、顺序、有效期或预设步骤时，先定位规则来源，再检查旧存量配置会在哪次迁移、导入或云端同步中更新。
- 修改共享步骤字段、Schema 约束或结果枚举时，同步核对 Dart 模型（`activity_models.dart` / `run_models.dart`）、编辑器 `copyWith` 保存逻辑（[`activity_editor_sheet.dart`](../lib/ui/features/dashboard/activity_editor_sheet.dart)）以及云端 [`cloud/storage.py`](../cloud/storage.py) 与 [`cloud/engine.py`](../cloud/engine.py)。
- 客户端自动化测试位于 `test/` 目录（共 `80` 项测试，含 [`test/grill_optimization_test.dart`](../test/grill_optimization_test.dart)、[`test/helper_act_test.dart`](../test/helper_act_test.dart)、[`test/activity_expiry_test.dart`](../test/activity_expiry_test.dart)、[`test/chronicle_content_test.dart`](../test/chronicle_content_test.dart)、[`test/chronicle_partner_test.dart`](../test/chronicle_partner_test.dart)、[`test/widget_test.dart`](../test/widget_test.dart) 等），云端对应测试位于 [`cloud/test_engine.py`](../cloud/test_engine.py)（共 `22` 项测试）。
