# NJIT Pocket

<p align="center">
  <img src="store/app-icon-1024.png" width="120" alt="NJIT Pocket 图标">
</p>

<p align="center">
  <strong>南京工程学院 · 一站式校园入口</strong><br>
  非官方客户端 · Flutter · Android 6.0+
</p>

<p align="center">
  <img alt="version" src="https://img.shields.io/badge/version-1.0.1%20(Test)-blue">
  <img alt="platform" src="https://img.shields.io/badge/platform-Android%20%7C%20iOS-lightgrey">
  <img alt="flutter" src="https://img.shields.io/badge/Flutter-3.24-02569B">
</p>

> NJIT Pocket 是由学生开发的**非官方**客户端，与南京工程学院官方无关。
> 所有页面与数据均来自学校各官方业务系统，应用不收集、不上传任何个人信息。

---

## 这是什么

把常用的校园服务收进一个 App：信息门户、教务、校历、智慧报修、一卡通、消息中心、
体育场馆预约，以及学习通的作业 / 考试 / 通知。

- 站内页面全部用**内置浏览器**打开，登录一次即可在不同系统间共享登录态；
- 自动判断**校园内网 / 校外网络**，校外通过信息门户的 WebVPN 打开教务；
- 校历直接解析成图片查看，可缩放、可保存；
- 微信专属服务提供「发送到微信 / 打开微信」的引导，而不是白屏；
- 学习通只读作业、考试、通知，手动刷新、本地缓存，不做后台定时任务。

## 功能一览

| 模块 | 能力 |
| --- | --- |
| 校园入口 | 9 个常用服务卡片直达，支持搜索、置顶、最近访问 |
| 页面结构 | 底部导航：入口 / 课表 / 信息 / 我的 |
| 课表 | 兼容 NexioSchedule 导出的 JSON，支持文件 / 粘贴导入、周次切换与课程详情 |
| VPN | 校外访问说明、学校账号准备与 EnAgent 客户端启动 |
| 首次初始化 | 首次启动进入设置卡片：定位权限、信息门户登录、完成进入 |
| 信息门户登录 | 原生输入框登录，验证码直接在 App 内显示与刷新，密码可选安全保存 |
| 网络判断 | 私有地址 / VPN / 外网门户三级判断，可手动指定内网或外网 |
| 教务系统 | 校内直连；校外从门户「教务系统新」入口进入，自动点击「进入服务」 |
| 校历 | 识别学年 / 学期，正文大图查看，双指缩放、双击放大，保存到相册 |
| 学习通 | 作业、考试、通知合并展示；临期标红；已交 / 已结束自动隐藏 |
| 天气 | 定位或默认江宁校区，显示实时温度与气象预警 |
| 微信专属服务 | 一键发送到微信、打开微信、复制链接，在微信内完成授权 |
| 外观 | 浅色 / 深色 / 跟随系统，卡片式首页，品牌图标与启动图 |
| 缓存 | 校历图片本地缓存；设置中可清理缓存 |

## 支持的服务

| 入口 | 地址 | 说明 |
| --- | --- | --- |
| 信息门户 | `ehall.njit.edu.cn`（校内）/ `ehallsdp.njit.edu.cn`（校外） | App 内登录，按网络自动选择地址 |
| 教务系统 | `jwjxnew.njit.edu.cn/jwglxt/...` | 依赖门户单点登录，校外走 WebVPN |
| 校历 | `jwc.njit.edu.cn/jxrl/xxxl.htm` | 解析为图片，在 App 内查看 |
| 智慧报修 | `baoxiu.njit.edu.cn/mnjitrepair/index` | 使用门户登录态打开 |
| 校园一卡通 | `ecardoffline.njit.edu.cn/...` | 微信 / 企业微信专属 |
| 消息中心 | `mess.njit.edu.cn/dist/` | 微信 / 企业微信专属 |
| 体育场馆预约 | `booking.njit.edu.cn/sport/client/#/home` | 微信 / 企业微信授权登录 |
| 学习通 | `notice.chaoxing.com` 等 | 作业 / 考试 / 通知只读，手动刷新 |
| VPN 访问 | `it.njit.edu.cn/cyfw/xxfw1/xwfw.htm` | 学校校外访问说明与配置入口 |

入口配置集中在 [`lib/data/sites.dart`](lib/data/sites.dart)，学校调整域名时只需改这一处。

