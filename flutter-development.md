# Pony Mail Mobile 开发文档

本仓库仅包含 Android 和 iOS 客户端。以下命令均在 `ponymail-mobile` 根目录执行。

## 平台构建与安装

- [Android：运行调试、构建 APK 和 App Bundle、安装 APK](flutter-development-android.md)
- [iOS：模拟器与真机调试、签名、构建与安装](flutter-development-ios.md)

## 通用开发命令

检查目标平台工具链并获取依赖：

```bash
flutter doctor -v
flutter pub get
```

保留并跟踪 Flutter 应用的 `pubspec.lock`，不要手动修改锁文件。

生成国际化、数据模型和数据库代码：

```bash
flutter gen-l10n
dart run build_runner build
```

开发时可另开终端监听模型和数据库变更：

```bash
dart run build_runner watch
```

连接真机或启动模拟器，将 `DEVICE_ID` 替换为 `flutter devices` 列出的目标设备 ID：

```bash
flutter emulators
flutter devices
flutter run -d DEVICE_ID
```

静态检查与测试：

```bash
flutter analyze
flutter test
```

仅在需要清理构建缓存时执行，之后重新生成代码：

```bash
flutter clean
flutter pub get
```
