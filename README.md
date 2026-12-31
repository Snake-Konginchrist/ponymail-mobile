<p align="center"><img src="assets/pony.png" width="112" alt="Pony Mail icon"></p>

<h1 align="center">Pony Mail Mobile</h1>

<p align="center"><b>All your mailboxes in one friendly inbox, on Android and iOS.</b></p>

<p align="center">English | <a href="README_zh-CN.md">简体中文</a></p>

<p align="center">
  <a href="https://flutter.dev"><img alt="Flutter" src="https://img.shields.io/badge/Flutter-%2302569B.svg?logo=flutter&logoColor=white"></a>
  <img alt="Platforms: Android and iOS" src="https://img.shields.io/badge/Platform-Android%20%7C%20iOS-blue.svg">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/License-MIT-yellow.svg"></a>
</p>

![Unified inbox, message view and dark theme, shown with sample mail](docs/images/screens.png)

Pony Mail Mobile brings school, work and personal mail together. It signs in to each mailbox over standard IMAP and SMTP, so you can read, search and reply from one app instead of installing one for every provider.

## Why Pony Mail

- **One inbox for every account.** See new mail from all your accounts together, or switch to a single account and its folders.
- **Works with standard mail.** Add any mailbox that accepts an IMAP password or app password. One tap fills in the servers for common providers, and you can always enter your own.
- **No Pony Mail server.** The app connects straight to your mail providers. Passwords are kept in the system's secure storage, and mail is cached on your phone.
- **Built for everyday mail.** Drafts save as you write, replies stay in the right conversation, and bulk actions clear a busy inbox quickly.
- **Open source, in two languages.** The app and its documentation are available in English and Simplified Chinese.

## Features

- Unified inbox, folders with unread counts, and local plus server search
- Mark as read, star, move and delete, one message at a time or in bulk
- New mail through IMAP IDLE with notifications while the app is running
- Compose with attachments, simple formatting, per-account signatures and scheduled sending
- HTML messages, and attachment download, opening and cache cleanup
- Light and dark themes that follow the system

## Good to know

- **Sign-in:** OAuth is not supported yet, so providers that require it can't be added.
- **When the app is closed:** new mail isn't fetched, and scheduled mail is sent the next time you open the app.
- **Message list:** each folder shows its 50 newest messages. Use search to find older ones.
- **Not available yet:** forward, reply all, quoting the original message, and marking a message read when you open it.
- **Remote images:** images in HTML messages load automatically, which can tell the sender that you opened the message.
- **Releases:** No store builds yet. Debug builds need no release secrets. Android release builds require `PM_KEYSTORE` (absolute path), `PM_STORE_PASSWORD`, `PM_KEY_ALIAS` and `PM_KEY_PASSWORD`. The manual **Mobile verification** workflow uses `PM_KEYSTORE_BASE64` instead of the path and the same three other GitHub secrets. It runs Flutter 3.50.4 tests, then uploads a signed APK and an iOS simulator app as artifacts without publishing. [Setup](flutter-development-android.md)

## Tech Stack

