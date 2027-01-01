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
- Debug 构建不需要正式签名。所有 Release 命令（包括 APK、App Bundle 和真机运行）都需要以下环境变量，不会回退到调试签名。

## 6. 正式签名与手动验证

在运行命令的终端中，通过本地密钥管理工具注入以下变量，不要将密钥或密码写入仓库：

| 本地环境变量 | GitHub Actions Secret | 内容 |
| --- | --- | --- |
| PM_KEYSTORE | PM_KEYSTORE_BASE64 | 本地为已有密钥库文件的可读绝对路径；GitHub 为该文件内容的 Base64 编码，不是路径 |
| PM_STORE_PASSWORD | PM_STORE_PASSWORD | 密钥库密码 |
| PM_KEY_ALIAS | PM_KEY_ALIAS | 签名密钥别名 |
| PM_KEY_PASSWORD | PM_KEY_PASSWORD | 签名密钥密码 |

在 Actions → Android Release → Run workflow 选择 main。公共 CI 通过后，使用 android-release 环境签名并核验证书。默认只上传 android-release-apk 产物。勾选 publish 将公开新版本，已存在的标签不会覆盖。无需等待 iOS。

本机优先使用不纳入 Git 的 android/key.properties，字段为 storeFile、storePassword、keyAlias、keyPassword。必须沿用首版发布证书，禁止在仓库中保存密码或密钥。

运行 bash scripts/configure-signing.sh 配置仅 main 分支使用的 android-release 环境。推送和 PR 自动测试。Actions 手动构建时默认不发布，确认新版本号后才勾选 publish。