---

## 实现亮点

### 1. 内外网判断

不再用「能否打开 ehall」判断内网——信息门户在校外也能访问，会把 4G/5G 和其他 WiFi
全部误判成内网。现在的判断顺序：

1. 校园内网域名（`ehall.njit.edu.cn`、`jwjxnew.njit.edu.cn`）是否解析到
   `10/8`、`172.16/12`、`192.168/16` 等私有地址；
2. 检测到 VPN 时，直接探测只在校园网可达的教务内网地址；
3. 否则探测外网门户 `https://ehallsdp.njit.edu.cn`；
4. 都不可用则视为断网。

设置页提供「自动 / 强制内网 / 强制外网」，并显示本次判断依据；首页网络状态胶囊可随时重测。

### 2. 信息门户登录

- 原生输入框输入学号 / 密码，App 在隐藏 WebView 中把凭据填入学校统一身份认证页面并提交；
- 密码仍由学校页面自身加密，App 不需要逆向 CAS 加密算法；
- 验证码图片直接显示在登录页，点击可刷新；
- 可勾选「记住密码」，密码使用 **Android Keystore（AES-GCM）** 加密保存在本机；
- 登录状态通过 Cookie 持久化，App 退到后台时主动 `flush`，重启后自动恢复。

### 3. 教务系统

校内直接打开教务地址。校外时：

1. 打开信息门户的「教务系统新」应用（`appShow?appId=5904538791462728`）；
2. 自动点击详情页的「进入服务」；
3. 捕获门户打开的新窗口 / 跳转地址，由学校 WebVPN 进入教务。

如果门户改版导致无法自动打开，会回退到门户首页，可手动点击「教务系统」。

### 4. 校历

- 后台读取教务处校历页，识别学年 / 学期条目并缓存网址；
- 默认选中当前学年，可切换其他时间段；
- 只提取正文区域的最大图片，过滤 logo、图标与横幅；
- 支持双指缩放、双击放大、多张左右滑动，保存当前或全部图片到相册。

### 5. 学习通

- 作业、考试、通知**合并为一个列表**，可按类别筛选；
- 距离截止 ≤24 小时的条目标题与剩余时间**红色加粗**；
- 已交作业、已结束或已交卷考试自动隐藏；
- 首次登录保存账号（Android Keystore），之后复用 Cookie；
- **只在手动刷新时访问学习通**，不会后台定时抓取；
- 刷新冷静期可设为 1 / 5 / 15 / 30 分钟（默认 5 分钟），超过 6 小时未更新会提示数据可能过期；
- 如果课程启用了**人脸识别**，作业 / 考试 / 通知可能无法同步，页面会明确提示。

### 6. 微信专属服务

一卡通、消息中心、场馆预约依赖微信网页授权，任何第三方 App 的 WebView 都无法完成授权。
因此这三个入口进入引导页，提供：

- **发送到微信**：直接调起微信发送链接；
- **打开微信**：跳转微信客户端；
- **复制链接**：手动粘贴到聊天或文件传输助手。

在微信聊天里点开链接，即可在微信内置浏览器完成授权。

### 7. 初始化、天气与缓存

- 首次启动进入初始化卡片，依次配置定位权限与信息门户登录（均可跳过）；之后启动只自动恢复登录，不再反复弹出；
- 首页与「信息」页天气卡片显示实时温度、体感、位置，并展示南京 / 江宁 / 江苏的气象预警；
- 天气以 Open-Meteo 为主、wttr.in 兜底；
- 校历图片访问一次后写入本地缓存，下次打开直接读缓存；设置页「清理缓存」会显示当前缓存大小，可删除校历图片与天气缓存；
- 设置页预留「检查更新」入口，后续版本接入自动更新。

### 8. 登录态共享与隐私

- 所有站点共用同一个系统 WebView Cookie 容器；
- 登录成功和 App 退到后台时主动写入磁盘，避免重启掉登录；
- 如果 Cookie 失效但保存了密码，会静默重新登录一次；
- 设置页可一键「清除登录数据」（Cookie + WebStorage + 已保存密码）。

---

## 技术栈

| 层 | 选型 |
| --- | --- |
| 框架 | Flutter 3.24 / Dart 3.5 |
| 内置浏览器 | `flutter_inappwebview` 6.x（含无界面 WebView） |
| 状态管理 | `provider` |
| 本地存储 | `shared_preferences` + Android Keystore（原生通道） |
| 网络 | `dart:io` HttpClient |
| 学习通登录加密 | `encrypt`（AES-128-CBC） |

