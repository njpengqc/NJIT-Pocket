# NJIT Pocket

> 南京工程学院一站式校园入口 · 非官方客户端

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
启动时用 `HttpClient` 探测 `http://ehall.njit.edu.cn`：能连通即判定「校园网 · 内网」，
否则探测 `https://ehallsdp.njit.edu.cn` 判定「校外网络」，两者都不通则提示网络不可用。
信息门户会根据结果自动使用内网或外网地址；首页顶部的网络状态胶囊可手动重新检测，
页面加载失败时错误页也提供「切换到校内 / 校外地址重试」。
探测不依赖 WiFi 名称权限，4G、热点场景同样可用。

### 2. 登录态共享与保持
所有站点共用同一个系统 WebView Cookie 容器：在信息门户登录后，
教务等依赖单点登录的系统通常不再要求输入账号。
Cookie 由系统 WebView 持久化到磁盘，重启 App 仍然有效。
设置页提供「清除登录数据」（Cookie + WebStorage），卸载 App 也会清空。
**App 不接触账号密码**，凭据只存在于对应学校网站的登录页与本地 Cookie 中。

### 3. 微信专属页面的降级方案
校园一卡通、消息中心、场馆预约使用微信网页授权，微信会校验请求来源，
第三方 App 的 WebView 无法完成授权（任何客户端都绕过不了）。
因此这三个入口进入的是**引导页**：展示站点二维码（可直接用微信「扫一扫」打开）、
一键复制链接、以及「仍然尝试在应用内打开」的兜底按钮，避免用户看到白屏后不知所措。

### 4. 首页与主题
卡片式首页（渐变色图标、一句话说明、状态标签）、搜索过滤、长按 / 星标置顶、
「继续访问」最近入口、浅色 / 深色 / 跟随系统三种主题，以及品牌图标、启动图。

### 5. 下载与外部跳转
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
    home_page.dart          首页
    web_page.dart           内置浏览器
    wechat_guide_page.dart  微信专属站点的降级引导页
    settings_page.dart      设置
  services/
    cookie_service.dart     Cookie / 登录数据清理
    launcher_service.dart   外部跳转与剪贴板
  state/
    network_controller.dart 内网 / 外网探测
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
- Android SDK：compileSdk 34、minSdk 21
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
2. **教务系统依赖信息门户单点登录**：直接打开可能提示未登录，先进入信息门户登录即可。
3. **内网探测依赖域名可达性**：若学校更换门户域名，请同步修改
   `lib/state/network_controller.dart` 里的两个探测地址。
4. **自签名证书**：若某些 https 站点使用学校自签 CA，需要在
   `android/app/src/main/res/xml/network_security_config.xml` 中信任用户证书，并手动安装根证书。
5. **文件下载交给系统浏览器**：带登录态的动态下载链接可能在浏览器中被拒绝，此时用「复制链接」回到 App 内打开。

## 免责声明
NJIT Pocket 是学生开发的非官方客户端，与南京工程学院官方无关。
所有页面与数据均来自学校各官方业务系统，本应用不收集、不上传任何个人信息。
请遵守学校网络与信息系统使用规定。

## 文档
- [构建与发布](docs/构建与发布.md)
- [iOS 与鸿蒙适配路线](docs/跨端适配.md)
- [更新日志](CHANGELOG.md)
