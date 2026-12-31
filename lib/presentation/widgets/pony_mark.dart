import 'package:material_ui/material_ui.dart';

/// 使用同一张母图生成系统启动图标。界面内单独裁圆角，保留 iOS 要求的方形源图。
class PonyMark extends StatelessWidget {
  const PonyMark({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    final pixels = (size * MediaQuery.devicePixelRatioOf(context)).ceil();
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * .225),
      child: Image.asset(
        'assets/pony.png',
        width: size,
        height: size,
        cacheWidth: pixels,
        excludeFromSemantics: true,
      ),
    );
  }
}