| Area | Technology |
| --- | --- |
| Framework | [Flutter](https://flutter.dev) / [Dart](https://dart.dev) |
| State management | [Riverpod](https://riverpod.dev) |
| Routing | [GoRouter](https://pub.dev/packages/go_router) |
| Persistence | [Drift](https://drift.simonbinder.eu/) / SQLite |
| Email protocols | [enough_mail](https://pub.dev/packages/enough_mail) |
| Model generation | [Freezed](https://pub.dev/packages/freezed) / [json_serializable](https://pub.dev/packages/json_serializable) |
| Credential storage | [flutter_secure_storage](https://pub.dev/packages/flutter_secure_storage) |
| HTML rendering | [flutter_widget_from_html](https://pub.dev/packages/flutter_widget_from_html) |
| Local notifications | [flutter_local_notifications](https://pub.dev/packages/flutter_local_notifications) |

## Project Structure

```text
lib/
├── core/            # Constants, themes, extensions, and shared utilities
├── data/            # Data layer: databases, models, repositories, and services
│   ├── database/    # Drift tables, mappings, and database access
│   ├── datasources/ # Remote data sources
│   ├── models/      # Freezed/JSON models
│   ├── repositories/
│   └── services/
├── domain/          # Use cases and domain logic
├── presentation/    # Screens, widgets, and Riverpod providers
└── l10n/            # ARB files and generated localization code
```

## Main Screens

- **Onboarding / Account Setup** — Initializes accounts, discovers server settings, and collects credentials.
- **Home / Inbox** — Provides a unified inbox, account and folder switching, and bulk-action entry points.
- **Email Detail** — Renders HTML message bodies and handles attachment download, opening, and cache hits.
- **Compose** — Supports attachments, HTML content editing, and scheduled sending.
- **Settings** — Centralizes account, notification, real-time sync, scheduled-queue, and cache settings.

## Getting Started

### 1. Install dependencies

Set up Flutter and the toolchain for your target platform. Run `flutter doctor -v` to check the setup.

```bash
git clone https://github.com/Snake-Konginchrist/ponymail-mobile.git
cd ponymail-mobile
flutter pub get
```

### 2. Generate code

```bash
flutter gen-l10n
dart run build_runner build
```

### 3. Run the app

Replace `DEVICE_ID` with the ID of an Android or iOS device, Android emulator, or iOS simulator listed by `flutter devices`.

```bash
flutter devices
flutter run -d DEVICE_ID
```

### 4. Run checks

```bash
flutter analyze
flutter test
```

## Development Documentation

- [Development overview](flutter-development.md)
- [Android development](flutter-development-android.md)
- [iOS development](flutter-development-ios.md)

## Development Notes

- Keep the app's `pubspec.lock` under version control. Use `flutter pub get` to resolve dependencies.
- This project uses `build_runner` to generate Drift, Freezed, and JSON-related code.
- Localized copy is defined in `lib/l10n/*.arb`; generated code is produced with `flutter gen-l10n`.
- Email protocol functionality is provided by `enough_mail`, while local persistence uses Drift.
- UI and state management are primarily organized under `lib/presentation`; data reads and writes are centralized under `lib/data`.

## Related project

[Pony Mail Desktop](https://github.com/Snake-Konginchrist/ponymail-desktop) is a separate client for macOS and Windows.

## Contributing

Bug reports and pull requests are welcome. Run `flutter analyze` and `flutter test` before you send a change, and remove passwords, message contents and personal addresses from anything you post.

## Changelog

See the [changelog](CHANGELOG.md) for what is in each version.

## Support the project

Pony Mail is free and open source. If it helps you, you can support its development on [Ko-fi](https://ko-fi.com/snakekongin) or [Buy Me a Coffee](https://www.buymeacoffee.com/snakekongin): select a badge below, then choose an amount and pay on the page that opens. If you use WeChat, you can also scan the appreciation code. A star also helps other people find the project.

Supporting the project is your choice, and you make the payment yourself. The app never starts a payment or charges you.

<table align="center">
  <tr>
    <td align="center">
      <a href="https://ko-fi.com/snakekongin"><img src="https://ko-fi.com/img/githubbutton_sm.svg" width="220" alt="Support me on Ko-fi"></a>
      <br><br>
      <a href="https://www.buymeacoffee.com/snakekongin"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" width="220" alt="Buy Me a Coffee"></a>
    </td>
    <td align="center"><img src="docs/images/wechat-reward.jpg" width="220" alt="WeChat appreciation code"></td>
  </tr>
</table>

## Star History

[![Star History Chart](https://api.star-history.com/svg?repos=Snake-Konginchrist/ponymail-mobile&type=Date)](https://www.star-history.com/#Snake-Konginchrist/ponymail-mobile&Date)

## License

The source code is released under the [MIT License](LICENSE). Pony Mail is an unofficial fan-made project and is not affiliated with or endorsed by the owners of My Little Pony. Characters, names and character-inspired artwork, including the app icon, are not covered by the MIT License.
