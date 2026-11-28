# NJIT Pocket

> 南京工程学院一站式校园入口 · 非官方客户端 · 当前版本 **1.0.1 (Test)**

把 `常用网址.txt` 里的 7 个常用站点收进一个 App：首页卡片直达，站内页面全部用内置浏览器打开，
登录一次即可在不同系统间共享登录态；同时针对「校园内网 / 校外网络」「微信专属页面」做了自动处理。

技术栈是 **Flutter**，一套 Dart 代码即可编译 Android 与 iOS，后续可平滑迁移到鸿蒙。

![App 图标](store/app-icon-1024.png)

## 收录的入口

| 入口 | 地址 | 说明 |
| --- | --- | --- |
| 信息门户 | `ehall.njit.edu.cn`（校内）/ `ehallsdp.njit.edu.cn`（校外） | 按当前网络自动选择 |
| 教务系统 | `jwjxnew.njit.edu.cn/jwglxt/...` | 需先在信息门户登录（单点登录） |
| 校历 | `jwc.njit.edu.cn/jxrl/xxxl.htm` | 直接打开 |
| 智慧报修 | `baoxiu.njit.edu.cn/mnjitrepair/index` | 直接打开 |
| 校园一卡通 | `ecardoffline.njit.edu.cn/...` | 微信 / 企业微信专属 |
| 消息中心 | `mess.njit.edu.cn/dist/?code=...` | 微信 / 企业微信专属 |
| 体育场馆预约 | `booking.njit.edu.cn/sport/client/#/home` | 微信 / 企业微信授权登录 |

站点配置集中在 [`lib/data/sites.dart`](lib/data/sites.dart)，学校调整域名时只改这一处。

## 最快拿到 APK

这台电脑上没有 Flutter / Android SDK，所以工程里内置了两条出包路径：

1. **GitHub Actions（推荐，零本地环境）**：把整个目录推到 GitHub 仓库，进入
   `Actions → Android Build → Run workflow`，等 3～5 分钟，在 Artifacts 里下载
   `njit-pocket-apk`，传到手机即可安装。工作流已写好，不需要改动。
2. **本地 Flutter**：装好 Flutter 3.24.5 + JDK 17 + Android SDK 34 后，按下面
   「快速开始」执行两条命令即可。

## 已实现的能力

### 1. 内外网自动切换
不再用「能不能打开 ehall」判断内网——信息门户在校外也能访问，会把 4G/5G 和其他 WiFi
全部误判成内网。现在按下面的顺序判断：

1. 校园内网域名（`ehall.njit.edu.cn`、`jwjxnew.njit.edu.cn`）是否解析到
   `10/8`、`172.16/12`、`192.168/16` 等私有地址；
2. 检测到 VPN 时，再直接探测只在校园网可达的教务内网地址，连通即视为「通过 VPN 连上校园网」；
3. 否则探测外网门户 `https://ehallsdp.njit.edu.cn` 判断校外网络；
4. 都不通则视为断网。

设置页提供「自动 / 强制内网 / 强制外网」三种判断方式，并显示本次判断的依据（例如
`ehall.njit.edu.cn 解析到内网地址 10.12.3.4`、`检测到 VPN，且教务内网地址可达`），
误判时可以手动兜底。首页顶部的网络状态胶囊可随时重新检测。

### 2. 内置信息门户登录
首页的「登录信息门户」用原生输入框输入学号 / 密码。App 会把门户加载到一个不可见的
WebView 里，由原生输入框把凭据填入学校统一身份认证页面并提交——密码仍然走学校页面
自身的加密逻辑，不需要逆向 CAS 的加密算法。

- 首次登录遇到验证码时，验证码图片会直接显示在登录页，点击可刷新，输入后即可登录，**不需要进网页**；
- 「记住密码」默认开启，密码使用 Android Keystore 的 AES-GCM 加密保存在本地
  （iOS 端暂未实现原生安全存储，会退化为不保存密码），下次打开 App 自动登录；
- 设置页可以查看登录状态、退出登录并清除已保存的密码。

### 3. 教务系统（校外 WebVPN）
校内直接打开教务地址；校外时，App 从信息门户的「教务系统新」应用入口
（`appShow?appId=5904538791462728`）进入，并自动点击详情页的「进入服务」，
由学校 WebVPN 完成跳转。入口地址保存在 App 内，不再依赖逐页扫描。

