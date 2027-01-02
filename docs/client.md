# 客户端、账号与区服

Windows、Android 和 HarmonyOS NEXT 客户端从 [`lib/main.dart`](../lib/main.dart) 进入 `DnfHelperApp`。根组件持有一个 [`AppController`](../lib/ui/app_controller.dart)，通过细粒度 `ValueListenableBuilder` 监听 `controller.appViewState`（仅响应初始化完成与 `ThemeMode` 变化），再渲染 [`AppShell`](../lib/ui/features/shell/app_shell.dart)。`AppShell` 根据窗口宽度（`>= 780px`）自动切换左侧窄导航栏或移动端底部导航栏，首页、活动采集器和「我的」页共享同一个控制器。

```mermaid
flowchart LR
  MAIN["DnfHelperApp (appViewState)"] --> SHELL["AppShell (activeAccountIdListenable)"]
  SHELL --> DASH["DashboardPage (SliverGrid.builder)"]
  SHELL --> SNIF["SnifferPage (请求拦截与规则草稿)"]
  SHELL --> ACC["AccountPage (登录 / 绑角 / 云端托管)"]
  DASH --> EDIT["ActivityEditorSheet (copyWith 无损编辑)"]
  DASH --> RUN["ActivityRunner -> StepExecutionContext"]
  RUN --> HANDLERS["defaultStepHandlers / defaultRequestBuilders"]
  HANDLERS --> IO["DirectHttpClient + CookieJarStore + FileLogger"]
```

## 启动与页面

1. `AppController.init()` 获取 `getApplicationSupportDirectory()`，读入 [`ConfigStore`](../lib/data/services/config_store.dart) 的账号列表与活动配置（自动补全旧版截止时间并清理到期活动），加载上次选中账号的 `CookieJarStore` 与 `FileLogger`，构造该账号隔离的 HTTP、登录和区服服务会话。
2. 控制器标记初始化完成、挂载到期清理与本地每日定时领取计时器并通知 UI。若当前账号配置了云端地址，后台静默拉取最新下发规则，随后在线刷新双通道登录态并加载官方区服树。
3. 首页活动大厅在 [`dashboard_page.dart`](../lib/ui/features/dashboard/dashboard_page.dart)，活动卡片在 [`activity_tile.dart`](../lib/ui/features/dashboard/activity_tile.dart)，详情抽屉与兑换优先级排序分别在 [`activity_detail_sheet.dart`](../lib/ui/features/dashboard/activity_detail_sheet.dart) 和 [`exchange_priority_sheet.dart`](../lib/ui/features/dashboard/exchange_priority_sheet.dart)，可视化编辑器在 [`activity_editor_sheet.dart`](../lib/ui/features/dashboard/activity_editor_sheet.dart)，实时战报抽屉在 [`report_sheet.dart`](../lib/ui/features/dashboard/report_sheet.dart)，设计系统主题在 [`app_theme.dart`](../lib/ui/core/theme/app_theme.dart)。

Windows 版「我的」顶部的开机自动启动开关，通过平台 MethodChannel 调用 [`windows/runner/startup.cpp`](../windows/runner/startup.cpp) 管理当前 Windows 用户的 Startup 文件夹快捷方式。此设置读取系统启动项配置，适用于本机全部 QQ 账号。登录 Windows 后以 `--start-in-tray` 参数启动，托盘不可用时显示主窗口。手动再次启动时恢复当前窗口，避免重复实例并发执行。移动应用所在目录后，可关闭再开启开机启动以更新快捷方式目标。

## 协议扩展接缝与可视化编辑器无损保存

### `StepExecutionContext` 与步骤注册表

客户端协议层将请求构建、步骤分发与批量调度解耦，便于扩展新活动协议与注入单元测试桩：

