<p align="center"><img src="assets/pony.png" width="112" alt="小马邮箱图标"></p>

<h1 align="center">小马邮箱移动版</h1>

<p align="center"><b>把所有邮箱装进一个亲切的收件箱，支持 Android 和 iOS。</b></p>

<p align="center"><a href="README.md">English</a> | 简体中文</p>

<p align="center">
  <a href="https://flutter.dev"><img alt="Flutter" src="https://img.shields.io/badge/Flutter-%2302569B.svg?logo=flutter&logoColor=white"></a>
  <img alt="平台：Android 和 iOS" src="https://img.shields.io/badge/Platform-Android%20%7C%20iOS-blue.svg">
  <a href="LICENSE"><img alt="许可证：MIT" src="https://img.shields.io/badge/License-MIT-yellow.svg"></a>
</p>

![统一收件箱、邮件详情和深色主题，图中为示例邮件](docs/images/screens_zh.png)

小马邮箱移动版把学校、工作和个人邮件放在一起。它通过标准的 IMAP 和 SMTP 登录各个邮箱，看信、搜索和回复都在一个应用里完成，不必为每家邮箱各装一个应用。

## 为什么用小马邮箱

- **所有账户，一个收件箱。** 可以同时查看全部账户的新邮件，也可以切换到单个账户和它的文件夹。
- **支持标准邮箱。** 只要邮箱允许用密码或授权码登录 IMAP 就能添加。常见服务商的服务器点一下就能填好，你也可以自己填写。
- **没有中转服务器。** 应用直接连接你的邮箱服务商。密码保存在系统的安全存储中，邮件缓存在你的手机上。
- **为日常收发而做。** 写信时自动保存草稿，回信会归入原来的会话，批量操作可以快速清理收件箱。
- **开源，支持两种语言。** 应用和文档都提供简体中文和英文。

## 功能

- 统一收件箱、带未读数的文件夹，以及本地和服务器搜索
- 标为已读、星标、移动和删除，支持单封和批量操作
- 应用运行时通过 IMAP IDLE 接收新邮件并发出通知
- 写信支持附件、简单格式、各账户签名和定时发送
- 显示 HTML 邮件，下载和打开附件，清理附件缓存
- 浅色和深色主题，跟随系统切换

## 使用前请了解

- **登录方式：** 暂不支持 OAuth，强制使用 OAuth 的邮箱无法添加。
- **应用关闭时：** 不会接收新邮件，到期的定时邮件会在下次打开应用时发送。
- **邮件列表：** 每个文件夹显示最新的 50 封，更早的邮件请用搜索查找。
- **尚未提供：** 转发、全部回复、引用原文，以及打开邮件后自动标为已读。
- **远程图片：** HTML 邮件中的图片会自动加载，发件人可能因此得知你打开了邮件。
- **发布：** 目前没有应用商店版本。调试构建无需正式签名，Android 正式构建缺少签名配置时会失败。手动运行 **Mobile verification** 可用 Flutter 3.50.4 执行测试，通过后上传已签名 APK 和 iOS 模拟器应用作为工作流产物，不发布。[签名与工作流配置](flutter-development-android.md)

## 技术栈