### 4. 校历直接看图
校历不再当网页打开：App 在后台读取教务处校历页面，识别页面里的学年 / 学期条目，
首次解析成功后会把网址缓存到本地，之后直接按保存的网址解析图片。默认选中当前学年，
也可以切换其他时间段；随后解析出校历图片，在 App 内用图片查看器展示，
支持双指缩放、双击放大、多张左右滑动，并可一键保存当前图片或全部图片到相册。
解析失败时提供「在网页中查看」兜底。

### 5. 登录态持久化与共享
所有站点共用同一个系统 WebView Cookie 容器，登录一次即可在门户、教务等系统间复用。
登录成功和 App 退到后台时会主动调用系统 `CookieManager.flush()` 把 Cookie 写入磁盘，
重启 App 后登录态仍然有效；如果 Cookie 失效但保存了密码，会自动静默重新登录一次。
设置页提供「清除登录数据」（Cookie + WebStorage + 已保存密码）。

### 6. 微信专属页面的降级方案
校园一卡通、消息中心、场馆预约使用微信网页授权，微信会校验请求来源，
第三方 App 的 WebView 无法完成授权（任何客户端都绕过不了）。
这三个入口进入的是**引导页**：提供「发送到微信」（直接调起微信发送链接）、
「打开微信」和「复制链接」，在微信聊天里点开链接即可在微信内置浏览器完成授权，
不再依赖二维码。

### 7. 首页与主题
卡片式首页（渐变色图标、一句话说明、状态标签）、搜索过滤、长按 / 星标置顶、
登录状态卡片、「继续访问」最近入口、浅色 / 深色 / 跟随系统三种主题，以及品牌图标、启动图。
网页右上角提供关闭按钮，不需要一路返回到首页。

### 9. 学习通（作业 / 考试 / 通知）
内置「学习通」入口，把**作业、考试、通知合并**成一个列表，可按类别筛选：
- 作业只显示未完成的；考试跳过已结束和已交卷的；通知正常展示；
- 距离截止不足 24 小时的作业 / 考试会加红加粗，并显示剩余时间；
- 首次使用时输入学习通手机号 / 学号与密码（Android Keystore 加密保存），之后打开即可查看本地缓存；
- 只在**手动刷新**时访问学习通，不会后台定时抓取；刷新有冷静期（默认 5 分钟，可设 1/5/15/30 分钟），
  超过 6 小时未更新会提示数据可能过期；
- 如果老师给课程开启了**人脸识别**，作业、考试与通知可能无法同步，页面会明确提示，需前往学习通查看。

### 10. 下载与外部跳转
- `tel:`、`mailto:`、`weixin://`、`alipays://`、`intent://` 等非 HTTP 链接交给系统处理；
- 无法唤起时自动复制链接并提示；
- WebView 触发文件下载时弹窗展示文件名 / 大小，可选择「用系统下载」或「复制链接」；
- 每个页面都支持刷新、复制链接、用浏览器打开、手势/按钮前进后退、返回键逐级回退。

## 目录结构

```
lib/
  main.dart                 入口，初始化偏好与网络探测
  app.dart                  MaterialApp、主题
  core/app_info.dart        版本、免责声明等常量
  data/sites.dart           7 个入口的配置（改这里即可维护）
  models/site.dart          入口数据模型
  pages/
    home_page.dart          首页（登录入口、搜索、置顶）
    web_page.dart           内置浏览器
    login_page.dart         原生信息门户登录
    calendar_page.dart      校历图片查看器（缩放 / 双击）
    notice_page.dart        学习通通知（手动刷新 / 本地缓存）
    wechat_guide_page.dart  微信专属站点的降级引导页
    settings_page.dart      设置（主题、网络判断、账号、清除数据）
  services/
    cookie_service.dart     Cookie / 登录数据清理 / 原生通道
    credential_store.dart   安全存储中的账号密码
    gallery_service.dart    保存图片到相册
    launcher_service.dart   外部跳转与剪贴板
    headless_web.dart       无界面 WebView 通用封装
    portal_service.dart     门户登录会话（含验证码）、应用入口（appShow）解析
    calendar_service.dart   校历条目、图片抓取与下载
    chaoxing_service.dart   学习通登录与通知只读接口
  state/
    network_controller.dart 内网 / 外网判断（DNS 私有地址 + 手动覆盖）
    auth_controller.dart    信息门户登录状态
    chaoxing_controller.dart 学习通通知缓存与刷新冷静期
    settings_controller.dart 主题、置顶、最近访问
  theme/app_theme.dart      配色与主题
  widgets/site_card.dart    入口卡片
android/                    已定制好的 Android 工程（图标、启动图、清单、签名）
tool/                       初始化脚本与品牌图生成脚本
store/                      商店图标与宣传图
docs/                       构建发布、跨端适配文档
test/sites_test.dart        入口配置的单元测试
```