一套 `lib/` 代码可编译 Android 与 iOS；iOS 的原生安全存储、相册保存、微信分享等能力
目前只实现了 Android 端，详见 [跨端适配](docs/跨端适配.md)。

## 目录结构

```
lib/
  main.dart                   入口，初始化偏好、网络与账号状态
  app.dart                    MaterialApp、主题、Cookie 落盘
  core/app_info.dart          版本、免责声明等常量
  data/sites.dart             全部入口配置
  models/
    site.dart                 入口模型
    xxt_item.dart             学习通统一条目（作业 / 考试 / 通知）
  pages/
    home_page.dart            首页（登录、搜索、置顶、网络状态）
    web_page.dart             内置浏览器（关闭 / 回退 / 下载 / 外链）
    login_page.dart           信息门户原生登录（验证码 / 记住密码）
    calendar_page.dart        校历图片查看器
    notice_page.dart          学习通列表（筛选 / 临期提醒 / 缓存）
    wechat_guide_page.dart    微信服务引导页
    settings_page.dart        设置（主题 / 网络 / 账号 / 清除数据）
  services/
    portal_service.dart       门户登录会话、appShow 应用启动
    calendar_service.dart     校历条目与图片解析、下载
    chaoxing_service.dart     学习通登录与只读接口
    credential_store.dart     Keystore 安全存储
    gallery_service.dart      保存图片到相册
    launcher_service.dart     外链 / 微信分享 / 剪贴板
    cookie_service.dart       Cookie 落盘与清理
    headless_web.dart         无界面 WebView 封装
  state/
    network_controller.dart   内网 / 外网判断
    auth_controller.dart      门户登录状态
    chaoxing_controller.dart  学习通缓存、冷静期与过期提示
    settings_controller.dart  主题、置顶、最近访问
  theme/app_theme.dart        配色与主题
  widgets/site_card.dart      入口卡片
android/                      已定制的 Android 工程（图标、启动图、清单、签名）
tool/                         平台初始化脚本、品牌图生成脚本
store/                        商店图标与宣传图
docs/                         构建发布、iOS / 鸿蒙适配文档
test/sites_test.dart          入口配置单元测试
```

---

## 快速开始

### 环境要求

- Flutter **3.24.5**（stable，`>=3.24.0`）
- JDK **17**
- Android SDK：`compileSdk 34`、`minSdk 23`
- Windows / macOS 均可，iOS 需要 macOS + Xcode

### 首次运行

```powershell
# 1. 补齐 gradle wrapper（仓库不提交二进制）与 iOS 工程
powershell -ExecutionPolicy Bypass -File tool\bootstrap_platforms.ps1

# 2. 拉依赖
flutter pub get

# 3. 连接手机或模拟器运行
flutter run

# 4. 构建 release APK
flutter build apk --release
# 产物：build\app\outputs\flutter-apk\app-release.apk
```

macOS / Linux 用 `bash tool/bootstrap_platforms.sh` 代替第 1 步。

> 未配置签名时 release 使用 debug 签名，可直接安装体验，但不能上架。
> 正式签名见 [构建与发布](docs/构建与发布.md)。

### GitHub Actions 自动出包

推送到 `main` 或手动触发 `Actions → Android Build`，3～5 分钟后在 Artifacts 下载：

- `njit-pocket-apk`：可直接安装的 APK
- `njit-pocket-aab`：上架商店用的 AAB

配置以下 Secrets 后会自动使用正式签名：

`KEYSTORE_BASE64`、`KEYSTORE_PASSWORD`、`KEY_ALIAS`、`KEY_PASSWORD`

## 新增一个入口

```dart
// lib/data/sites.dart 的 Sites.all 里追加：
Site(
  id: 'library',                 // 唯一 id，发布后不要改（用于置顶 / 最近访问）
  name: '图书馆',
  summary: '借阅、续借与座位预约',
  category: SiteCategory.study,
  icon: Icons.local_library_rounded,
  colors: <Color>[Color(0xFF0F5C6B), Color(0xFF17A2B8)],
  url: 'https://lib.njit.edu.cn',
  requiresWeChat: false,         // 只能微信打开时置 true
  viaPortal: false,              // 需先登录门户时置 true
),
```