- **`StepExecutionContext`**（[`ams_engine.dart`](../lib/data/services/ams_engine.dart)）：封装单步执行所需的 `account`、`activity`、`step`、`fetcher`、`cookieResolver`、`stopwatch`、`timestamp`、可选 `roleProvider`、`onSubLog` 与 `sleep`，并提供 `ctx.result(...)` 统一生成带耗时的 `StepExecutionResult`。
- **`defaultRequestBuilders`**（`Map<StepKind, StepRequestBuilder>`）：注册 `StepKind.ams`、`StepKind.ide`、`StepKind.ceiba`、`StepKind.http` 四类直接网关请求构建函数，由 `buildStepRequest()` 按 `step.kind` 查找调用。
- **`defaultStepHandlers`**（`Map<StepKind, ActivityStepHandler>`）：注册全部七种 `StepKind` 的异步执行处理器（网关直连步骤、`_executeIdeAutoBind`、`runHelperActAutomation`、`runChronicleAutomation`）。`executeActivityStep()` 与 [`activity_runner.dart`](../lib/data/services/activity_runner.dart) 的 `runActivitiesBatch()` 均接受可选的 `stepHandlers` 映射参数以按需覆盖特定类型处理器。
- **公共传输与单遍解析复用**：[`protocol_utils.dart`](../lib/data/services/protocol_utils.dart) 集中管理腾讯/助手网关常量、`HelperNativeApiClient`、`Clsq-Verify` 构造与 XXTEA/Gzip 响应解密；[`response_parser.dart`](../lib/data/services/response_parser.dart) 使用预编译单遍正则归类多网关返回码，并通过 `ParsedApiResponse.data` 暴露已解析的 JSON Map，供 `ide_bind` 等后续逻辑直接复用，避免重复 `jsonDecode`。

### 可视化编辑器 `copyWith` 字段保留

[`activity_editor_sheet.dart`](../lib/ui/features/dashboard/activity_editor_sheet.dart) 的表单仅展示常用核心字段（如 `activityId`、`routePrefix`、`actId`、`flowId`、`url`、`method` 等）。当用户在可视化编辑器中修改已有步骤且未切换 `StepKind` 时：

- 步骤级 `delayMs` 与 `maxRetries` 原样保留；
- 各子配置对象通过 [`activity_models.dart`](../lib/domain/models/activity_models.dart) 中的 `copyWith`（`AmsStepConfig`、`IdeStepConfig`、`IdeBindStepConfig`、`CeibaStepConfig`、`HelperActStepConfig`、`ChronicleStepConfig`、`HttpStepConfig`）在原配置基础上叠加表单字段，不会抹除服务端下发或手工导入的高级扩展字段（例如 `helper_act` 的 `actions`、`extraParams`、`currencyField`、`remainTimesField`、`directCompleteTaskTypes`、`exchangeCatalog`；`ceiba` 的嵌套 `extraData`；`ams` / `ide` 的 `queryParams`、`extraParams`、`referer`、`easUrl`）；
- 对于 `http` 步骤，当原配置使用结构化 `bodyJson` 或 `bodyMap` 且编辑器中的原始 Body 输入框留空未改动时，保存后会完整保留原有的 `bodyType`、`bodyJson` / `bodyMap`、`headers` 与 `referer`；仅在用户主动输入新的原始 Body 文本或清空已有 `bodyRaw` 时才更新请求体字段。

## 登录、区服和角色

| 职责 | 入口 |
| --- | --- |
| 发起登录、显示官网与助手状态、保存大区和角色 | [`AccountPage`](../lib/ui/features/account/account_page.dart) |
| 平台 WebView 登录页面和回调 | [`QqLoginWebViewPage`](../lib/ui/features/auth/qq_login_webview_page.dart) |
| WebView 环境与 Cookie 同步 | [`webview_cookie_sync.dart`](../lib/ui/core/webview_cookie_sync.dart) |
| 登录结果换取、静默续期、账号状态汇总、退出 | [`AuthService`](../lib/data/services/auth_service.dart) |
| 区服元数据、单区查询、6 并发全服找角色 | [`DnfGameDataService`](../lib/data/services/server_role_service.dart) |
| 账号、角色与兑换优先级序列化 | [`account_models.dart`](../lib/domain/models/account_models.dart) |

`AuthSnapshot` 向 UI 提供官网/心悦与助手两个通道的在线验证状态。助手短期登录态过期时可使用已保存的 90 天 QQ 授权静默续期，续期及状态检查均绑定原账号会话并校验返回身份一致性。区服列表在初始化时加载，查询角色和全服扫描由控制器检查官网登录状态。保存的默认大区和角色进入 `AccountProfile`，本地执行和云端账号同步都使用该模型。修改登录或角色字段时，需同步核对旧 JSON 兼容读取、账号状态展示与云端同步载荷。

首页通过账号下拉入口切换或新增账号。「我的」在宽屏布局并排显示账号列表与详情，窄屏从底部弹出账号列表。新增和重新登录先在独立 `AccountLogin` WebView 会话中收集登录态，通过单 QQ 身份校验后再落盘。Windows 为每个网页会话创建独立临时 WebView2 环境，共享 WebView 存储的移动端在新会话开始前清理应用内 WebView Cookie 和存储。同一 QQ 再次添加会更新原有账号记录。切换账号后，已开始的任务继续使用发起时的账号会话、Cookie、角色及执行设置，战报也归入原账号。

