# Pony Mail Mobile iOS 开发文档

以下命令在 `ponymail-mobile` 根目录执行。通用检查与测试见[移动端开发文档](flutter-development.md)。

## 1. 前置准备

iOS 构建与调试需要在 macOS 上配置 Flutter、Xcode 和 CocoaPods。启动 iOS 模拟器或连接真机后检查环境：

```bash
flutter doctor -v
flutter devices
```

获取依赖并生成代码：

```bash
flutter pub get
flutter gen-l10n
dart run build_runner build
```

如需预缓存 iOS 构建工具或重新安装原生依赖，在 `flutter pub get` 之后执行：

```bash
flutter precache --ios
(cd ios && pod install)
```

## 2. 运行与调试

将 `IOS_ID` 替换为 `flutter devices` 列出的 iOS 模拟器或真机 ID。以下命令会构建、安装并启动调试版：

```bash
flutter run -d IOS_ID --debug
```

真机调试前，先在 `ios/Runner.xcworkspace` 的 Runner 目标中确认开发团队、Bundle Identifier 和签名配置。当前 Bundle Identifier 为 `cn.skstudio.ponymail.ios`。

性能分析和发布模式仅用于真机：

```bash
flutter run -d IOS_ID --profile
flutter run -d IOS_ID --release
```

查看日志与附加调试：

```bash
flutter logs -d IOS_ID
flutter attach -d IOS_ID
```

## 3. 构建与安装

构建模拟器版本并安装到已启动的模拟器，将 `SIMULATOR_ID` 替换为该模拟器的 UDID：

```bash
flutter build ios --debug --simulator
xcrun simctl install SIMULATOR_ID build/ios/iphonesimulator/Runner.app
```

签名配置完成后，构建 Release 并安装到指定真机。注意：`flutter install` 默认会先卸载旧版，可能清除应用本地数据。

```bash
flutter build ios --release
flutter install -d IOS_ID --release
```

如果只需验证编译，可跳过签名。未签名的产物不能直接安装到真机：

```bash
flutter build ios --release --no-codesign
```

## 4. 归档与分发

配置分发签名后，使用以下命令归档并导出 IPA：

```bash
flutter build ipa --release
```

归档位于 `build/ios/archive/`，导出成功后可在 `build/ios/ipa/` 找到 IPA。

## 云端构建

在 GitHub Actions 手动运行 iOS Simulator Build。公共 CI 通过后使用 macOS 构建并上传 ios-simulator，仅用于模拟器，不依赖 Android 签名，不发布 IPA。
