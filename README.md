# NJIT Pocket

<p align="center">
  <img src="store/app-icon-1024.png" width="110" alt="NJIT Pocket">
</p>

<p align="center">
  <strong>南京工程学院 · 一站式校园入口</strong><br>
  非官方客户端 · Flutter · Android 6.0+
</p>

<p align="center">
  <img alt="version" src="https://img.shields.io/badge/version-1.0.6-blue">
  <img alt="platform" src="https://img.shields.io/badge/platform-Android%20%7C%20iOS-lightgrey">
  <img alt="flutter" src="https://img.shields.io/badge/Flutter-3.24-02569B">
</p>

> 学生开发的非官方客户端，与南京工程学院官方无关。所有页面与数据均来自学校官方系统，
> 应用不收集、不上传个人信息。

## 项目状态：已暂停开发

社区已有同类校园客户端，功能重叠。为避免重复维护，**NJIT Pocket 暂停开发**，
不再新增功能或发布新版本；已发布的 1.0.6 仍可继续使用。

推荐使用：

- 项目仓库：[zhangzhuang12/nangong-shiguang](https://github.com/zhangzhuang12/nangong-shiguang)（南工拾光）
- 下载与更新：[www120147-123/app-updates Releases](https://github.com/www120147-123/app-updates/releases)

感谢使用与反馈。

## 简介

NJIT Pocket 把常用校园服务集中到一个 App：

- 信息门户、教务系统、学信网学籍查询、校历、智慧报修、VPN 说明、学习通；
- 教务课表、学籍信息、培养方案、考试安排；
- 天气、校园信息、更新检查。

应用不提供任何代理服务器，所有请求都直接访问学校官方站点；账号、密码、Cookie
只保存在本机。

## 功能

| 模块 | 能力 |
| --- | --- |
| 入口 | 校园服务卡片、搜索、收藏、最近访问 |
| 登录 | 信息门户登录、验证码、密码安全保存、登录过期提醒 |
| 网络 | 校园 WiFi / 教务内网 / 校外门户三级判断，可手动指定 |
| 教务 | App 内直接打开学校教务页面登录，课表、学籍、培养方案复用同一会话 |
| 课表 | 仅从教务导入，支持刷新、设置第 1 周、手动增删改、临时调课 |
| 学籍 | 从教务同步姓名、学院、专业、班级、学号 |
| 培养方案 | 从教务菜单查找并读取培养方案内容 |
| 学信网 | 约 80% 页面为学信网网页，底部启动 / 重新加载，可查学籍学历 |
| 校历 | 学年切换、图片缩放、缓存、保存相册 |
| 学习通 | 作业 / 考试 / 通知合并，临期提醒，手动刷新、本地缓存 |
| 天气 | 定位或江宁校区默认位置，实时天气与预警 |
| 信息 | 天气详情、学习通动态、教务考试安排 |
| 我的 | 学籍信息、培养方案、账号、设置与反馈 |
| 更新 | 正式版 / 预览版、GitHub 镜像测速、系统安装器 |

## 网络与登录

启动时不会因为网络状态阻止进入，断网、校外、校园网都可以先打开 App。

网络判断顺序：

1. 用户手动指定；
2. WiFi 名称为 `NJIT` / `NJIT-WiFi`；
3. 教务内网地址真实可达；
4. 校外门户可达；
5. 都不可用则显示断网。

信息门户统一使用校外门户 `ehallsdp.njit.edu.cn` 完成登录，登录态只保存一份。
校内 / 校外切换时只校验 Cookie，不会强制重新登录。

## 教务系统

教务系统有独立的统一身份认证和滑块验证码，无法可靠地自动单点登录。因此：

1. 点「教务系统」进入 App 内的教务页面；
2. 在学校页面完成一次账号密码 + 滑块登录；
3. 登录成功后自动缓存教务地址，页面顶部显示「教务系统已登录」；
4. 之后课表、学籍、培养方案都复用这次会话，不需要再登录。

如果会话过期，页面会明确提示「需要登录教务系统」，并在「我的」和「培养方案」
提供「登录教务系统」按钮。

校外时，入口先打开信息门户；登录后 App 会自动尝试进入
「可用应用 → 教务服务 → 教务系统」，也可以通过门户手动进入。

## 课表

- 只保留「从教务系统导入」，不再支持 WakeUp 口令或 NexioSchedule JSON；
- 导入后自动提示设置第 1 周，例如 `8 月 31 日—9 月 6 日`；
- 第 1 周日期会自动对齐到周一，本周按日期自动计算；
- 右上角保留刷新按钮，可随时从教务重新读取；
- 周末打开课表时，如果本周没有周末课程，默认展示下一周。

## 页面结构

底部导航四个页面：

1. **入口**：校园服务卡片、收藏、最近访问；
2. **课表**：导入后的周课表；
3. **信息**：天气、学习通动态、考试安排；
4. **我的**：账号、学籍、培养方案、设置与反馈。

首次启动进入 4 页初始化：欢迎、信息门户登录、定位权限、完成。登录和定位都可以跳过。

## 技术栈

- Flutter 3.24 / Dart 3.5，Material 3；
- `provider` 状态管理；
- `flutter_inappwebview` 内置浏览器与后台页面；
- `shared_preferences` 本地缓存；
- Android 原生 `MethodChannel`：Cookie 落盘、Keystore、定位、文件选择、APK 安装。

## 本地构建

```powershell
flutter pub get
flutter build apk --release
```

产物：`build\app\outputs\flutter-apk\app-release.apk`。

要求 Flutter 3.24.5+、JDK 17、Android SDK。

## 签名

正式包使用 `android/key.properties` 指向的密钥库。CI 通过以下 Secrets 注入：

| Secret | 内容 |
| --- | --- |
| `KEYSTORE_BASE64` | 密钥库文件 base64 |
| `KEYSTORE_PASSWORD` | 密钥库密码 |
| `KEY_ALIAS` | 别名 |
| `KEY_PASSWORD` | 密钥密码 |

密钥库、密码和本地登录凭据都不会提交到仓库。

## 发布

> 项目已暂停开发，以下流程仅作为历史参考，不再产生新的正式版本。

1. 修改 `pubspec.yaml` 的 `version` 与 `lib/core/app_info.dart` 的 `version`；
2. 更新 `CHANGELOG.md`；
3. 推送 `main`，等待 GitHub Actions 构建成功；
4. 创建 `vX.Y.Z` Release，上传 `njit-pocket-X.Y.Z.apk`。

更新模块只读取 GitHub Release 信息；直接下载时才测试镜像线路。

## 目录

```text
lib/
  core/          版本与常量
  data/          校园入口数据
  models/        数据模型
  pages/         页面
  services/      门户、教务、课表、学习通、更新等
  state/         全局状态
  theme/         主题
  widgets/       通用组件
android/         Android 工程与原生能力
docs/            构建、签名、跨端说明
```

## 隐私

- 不收集、不上传账号密码和个人信息；
- 密码保存在 Android Keystore 加密的本地存储中；
- Cookie 与教务数据只保存在本机；
- 卸载 App 或清除数据后，本地登录信息全部失效；
- 所有页面来自学校官方系统，App 不修改学校返回的数据。

## 反馈

GitHub Issues：<https://github.com/njpengqc/NJIT-Pocket/issues>

## 免责声明

本项目为南京工程学院学生开发的非官方客户端，与学校官方无关。学校系统地址、
页面结构和登录方式可能随时调整，App 会尽量给出明确错误提示。
