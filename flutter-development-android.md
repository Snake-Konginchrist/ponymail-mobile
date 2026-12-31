# Pony Mail Mobile Android 开发文档

以下命令在 `ponymail-mobile` 根目录执行。通用检查与测试见[移动端开发文档](flutter-development.md)。

## 1. 前置准备

配置 Flutter、Android SDK 和 JDK 17，确保能在终端调用 Android SDK Platform-Tools 中的 `adb`。连接真机或启动模拟器后检查环境：

```bash
flutter doctor -v
flutter devices
adb devices
```

获取依赖并生成代码：

```bash
flutter pub get
flutter gen-l10n
dart run build_runner build
```

## 2. 运行与调试

将 `ANDROID_ID` 替换为 `flutter devices` 列出的 Android 设备 ID。以下命令会构建、安装并启动调试版：

```bash
flutter run -d ANDROID_ID --debug
```

在真机上按需选择性能分析或发布模式：

```bash
flutter run -d ANDROID_ID --profile
flutter run -d ANDROID_ID --release
```

查看日志与附加调试：

```bash
flutter logs -d ANDROID_ID
flutter attach -d ANDROID_ID
adb -s ANDROID_ID logcat
```

## 3. 构建

构建 Debug APK：

```bash
flutter build apk --debug
```

构建 Release APK：

```bash
flutter build apk --release
```

构建 Release App Bundle：

```bash
flutter build appbundle --release
```

首次构建优先使用上述 Flutter 命令。仓库不跟踪 Gradle Wrapper 脚本和 JAR；待 Flutter 补齐这些文件后，也可直接调用 Gradle：

```bash
(cd android && ./gradlew assembleDebug assembleRelease bundleRelease)
```

## 4. 安装 APK

将 `ANDROID_ID` 替换为 `adb devices` 中状态为 `device` 的序列号。构建完成后，按需选择一个 APK 安装：

```bash
adb -s ANDROID_ID install -r build/app/outputs/flutter-apk/app-debug.apk
adb -s ANDROID_ID install -r build/app/outputs/flutter-apk/app-release.apk
```

App Bundle 输出到 `build/app/outputs/bundle/release/app-release.aab`，不能直接用 `adb install` 安装。

## 5. 说明

- Android 包名当前为 `cn.skstudio.ponymail.android`
- 当前 `release` 构建配置仍使用 debug signing，仅适合本地验证
- 正式发版前需要补充 keystore、签名配置和版本管理流程