## 快速开始

### 环境要求
- Flutter **3.24.5**（stable 通道，`>=3.24.0` 即可）
- JDK **17**
- Android SDK：compileSdk 34、minSdk 23
- Windows / macOS 均可

### 首次运行

```powershell
# 1. 补齐 gradle wrapper（仓库不提交二进制）与 iOS 工程
powershell -ExecutionPolicy Bypass -File tool\bootstrap_platforms.ps1

# 2. 拉依赖
flutter pub get

# 3. 连上手机或模拟器后运行
flutter run

# 4. 直接打一个可安装的 release APK
flutter build apk --release
# 产物：build\app\outputs\flutter-apk\app-release.apk
```

macOS / Linux 用 `bash tool/bootstrap_platforms.sh` 代替第 1 步。

> 未配置签名时 release 会使用 debug 签名（可直接安装体验，但不能上架）。
> 正式签名见 [docs/构建与发布.md](docs/构建与发布.md)。

### 用 GitHub Actions 出包
推到 GitHub 后，`Actions → Android Build` 会自动构建，产物在 Artifacts：
- `njit-pocket-apk`：可直接安装的 APK
- `njit-pocket-aab`：上架 Google Play / 国内商店用的 AAB

配好 `KEYSTORE_BASE64`、`KEYSTORE_PASSWORD`、`KEY_ALIAS`、`KEY_PASSWORD` 四个 Secret
就会自动使用正式签名，见构建文档。

## 新增一个入口

```dart
// lib/data/sites.dart 的 Sites.all 里追加：
Site(
  id: 'library',                 // 唯一 id，发布后不要改（用于收藏/最近访问）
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

## 已知限制

1. **微信专属页面无法在 App 内完成授权**：一卡通、消息中心、场馆预约必须到微信里打开，
   App 提供二维码 / 复制链接 / 兜底尝试。若学校后续提供普通网页登录方式，把
   `requiresWeChat` 改为 `false` 即可直接内置。
2. **内网判断依赖 DNS 私有地址**：如果学校把 `ehall.njit.edu.cn` 解析到公网 IP，
   校园网也可能被判断为校外——设置页可以「强制内网」。若学校更换门户域名，请同步修改
   `lib/state/network_controller.dart` 里的探测域名。
3. **验证码**：原生登录页会显示并支持刷新验证码；如果学校登录页结构变化导致取不到验证码，
   会自动退回到应用内网页登录。
4. **WebVPN 地址是动态的**：校外教务地址由门户生成，App 通过读取门户页面获取；
   如果门户改版导致取不到，会提示并打开门户首页，手动点「教务系统」。
5. **校历依赖教务处页面结构**：解析逻辑基于「学年 / 学期链接 + 图片」的通用结构，
   页面大改时可能取不到图片，此时用「在网页中查看」兜底。
6. **自签名证书**：若某些 https 站点使用学校自签 CA，需要在
   `android/app/src/main/res/xml/network_security_config.xml` 中信任用户证书，并手动安装根证书。
7. **文件下载交给系统浏览器**：带登录态的动态下载链接可能在浏览器中被拒绝，此时用「复制链接」回到 App 内打开。

## 免责声明
NJIT Pocket 是学生开发的非官方客户端，与南京工程学院官方无关。
所有页面与数据均来自学校各官方业务系统，本应用不收集、不上传任何个人信息。
请遵守学校网络与信息系统使用规定。

## 文档
- [构建与发布](docs/构建与发布.md)
- [iOS 与鸿蒙适配路线](docs/跨端适配.md)
- [更新日志](CHANGELOG.md)