| 模块 | 技术选型 |
| --- | --- |
| 基础框架 | [Flutter](https://flutter.dev) / [Dart](https://dart.dev) |
| 状态管理 | [Riverpod](https://riverpod.dev) |
| 路由 | [GoRouter](https://pub.dev/packages/go_router) |
| 持久化 | [Drift](https://drift.simonbinder.eu/) / SQLite |
| 邮件协议 | [enough_mail](https://pub.dev/packages/enough_mail) |
| 模型生成 | [Freezed](https://pub.dev/packages/freezed) / [json_serializable](https://pub.dev/packages/json_serializable) |
| 凭据存储 | [flutter_secure_storage](https://pub.dev/packages/flutter_secure_storage) |
| HTML 渲染 | [flutter_widget_from_html](https://pub.dev/packages/flutter_widget_from_html) |
| 本地通知 | [flutter_local_notifications](https://pub.dev/packages/flutter_local_notifications) |

## 项目结构

```text
lib/
├── core/            # 常量、主题、扩展、基础工具
├── data/            # 数据层：数据库、模型、仓库、服务
│   ├── database/    # Drift 表、映射与数据库读写
│   ├── datasources/ # 远程数据源
│   ├── models/      # Freezed/JSON 模型
│   ├── repositories/
│   └── services/
├── domain/          # 用例与领域逻辑
├── presentation/    # 页面、组件、Riverpod providers
└── l10n/            # ARB 与生成后的国际化代码
```

## 主要页面

- Onboarding / Account Setup
  用于初始化账户、自动发现服务器配置和凭据录入。
- Home / Inbox
  提供统一收件箱、账户切换、文件夹切换和批量操作入口。
- Email Detail
  渲染 HTML 正文并处理附件下载、打开与缓存命中。
- Compose
  支持附件、HTML 内容输入和计划发送。
- Settings
  集中管理账户、通知偏好、实时同步偏好、计划队列和缓存。

## 快速开始

### 1. 获取依赖

先配置 Flutter 和目标平台的开发工具链，运行 `flutter doctor -v` 检查环境。

```bash
git clone https://github.com/Snake-Konginchrist/ponymail-mobile.git
cd ponymail-mobile
flutter pub get
```

### 2. 生成代码

```bash
flutter gen-l10n
dart run build_runner build
```

### 3. 运行

将 `DEVICE_ID` 替换为 `flutter devices` 列出的 Android 或 iOS 真机、模拟器 ID。

```bash
flutter devices
flutter run -d DEVICE_ID
```

### 4. 常用校验

```bash
flutter analyze
flutter test
```

## 开发文档

- [开发文档入口](flutter-development.md)
- [Android 开发文档](flutter-development-android.md)
- [iOS 开发文档](flutter-development-ios.md)

## 开发说明

- 应用的 `pubspec.lock` 应纳入版本控制，使用 `flutter pub get` 解析依赖。
- 本项目使用 `build_runner` 生成 Drift、Freezed 和 JSON 相关代码。
- 国际化文案定义在 `lib/l10n/*.arb`，生成代码由 `flutter gen-l10n` 输出。
- 邮件协议能力基于 `enough_mail`，本地数据持久化使用 Drift。
- UI 与状态管理主要组织在 `lib/presentation` 下，业务读写集中在 `lib/data`。

## 相关项目

[小马邮箱桌面版](https://github.com/Snake-Konginchrist/ponymail-desktop)是独立的 macOS 和 Windows 客户端。

## 参与开发

欢迎提交问题和代码。提交代码前请运行 `flutter analyze` 和 `flutter test`，公开的内容中请删除密码、邮件内容和个人邮箱地址。

## 更新日志

每个版本的变化见[更新日志](CHANGELOG_zh-CN.md)。

## 赞赏支持

小马邮箱（Pony Mail）免费开源。如果它帮到了你，欢迎通过 [Ko-fi](https://ko-fi.com/snakekongin) 或 [Buy Me a Coffee](https://www.buymeacoffee.com/snakekongin) 赞赏：点击下面的徽章，在打开的网页里选择金额并完成支付。也可以用微信扫描赞赏码。点一颗星标也能让更多人看到它。

是否赞赏由你自己决定，支付也由你自己完成。应用不会发起支付或扣款。

<table align="center">
  <tr>
    <td align="center">
      <a href="https://ko-fi.com/snakekongin"><img src="https://ko-fi.com/img/githubbutton_sm.svg" width="220" alt="通过 Ko-fi 赞赏"></a>
      <br><br>
      <a href="https://www.buymeacoffee.com/snakekongin"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" width="220" alt="通过 Buy Me a Coffee 赞赏"></a>
    </td>
    <td align="center"><img src="docs/images/wechat-reward.jpg" width="220" alt="微信赞赏码"></td>
  </tr>
</table>

## Star History

[![Star History Chart](https://api.star-history.com/svg?repos=Snake-Konginchrist/ponymail-mobile&type=Date)](https://www.star-history.com/#Snake-Konginchrist/ponymail-mobile&Date)

## 开源协议

源代码使用 [MIT 许可证](LICENSE)。小马邮箱是非官方同人项目，与 My Little Pony 权利方没有关联，也未获得其认可。角色、名称和以角色为灵感的图像（包括应用图标）不在 MIT 许可范围内。
