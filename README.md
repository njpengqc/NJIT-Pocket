# NJIT Pocket

<p align="center">
  <img src="store/app-icon-1024.png" width="110" alt="NJIT Pocket">
</p>

<p align="center">
  <strong>南京工程学院 · 一站式校园入口</strong><br>
  非官方客户端 · Flutter · Android 6.0+
</p>

<p align="center">
  <img alt="version" src="https://img.shields.io/badge/version-1.0.3%20Preview-orange">
  <img alt="platform" src="https://img.shields.io/badge/platform-Android%20%7C%20iOS-lightgrey">
  <img alt="flutter" src="https://img.shields.io/badge/Flutter-3.24-02569B">
</p>

> 学生开发的非官方客户端，与南京工程学院官方无关。所有页面与数据均来自学校官方系统，
> 应用不收集、不上传个人信息。

## 简介

NJIT Pocket 把校园服务集中到一个 App：信息门户、教务、校历、报修、一卡通、消息中心、
体育场馆、学习通、VPN 说明，以及课表、天气和校园信息。

- 内置浏览器共享登录态，登录一次即可在门户、教务等系统间复用；
- 自动判断校园内网 / 校外网络，校外通过信息门户 WebVPN 进入教务；
- 校历解析为图片，支持缩放、缓存和保存；
- 课表兼容 NexioSchedule 导出的 JSON；
- 学习通只读作业、考试、通知，手动刷新、本地缓存；
- 支持签名升级、镜像测速更新和预览版 / 正式版双通道。

## 功能总览

| 模块 | 能力 |
| --- | --- |
| 入口 | 9 个校园服务，搜索、置顶、最近访问 |
| 登录 | 信息门户原生登录、验证码刷新、密码安全保存、登录过期提醒 |
| 网络 | 私有地址 / VPN / 外网三级判断，可手动强制内网或外网 |
| 教务 | 校内从门户应用进入；校外走 WebVPN |
| 校历 | 学年切换、图片缩放、左右翻页、缓存、保存相册 |
| 课表 | NexioSchedule JSON 文件 / 粘贴导入，或 WakeUp 分享口令导入 |
| 学习通 | 作业 / 考试 / 通知合并，临期标红，已交 / 已结束过滤 |
| 天气 | 定位或江宁校区默认位置，实时温度与气象预警 |
| VPN | 账号准备、服务器 / 端口复制、EnAPP 启动、连接检测 |
| 信息 | 天气详情、学习通动态、教务考试安排 |
| 我的 | 教务学籍信息、账号、设置入口与反馈 |
| 更新 | 预览版 / 正式版、GitHub 镜像测速与自动选择 |

## 页面结构

底部导航四个页面：

1. **入口**：校园服务卡片、置顶、最近访问；
2. **课表**：导入后的周课表；
3. **信息**：天气与学习通动态；
4. **我的**：账号、学籍信息、设置入口与反馈。

首次启动会进入初始化卡片，依次配置定位权限与信息门户登录，均可跳过；之后启动只静默恢复登录。

## 校园服务

| 入口 | 地址 | 说明 |
| --- | --- | --- |
| 信息门户 | `ehall.njit.edu.cn` / `ehallsdp.njit.edu.cn` | 按网络自动选择 |
| 教务系统 | `jwjxnew.njit.edu.cn` | 门户单点登录，校外 WebVPN |
| 校历 | `jwc.njit.edu.cn/jxrl/xxxl.htm` | 图片查看器 |
| 智慧报修 | `baoxiu.njit.edu.cn` | 使用校内门户登录态 |
| 校园一卡通 | `ecardoffline.njit.edu.cn` | 微信 / 企业微信授权 |
| 消息中心 | `mess.njit.edu.cn` | 微信 / 企业微信授权 |
| 体育场馆 | `booking.njit.edu.cn` | 微信 / 企业微信授权 |
| 学习通 | `notice.chaoxing.com` 等 | 作业 / 考试 / 通知只读 |
| VPN 访问 | `ensdp.njit.edu.cn` | 校外访问说明与 EnAPP |

服务配置集中在 [`lib/data/sites.dart`](lib/data/sites.dart)。

## 关键实现

### 网络判断

1. 校园域名是否解析到私有地址；
2. 检测到 VPN 时探测教务内网地址；
3. 否则探测外网门户；
4. 都不可用视为断网。

设置页可强制内网 / 外网，并显示判断依据。

### 登录与安全

- 隐藏 WebView 自动填写学校统一身份认证页面，不逆向 CAS 加密；
- 验证码显示在原生登录页；
- 「记住密码」使用 Android Keystore（AES-GCM）加密保存；
- Cookie 持久化，退到后台时主动落盘；
- 登录失效会在「我的」标签与页面内提示重新登录。

### 教务

校内从门户「教务系统新」应用进入；校外获取 WebVPN 地址后打开。
门户改版导致失败时回退到门户首页手动进入。

### 校历

解析学年 / 学期网址并缓存；只取正文最大图；图片缓存到本地，下次直接读取。
放大后左右拖动为平移，缩放到原始大小后才切换上一张 / 下一张。

