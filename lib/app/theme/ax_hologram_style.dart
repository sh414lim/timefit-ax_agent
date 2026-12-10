import 'package:flutter/material.dart';

/// The page surface and controls shared by the TimeFit AX chat experience.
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

  ThemeData theme(ThemeData base) {
    final fieldShape = BorderRadius.circular(15);
    final overlayShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(23),
    );
    return base.copyWith(
      colorScheme: base.colorScheme.copyWith(
        primary: accent,
        onPrimary: onAccent,
        surface: canvas,
        onSurface: ink,
        onSurfaceVariant: muted,
        surfaceTint: Colors.transparent,
        outline: line,
      ),
      scaffoldBackgroundColor: canvas,
      canvasColor: canvas,
      dividerColor: line,
      textTheme: base.textTheme.apply(
        fontFamily: 'AxPretendard',
        bodyColor: ink,
        displayColor: ink,
      ),
      dialogTheme: base.dialogTheme.copyWith(
        backgroundColor: canvas,
        surfaceTintColor: Colors.transparent,
        shape: overlayShape,
        titleTextStyle: type(18, 24, weight: 700),
        contentTextStyle: type(14, 20, color: muted),
      ),
      bottomSheetTheme: base.bottomSheetTheme.copyWith(
        backgroundColor: canvas,
        modalBackgroundColor: canvas,
        surfaceTintColor: Colors.transparent,
        shape: overlayShape,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: onAccent,
          minimumSize: const Size(44, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
          textStyle: type(14, 20, weight: 700),
        ),
      ),
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        filled: true,
        fillColor: fill,
        border: OutlineInputBorder(borderRadius: fieldShape),
        enabledBorder: OutlineInputBorder(
          borderRadius: fieldShape,
          borderSide: BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: fieldShape,
          borderSide: BorderSide(color: accent),
        ),
        hintStyle: type(14, 20, color: muted),
        labelStyle: type(14, 20, color: muted),
      ),
    );
  }
}
