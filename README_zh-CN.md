# PonyMail Mobile

[English](README.md) | 简体中文

[![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?logo=flutter&logoColor=white)](https://flutter.dev)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

PonyMail Mobile 是一款使用 Flutter 构建的 Android 和 iOS 邮件客户端。你可以在统一收件箱中管理多个账户的邮件，使用本地缓存、附件管理和批量操作功能。

## 特性

- 多账户管理与安全凭据存储
- IMAP / SMTP 账户接入与自动发现配置
- 统一收件箱与多文件夹浏览
- 基于 Drift / SQLite 的本地邮件缓存
- HTML 邮件正文渲染
- 附件下载、打开、缓存与清理
- 定时发送与计划队列恢复
- 实时同步入口与通知偏好配置
- 邮件列表多选、批量移动、批量删除、批量已读/未读、批量星标
- 中英文国际化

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
│   ├── datasources/ # 本地与远程数据源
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
git clone https://github.com/sihuangtech/ponymail-mobile.git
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

## Star History

[![Star History Chart](https://api.star-history.com/svg?repos=sihuangtech/ponymail-mobile&type=Date)](https://www.star-history.com/#sihuangtech/ponymail-mobile&Date)

## 开源协议

本项目采用 **MIT License**。详见 [LICENSE](LICENSE)。
