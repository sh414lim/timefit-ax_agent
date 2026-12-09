import 'package:flutter/material.dart';

/// Mobile chat palette. Business previews and the split view keep their own
/// visual tokens.
class AxHologramStyle {
  AxHologramStyle.of(BuildContext context)
    : dark = Theme.of(context).brightness == Brightness.dark;

  final bool dark;

  Color get canvas => tone(0xFFFFFFFF, 0xFF101A2C);
  Color get ink => tone(0xFF152137, 0xFFEDF4FF);
  Color get muted => tone(0xFF53647B, 0xFFA9BBD4);
  Color get fill => tone(0xFFF1F4F9, 0xFF1C2940);
  Color get line => tone(0xFFE1E8F2, 0xFF30405B);
  Color get accent => tone(0xFF2159E7, 0xFF92B9FF);
  Color get onAccent => tone(0xFFFFFFFF, 0xFF0C234B);
  Color get selection => tone(0xFFE9F0FF, 0xFF233B68);
  Color get selectionLine => tone(0xFFA4BDFF, 0xFF6689CF);
  Color get warningFill => tone(0xFFFFF6E2, 0xFF32291D);
  Color get warningText => tone(0xFF674400, 0xFFFFDC91);
  Color get failureFill => tone(0xFFFFF1F3, 0xFF382235);
  Color get failureText => tone(0xFF992C43, 0xFFFFBAC2);

  Color tone(int light, int dark) => Color(this.dark ? dark : light);

  static double pagePadding(double width) => width <= 343 ? 16 : 22;

  static double touchSize(BuildContext context) =>
      Theme.of(context).platform == TargetPlatform.android ? 48 : 44;

  TextStyle type(
    double size,
    double lineHeight, {
    int weight = 400,
    double tracking = -.2,
    Color? color,
  }) => TextStyle(
    fontFamily: 'AxPretendard',
    fontVariations: [FontVariation('wght', weight.toDouble())],
    fontSize: size,
    height: lineHeight / size,
    letterSpacing: tracking,
    color: color ?? ink,
  );
}