### 课表

兼容 NexioSchedule 备份 JSON（`courses` + `semester_settings`）以及「拾光」格式。
也支持直接粘贴 **WakeUp 分享口令**，由内置解析器自动抓取并转换为课表。
课表默认整屏显示，周末无课时自动隐藏；左右大幅滑动切换周次。
支持手动添加 / 编辑 / 删除课程，以及本周停课与仅本周调整。
支持从教务系统直接导入个人课表。
支持系统文件选择器导入、剪贴板粘贴、周次切换、课程详情、清空。
固定节次时间为：

```
1  08:00-08:45    2  08:55-09:40    3  10:10-10:55
4  11:05-11:50    5  13:40-14:25    6  14:35-15:20
7  15:40-16:25    8  16:35-17:20    9  18:30-19:15
10 19:25-20:10    11 20:20-21:05
```

### 学习通

作业、考试、通知合并；24 小时内截止标红；已交作业、已结束或已交卷考试隐藏；
手动刷新 + 本地缓存 + 刷新冷静期，超过 6 小时提示数据过期；人脸识别课程会提示可能无法同步。

### 天气

优先中国天气网南京实时数据，失败后回退 Open-Meteo、wttr.in；
气象预警来自中国气象局公开接口；拒绝定位时使用江宁校区坐标。

### VPN

学校使用 EnAPP 客户端建立 VPN 隧道，协议未公开。App 提供账号准备、服务器 / 端口复制、
打开 EnAPP、下载入口与 VPN 连接状态检测；**隧道本身仍由 EnAPP 建立**。

### 更新

- 正式版 / 预览版双通道，预览版构建默认检查预览通道；
- 已是最新时提供「重新安装最新版本」；有新版本时只提示升级；
- 检查 GitHub Releases，并对官方源与国内镜像测速，自动选择最快可用镜像；
- **应用内下载 APK 并调起系统安装器**，无需跳转浏览器；使用系统 PackageInstaller，不申请安装未知应用权限；
- 更新日志内置于 App，可离线查看。

## 技术栈

| 层 | 选型 |
| --- | --- |
| 框架 | Flutter 3.24 / Dart 3.5 |
| 浏览器 | flutter_inappwebview 6.x |
| 状态 | provider |
| 存储 | shared_preferences + Android Keystore |
| 网络 | dart:io HttpClient |
| 学习通加密 | encrypt（AES-128-CBC） |

## 目录结构

```
lib/
  app.dart                 应用入口、启动初始化、生命周期
  core/app_info.dart       版本与免责声明
  data/sites.dart          校园服务配置
  models/                  入口、学习通条目
  pages/
    main_shell.dart        底部导航
    onboarding_page.dart   首次初始化
    home_page.dart         入口
    timetable_page.dart    课表
    info_page.dart         信息
    profile_page.dart      我的
    settings_page.dart     设置
    changelog_page.dart    更新日志
    vpn_page.dart          VPN 校外访问
    calendar_page.dart     校历图片查看器
    notice_page.dart       学习通
    login_page.dart        门户登录
    web_page.dart          内置浏览器
  services/                网络、门户、校历、学习通、课表、更新、定位等
  state/                   网络、登录、学习通、天气、设置
  widgets/                 卡片与更新弹窗
android/                   Android 工程与原生通道
docs/                      构建、签名、跨端适配
```

## 快速开始

```powershell
powershell -ExecutionPolicy Bypass -File tool\bootstrap_platforms.ps1
flutter pub get
flutter run
flutter build apk --release
```

环境：Flutter 3.24.5、JDK 17、Android SDK 34、minSdk 23。

GitHub Actions 会在推送 `main` 时构建 APK / AAB；配置签名 Secrets 后使用正式签名。
签名与升级见 [docs/签名与升级.md](docs/签名与升级.md)。

## 已知限制

1. **微信专属页面**只能在微信内置浏览器完成授权；
2. **VPN 隧道**由 EnAPP 建立，App 不包含专有协议；
3. **WakeUp 口令导入**依赖公开适配脚本与 WakeUp 服务，接口变化时可能需要更新适配脚本；
4. **学籍信息**尚未接入教务，页面为后续预留；
5. **课表**自定义时间课程暂不能放入固定节次网格；
6. **天气预警**来自公开接口，可能受分页或地区数据影响；
7. **iOS** 可编译，但 Keystore、相册保存、微信分享等原生能力目前仅 Android 实现。

## 反馈

- GitHub Issues：<https://github.com/njpengqc/NJIT-Pocket/issues>
- 邮箱：<njpengyo@qq.com>

## 文档

- [构建与发布](docs/构建与发布.md)
- [签名与升级](docs/签名与升级.md)
- [iOS 与鸿蒙适配](docs/跨端适配.md)
- [更新日志](CHANGELOG.md)

## 免责声明

NJIT Pocket 是学生开发的非官方客户端，与南京工程学院官方无关。
所有页面与数据均来自学校官方业务系统；请遵守学校网络与信息系统使用规定。
