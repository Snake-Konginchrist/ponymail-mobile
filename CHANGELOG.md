# Changelog

[简体中文](CHANGELOG_zh-CN.md)

This file lists the notable changes in each version. It follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and version numbers follow [Semantic Versioning](https://semver.org/).

## [0.1.1]

Show partial sync failures in the unified inbox and discard stale refreshes after switching accounts. Android releases now require a dedicated signing key.

## [0.1.0] - 2027-01-01

The first version of Pony Mail for Android and iOS.

### Added

- Unified inbox for several IMAP and SMTP accounts, with folders and unread counts.
- Local and server search.
- Mark as read, star, move and delete, one message at a time or in bulk.
- New mail through IMAP IDLE, with notifications while the app is running.
- Compose with attachments, simple formatting, per-account signatures, saved drafts and scheduled sending.
- HTML messages, and attachment download, opening and cache cleanup.
- Light and dark themes, in English and Simplified Chinese.
- Passwords are kept in the system's secure storage.

### Fixed before release

- Line breaks in sent messages, and replies that didn't stay in the original conversation.
- Empty message bodies in search results.
- Message lists and unread counts that didn't update when new mail arrived.

### Known limits

- OAuth sign-in is not supported, so providers that require it can't be added.
- New mail isn't fetched while the app is closed, and scheduled mail is sent the next time you open it.
- Forward, reply all, quoting the original message and marking a message read when you open it are not available yet.
- Images in HTML messages load automatically.
- There are no store builds yet, and the Android release build still uses a debug signing key.

[0.1.0]: https://github.com/Snake-Konginchrist/ponymail-mobile/tree/v0.1.0
