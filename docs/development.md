# 开发环境

源码根目录是 [`pubspec.yaml`](../pubspec.yaml) 所在目录。Flutter 3.50.3 自带 Dart 3.14.3，满足仓库当前的 `sdk: ^3.11.0` 约束。开发时以 [`pubspec.yaml`](../pubspec.yaml) 和 [`pubspec.lock`](../pubspec.lock) 的 SDK 与依赖版本为准。 [Flutter SDK 下载](https://docs.flutter.dev/install/archive)

## Windows 客户端

安装 Flutter 并将 SDK 的 `bin` 加入用户 `PATH`。Visual Studio 需要「使用 C++ 的桌面开发」工作负载，Flutter 插件需要当前会话可以创建符号链接。WebView 插件通过 `nuget.exe` 下载 Windows C++ 依赖，需要将其所在目录加入 `PATH`。调试内置 WebView 登录与抓包采集需要 WebView2 运行时。 [Flutter Windows 工具链说明](https://docs.flutter.dev/platform-integration/windows/setup) · [NuGet CLI 安装说明](https://learn.microsoft.com/en-us/nuget/install-nuget-client-tools)

```powershell
flutter doctor -v
flutter pub get
flutter devices
flutter run -d windows
```

若 Flutter 提示 `Building with plugins requires symlink support`，在当前用户会话运行 `Start-Process 'ms-settings:developers'`，开启 Windows「开发人员模式」，然后重新执行 `flutter pub get`。

执行 `flutter build windows --release` 后，x64 发布文件位于 `build/windows/x64/runner/Release/`。复制或打包整个目录，保证 `dnf_helper.exe`、DLL 与 `data/` 同目录。

## Android 客户端

本地调试可使用 Android SDK 与 JDK 17；CI 发布构建使用 Temurin JDK 21+ 以兼容 AGP 的 release lint。Flutter 3.50.3 对应 Android API 36 和 NDK `28.2.13676358`，本地工具链可安装 Build Tools `36.0.0`。[`android/app/build.gradle.kts`](../android/app/build.gradle.kts) 从 Flutter 读取 `compileSdkVersion` 与 `ndkVersion`。若系统同时安装了多个 JDK，可用 `flutter config --jdk-dir="<JDK 路径>"` 为 Flutter 指定 JDK。 [Flutter Android 工具链说明](https://docs.flutter.dev/platform-integration/android/setup)

```powershell
flutter doctor --android-licenses
flutter doctor -v
flutter devices
flutter run -d emulator-5554
flutter build apk --release
```

把示例里的 `emulator-5554` 换成 `flutter devices` 显示的设备 ID。发布 APK 位于 `build/app/outputs/flutter-apk/app-release.apk`。

在 Windows 上把 `PUB_CACHE` 放在源码所在的盘，再运行 `flutter pub get`，可避免 Kotlin 增量编译在插件源码与项目跨盘时出现 `different roots` 错误。若系统盘空间有限，可在执行 Android 构建的 PowerShell 会话里设置 `$env:GRADLE_USER_HOME` 指向数据盘缓存目录。

## HarmonyOS NEXT

HarmonyOS NEXT 构建使用 OpenHarmony Flutter SDK 的 `oh-3.47.9-release` 分支（Dart 3.13.7）与 HarmonyOS Command Line Tools。由于 pub.dev 上的 `material_ui` / `cupertino_ui` 尚未处理 `TargetPlatform.ohos` 枚举分支，且 `openharmony-sig/flutter_inappwebview` 需使用 `br_v6.1.5_ohos` 分支，构建前需通过 [`scripts/prepare_ohos_build.py`](../scripts/prepare_ohos_build.py) 切换依赖与平台回调，构建结束后还原：

```powershell
python scripts/prepare_ohos_build.py --apply --webview-path "<flutter_inappwebview_ohos>/flutter_inappwebview"
# 执行 flutter pub get 与 flutter build hap --release / flutter build app --release
python scripts/prepare_ohos_build.py --restore
```

签名证书注入脚本见 [`scripts/ci_setup_ohos_signing.py`](../scripts/ci_setup_ohos_signing.py)，完整三端构建矩阵详见 [`.github/workflows/build.yml`](../.github/workflows/build.yml)。

## 云端本地调试

Docker 镜像使用 Python 3.12。在 Windows 上可以从仓库根目录执行以下命令，使用 Python 虚拟环境运行 FastAPI 服务（若本机使用 Python 3.13+，可将 `-3.12` 替换为对应版本）：

```powershell
Set-Location cloud
py -3.12 -m venv .venv
& .\.venv\Scripts\python.exe -m pip install -r requirements.txt
$env:DATA_DIR = Join-Path (Get-Location) 'data\dev'
& .\.venv\Scripts\python.exe -m uvicorn app:app --host 127.0.0.1 --port 3080
```

已有安装好依赖的 `cloud/.venv` 时，在 `cloud` 目录从设置 `$env:DATA_DIR` 的命令开始执行即可。

浏览器打开 [本地管理控制台](http://127.0.0.1:3080/)，从 `cloud/data/dev/config.json` 读取首次启动自动生成的 `apiKey`。`GET /api/health` 可检查服务运行状态。Docker 容器部署可使用 [`cloud/docker-compose.yml`](../cloud/docker-compose.yml)，或参照 [README](../README.md) 中的「云端 Docker 部署」。

## 本地检查与测试套件

提交代码或调整协议规则后，在本地运行完整的静态检查与自动化测试套件（当前共 **`80` 项 Flutter 测试** + **`22` 项云端 Python 测试**）：

```powershell
# 1. 在仓库根目录运行 Dart 静态分析与全部 80 项 Flutter 测试
flutter analyze
flutter test

# 2. 运行云端全部 22 项 Python 引擎、Schema 校验与 API 单元测试（与 CI 命令一致）
& .\cloud\.venv\Scripts\python.exe -m unittest discover -s cloud -p "test_*.py" -v
```

若尚未创建 `cloud/.venv` 而直接使用宿主 `python -m unittest discover -s cloud -p "test_*.py" -v`，当宿主环境未安装 `fastapi` 时会自动跳过 2 项 `ApiEndpointTests` 并执行其余 20 项纯标准库协议与存储测试；在已安装 `cloud/requirements.txt` 的虚拟环境或 CI 中会完整执行全部 `22` 项测试。

### 测试覆盖索引

| 测试文件 | 覆盖范围 |
| --- | --- |
| [`test/grill_optimization_test.dart`](../test/grill_optimization_test.dart) | 活动 JSON Schema 校验、`StepExecutionContext` 与 `stepHandlers` 注册表注入、`helper_act` / `ceiba.extraData` / `http.bodyJson` 递归插值、可视化编辑器 `copyWith` 非表单字段保留、`CookieJarStore` 主机缓存、`FileLogger` 突发合写、`AppTheme` 缓存与细粒度 `ValueListenable` |
| [`test/helper_act_test.dart`](../test/helper_act_test.dart) | `helper_act` 配置序列化、截断式优先级兑换顺序合并与 [`exchange_priority_sheet.dart`](../lib/ui/features/dashboard/exchange_priority_sheet.dart) 组件交互 |
| [`test/activity_expiry_test.dart`](../test/activity_expiry_test.dart) | `expiresAt` 北京时间（`UTC+8`）解析、旧版标题截止日期推断、`ConfigStore` 与 `AppController` 到期自动清理 |
| [`test/chronicle_content_test.dart`](../test/chronicle_content_test.dart)、[`test/chronicle_partner_test.dart`](../test/chronicle_partner_test.dart) | 编年有礼 043 官方资讯正文阅读上报与状态复核、本地双账号搭档互绑与幂等校验 |
| [`test/multi_account_test.dart`](../test/multi_account_test.dart)、[`test/windows_startup_test.dart`](../test/windows_startup_test.dart)、[`test/refactor_regression_test.dart`](../test/refactor_regression_test.dart)、[`test/widget_test.dart`](../test/widget_test.dart) | 多账号选择器桌面/移动端交互、Windows 开机启动通道、协议回归与基础响应归类 |
| [`cloud/test_engine.py`](../cloud/test_engine.py) | 云端 `validate_activities_payload` Schema 校验、`STEP_HANDLERS` 自定义注入、`helper_act` / `ceiba` / `http` 构建、XXTEA 加解密、90 天静默续期、`CookieJar` 缓存、`_next_expiry_at` 快速路径、IYUU 分组与 FastAPI 接口流程（共 `22` 项） |