---

## 隐私与权限

**应用不收集、不上传任何个人信息。** 所有请求直接发往学校或学习通的官方域名。

| 数据 | 存放位置 | 说明 |
| --- | --- | --- |
| 门户 / 学习通账号密码 | Android Keystore 加密后存本机 | 仅在登录时使用；未勾选「记住密码」则不保存 |
| 登录 Cookie | 系统 WebView / 本机 | 用于维持登录态，可在设置中清除 |
| 学习通缓存、校历网址 | 本机 SharedPreferences | 可在对应页面刷新或退出登录时清除 |
| 天气数据、校历图片 | 本机缓存 | 设置 → 清理缓存可删除 |

Android 权限：

- `INTERNET`、`ACCESS_NETWORK_STATE`、`ACCESS_WIFI_STATE`：访问网站与判断网络；
- `ACCESS_COARSE_LOCATION`、`ACCESS_FINE_LOCATION`：获取当前位置用于天气；拒绝后使用默认校区；
- `WRITE_EXTERNAL_STORAGE`（仅 Android 9 及以下）：保存校历图片。

没有使用定位、相机、通讯录、麦克风等权限。

## 已知限制

1. **微信专属页面无法在 App 内完成授权**：一卡通、消息中心、场馆预约必须在微信里打开，
   App 提供发送到微信 / 打开微信 / 复制链接。
2. **内网判断依赖 DNS 与 VPN 探测**：如果学校把门户域名解析到公网 IP，可能判断为校外，
   可在设置页切换「强制内网」。
3. **门户登录页结构变化**：验证码取不到时会自动退回应用内网页登录。
4. **教务 WebVPN 依赖门户页面**：校外通过「教务系统新 → 进入服务」跳转；门户改版时可能
   需要手动在门户里点击教务。
5. **校历依赖教务处页面结构**：页面大改时可能取不到图片，可切到网页查看。
6. **学习通可能要求验证码 / 二次验证 / 人脸识别**：验证码需先在浏览器登录一次；
   启用真人验证或人脸识别的课程无法自动同步。
7. **自签名证书**：若学校使用自签 CA，需要在
   `android/app/src/main/res/xml/network_security_config.xml` 中信任用户证书并安装根证书。
8. **文件下载交给系统**：带登录态的动态下载链接可能被浏览器拒绝，此时用「复制链接」回到 App。
9. **iOS 平台能力未完全实现**：项目可编译 iOS，但 Keystore、相册保存、微信分享等原生通道
   目前只提供 Android 实现。

## 常见问题

**Q：校外打不开教务？**
先确认已登录信息门户；App 会打开「教务系统新」并自动点「进入服务」。若停在门户详情页，
可在门户里手动点击一次。若出现 `404.html`，通常是 WebVPN 目标路径问题，请把完整地址反馈。

**Q：学习通列表是空的？**
先手动刷新；若提示登录失效请重新登录。学习通对非常用设备可能要求验证码；启用
人脸识别的课程无法读取作业 / 考试 / 通知。

**Q：为什么微信页面不能直接在 App 里打开？**
微信网页授权会校验来源浏览器，只有微信内置浏览器能完成 OAuth，第三方客户端无法绕过。

**Q：换手机 / 重装后还要重新登录吗？**
需要。账号密码与 Cookie 只保存在本机，不会上传，也不会跨设备同步。

**Q：如何彻底清除数据？**
设置 → 登录与隐私 → 清除登录数据；学习通页面右上角菜单 → 退出学习通账号。

## 文档

- [构建与发布](docs/构建与发布.md)
- [签名与升级](docs/签名与升级.md)
- [iOS 与鸿蒙适配路线](docs/跨端适配.md)
- [更新日志](CHANGELOG.md)

## 致谢

学习通的登录加密与只读接口参考了开源项目
[xxt-assistant](https://github.com/led629263224-cmyk/xxt-assistant) 与
[Xuexitong-mcp](https://github.com/DanMo661/Xuexitong-mcp) 的公开结论，
仅用于读取自己的作业、考试与通知。

## 免责声明

NJIT Pocket 是学生开发的非官方客户端，与南京工程学院官方无关。
所有页面与数据均来自学校各官方业务系统，本应用不收集、不上传任何个人信息。
请遵守学校网络与信息系统使用规定；使用本应用产生的任何后果由使用者自行承担。