账号列表中的「编年搭档互绑」入口使用独立的双账号选择对话框。用户确认后，控制器按两个稳定账号 ID 加载对应会话、验证助手登录并发起官方绑定，期间锁定账号切换和本地领取。「我的搭档」位于所选 QQ 账号详情内，进入「我的」、切换账号或绑定关系更新时通过对应账号会话查询，并提供手动刷新。按官方助手用户 ID 匹配本地 QQ 账号，第三方搭档显示官方昵称，无法确认时显示待确认状态。详见[活动规则与执行](activities.md)。

## UI 性能与红绿色弱无障碍设计

- **细粒度 `ValueListenable` 重建隔离**：
  - `AppController.appViewState` 仅在 `initialized` 或 `themeMode` 变化时通知根组件 [`DnfHelperApp`](../lib/main.dart)，避免执行期间每步进度更新引发整棵 `MaterialApp` 重建；
  - `AppController.activeAccountIdListenable` 驱动 [`AppShell`](../lib/ui/features/shell/app_shell.dart) 中 `SnifferPage` 与 `AccountPage` 的账号作用域刷新，且未访问采集页前延迟挂载 `SnifferPage`；
  - `AppController.logsListenable` 供 [`ReportSheetContent`](../lib/ui/features/dashboard/report_sheet.dart) 精准订阅实时运行日志增量。
- **主题缓存与视口懒加载网格**：
  - [`AppTheme`](../lib/ui/core/theme/app_theme.dart) 静态预构建并缓存 `AppTheme.light()` 与 `AppTheme.dark()` 的 `ThemeData` 实例；
  - [`DashboardPage`](../lib/ui/features/dashboard/dashboard_page.dart) 使用 `SliverGrid.builder` 配合固定 `mainAxisExtent`（由 `ActivityTypography.textHeight` 按系统字体缩放动态计算）按视口懒加载卡片，并通过 [`RunSummary.resultsForActivity()`](../lib/domain/models/run_models.dart) 的惰性分组字典 `resultsByActivityId` 以 `O(1)` 查找每张活动卡片的执行摘要。
- **红绿色弱友好（Deuteranopia-safe）状态编码**：
  - 活动卡片（[`activity_tile.dart`](../lib/ui/features/dashboard/activity_tile.dart)）、侧栏头像角标（[`app_shell.dart`](../lib/ui/features/shell/app_shell.dart)）、战报日志级别（[`report_sheet.dart`](../lib/ui/features/dashboard/report_sheet.dart)）与通用 `StatusPill` 均同时组合**差异化语义图标**（播放、加载环、单勾完成、双勾已领、感叹号告警、电源关闭等）、**显式状态文字/胶囊标签**与**高对比明暗色板**，确保红绿色弱用户在任意主题下都能清晰分辨状态。

## 本地数据与 I/O 优化

应用数据以 `getApplicationSupportDirectory()` 的返回值为准。控制器的 `dataPath` 指向主配置文件。当前 Windows runner 的公司名和产品名对应 `%APPDATA%\com.timeeternal\dnf_helper`，共用同一组应用元数据的调试版与发布版会读写该目录。

| 文件 | 内容与读写策略 |
| --- | --- |
| `dnf-helper-data.json` | [`ConfigStore`](../lib/data/services/config_store.dart) 保存当前账号 ID、账号列表、全局活动与主题设置（先写 `.tmp` 再原子重命名）。默认角色、兑换优先级、云端配置和最近 30 次执行摘要归各自账号。 |
| `cookies.json`、`accounts/<账号 ID>/cookies.json` | 原有首账号沿用根目录 `cookies.json`，新增账号各自使用独立目录。[`CookieJarStore`](../lib/data/services/cookie_jar_store.dart) 内置按目标域名索引的内存缓存（`_hostCookieCache`，上限 64 个主机，按最早 Cookie 过期秒数自动失效并在写入/吸收 `Set-Cookie`/清空时即时失效），并通过 RFC token 与可打印 ASCII 校验安全拼装 `Cookie` 头。 |
| `logs/`、`accounts/<账号 ID>/logs/` | [`FileLogger`](../lib/data/services/file_logger.dart) 按账号保存 `app.log` 和 `latest-run.log`。内部通过 `StringBuffer` 缓冲与单队列 `_scheduleDrain()` 自动合并同一事件循环周期内的突发日志写入，降低磁盘打开与系统调用开销（测试或退出前可调用 `flush()` 等待落盘）。 |

配置文件与日志可能包含账号信息，编写文档和单元测试样本时应始终使用构造的虚拟账号及凭据。与活动 JSON Schema 及执行链路有关的细节见[活动规则与执行](activities.md)。
