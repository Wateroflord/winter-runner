import 'package:flutter/material.dart';

/// Цвета семейства Winter Hub: тёмно-синий фон, ледяные акценты.
class W {
  static const bg = Color(0xFF0A1020);
  static const surface = Color(0xFF111A2E);
  static const surface2 = Color(0xFF17223A);
  static const border = Color(0xFF24324F);
  static const text = Color(0xFFEAF2FF);
  static const muted = Color(0xFF8A9BB8);
  static const ice = Color(0xFF7FD8FF);
  static const good = Color(0xFF5EE6A8);
  static const warn = Color(0xFFFFC46B);
  static const bad = Color(0xFFFF6B8A);
}

ThemeData winterTheme() => ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      scaffoldBackgroundColor: W.bg,
      colorScheme: const ColorScheme.dark(primary: W.ice, secondary: W.ice, surface: W.surface),
      appBarTheme: const AppBarTheme(backgroundColor: W.bg, surfaceTintColor: Colors.transparent, foregroundColor: W.text),
      snackBarTheme: const SnackBarThemeData(backgroundColor: W.surface2, contentTextStyle: TextStyle(color: W.text)),
      dialogTheme: const DialogThemeData(backgroundColor: W.surface),
    );

/// «Пиксельный» текст: моноширинный, жирный, с тенью.
TextStyle pixelStyle(double size, {Color color = Colors.white}) => TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w900,
      fontFamily: 'monospace',
      color: color,
      letterSpacing: 1,
      height: 1.15,
      shadows: const [Shadow(color: Color(0xAA000000), offset: Offset(2, 2))],
    );

class PixelButton extends StatelessWidget {
  const PixelButton(this.text, {super.key, required this.onTap, this.secondary = false, this.width = 240});
  final String text;
  final VoidCallback? onTap;
  final bool secondary;
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        child: Material(
          color: onTap == null ? W.surface2 : (secondary ? W.surface2 : W.ice),
          shape: const BeveledRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(6))),
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
              child: Center(child: Text(text, style: pixelStyle(17, color: secondary || onTap == null ? W.text : W.bg).copyWith(shadows: []))),
            ),
          ),
        ),
      );
}

void toast(BuildContext context, String msg) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(msg)));
