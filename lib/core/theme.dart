import 'package:flutter/material.dart';

/// Height of the top navigation bar (not counting the phone status bar inset).
const double kBarHeight = 62;

/// Space pages must leave at the top so content starts below the app bar.
double barInset(BuildContext context) =>
    kBarHeight + MediaQuery.paddingOf(context).top;

/// Same colour with a different opacity (avoids deprecated withOpacity).
Color fade(Color c, double opacity) =>
    c.withAlpha((opacity.clamp(0.0, 1.0) * 255).round());

/// Static brand constants and context-aware light/dark palette accessor.
class AppColors {
  static const primary = Color(0xFF1877F2); // Facebook clinical blue
  static const primaryDark = Color(0xFF0E4F9E);
  static const primarySoft = Color(0xFFE7F3FF);
  static const accent = Color(0xFF009688); // clinical hospital teal
  static const greenAction = Color(0xFF42B72A); // Facebook registration / action green
  static const ink = Color(0xFF1C1E21);
  static const muted = Color(0xFF65676B);
  static const bg = Color(0xFFF0F2F5); // Facebook feed canvas
  static const surface = Color(0xFFFFFFFF);
  static const inputBg = Color(0xFFF5F6F7);
  static const hoverBg = Color(0xFFE4E6EB);
  static const line = Color(0xFFDADDE1);
  static const danger = Color(0xFFE41E3F);
  static const success = Color(0xFF2E9E5B);
  static const warning = Color(0xFFF7B928);

  static AppPalette of(BuildContext context) =>
      Theme.of(context).extension<AppPalette>() ?? AppPalette.light;
}

@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  final Color primary;
  final Color primaryDark;
  final Color primarySoft;
  final Color accent;
  final Color greenAction;
  final Color ink;
  final Color muted;
  final Color bg;
  final Color surface;
  final Color inputBg;
  final Color hoverBg;
  final Color line;
  final Color danger;
  final Color success;
  final Color warning;
  final Color warningBg;
  final Color captchaBg;
  final Color captchaInk;

  const AppPalette({
    required this.primary,
    required this.primaryDark,
    required this.primarySoft,
    required this.accent,
    required this.greenAction,
    required this.ink,
    required this.muted,
    required this.bg,
    required this.surface,
    required this.inputBg,
    required this.hoverBg,
    required this.line,
    required this.danger,
    required this.success,
    required this.warning,
    required this.warningBg,
    required this.captchaBg,
    required this.captchaInk,
  });

  static const light = AppPalette(
    primary: Color(0xFF1877F2),
    primaryDark: Color(0xFF0E4F9E),
    primarySoft: Color(0xFFE7F3FF),
    accent: Color(0xFF009688),
    greenAction: Color(0xFF42B72A),
    ink: Color(0xFF1C1E21),
    muted: Color(0xFF65676B),
    bg: Color(0xFFF0F2F5),
    surface: Color(0xFFFFFFFF),
    inputBg: Color(0xFFF5F6F7),
    hoverBg: Color(0xFFE4E6EB),
    line: Color(0xFFDADDE1),
    danger: Color(0xFFE41E3F),
    success: Color(0xFF2E9E5B),
    warning: Color(0xFFF7B928),
    warningBg: Color(0xFFFFF8E6),
    captchaBg: Color(0xFFF1F3F6),
    captchaInk: Color(0xFF1A222D),
  );

  static const dark = AppPalette(
    primary: Color(0xFF2D88FF),
    primaryDark: Color(0xFF1877F2),
    primarySoft: Color(0xFF263951),
    accent: Color(0xFF26A69A),
    greenAction: Color(0xFF42B72A),
    ink: Color(0xFFE4E6EB),
    muted: Color(0xFFB0B3B8),
    bg: Color(0xFF18191A),
    surface: Color(0xFF242526),
    inputBg: Color(0xFF3A3B3C),
    hoverBg: Color(0xFF3A3B3C),
    line: Color(0xFF3E4042),
    danger: Color(0xFFFF5C75),
    success: Color(0xFF45BD62),
    warning: Color(0xFFF7B928),
    warningBg: Color(0xFF332B14),
    captchaBg: Color(0xFF2D3136),
    captchaInk: Color(0xFFE4E6EB),
  );

  @override
  AppPalette copyWith({
    Color? primary,
    Color? primaryDark,
    Color? primarySoft,
    Color? accent,
    Color? greenAction,
    Color? ink,
    Color? muted,
    Color? bg,
    Color? surface,
    Color? inputBg,
    Color? hoverBg,
    Color? line,
    Color? danger,
    Color? success,
    Color? warning,
    Color? warningBg,
    Color? captchaBg,
    Color? captchaInk,
  }) {
    return AppPalette(
      primary: primary ?? this.primary,
      primaryDark: primaryDark ?? this.primaryDark,
      primarySoft: primarySoft ?? this.primarySoft,
      accent: accent ?? this.accent,
      greenAction: greenAction ?? this.greenAction,
      ink: ink ?? this.ink,
      muted: muted ?? this.muted,
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      inputBg: inputBg ?? this.inputBg,
      hoverBg: hoverBg ?? this.hoverBg,
      line: line ?? this.line,
      danger: danger ?? this.danger,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      warningBg: warningBg ?? this.warningBg,
      captchaBg: captchaBg ?? this.captchaBg,
      captchaInk: captchaInk ?? this.captchaInk,
    );
  }

  @override
  AppPalette lerp(covariant ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      primary: Color.lerp(primary, other.primary, t)!,
      primaryDark: Color.lerp(primaryDark, other.primaryDark, t)!,
      primarySoft: Color.lerp(primarySoft, other.primarySoft, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      greenAction: Color.lerp(greenAction, other.greenAction, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      inputBg: Color.lerp(inputBg, other.inputBg, t)!,
      hoverBg: Color.lerp(hoverBg, other.hoverBg, t)!,
      line: Color.lerp(line, other.line, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningBg: Color.lerp(warningBg, other.warningBg, t)!,
      captchaBg: Color.lerp(captchaBg, other.captchaBg, t)!,
      captchaInk: Color.lerp(captchaInk, other.captchaInk, t)!,
    );
  }
}

/// Standard Facebook-style elevated card decoration for light and dark clinical blocks.
BoxDecoration fbCardDecoration(
  BuildContext context, {
  Color? color,
  Color? borderColor,
  double radius = 10,
  bool shadow = true,
}) {
  final p = AppColors.of(context);
  final dark = Theme.of(context).brightness == Brightness.dark;
  return BoxDecoration(
    color: color ?? p.surface,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: borderColor ?? p.line),
    boxShadow: shadow
        ? [
            BoxShadow(
              color: fade(Colors.black, dark ? .28 : .06),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ]
        : const [],
  );
}

ThemeData _buildFor(AppPalette p, Brightness brightness) {
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: c, width: w),
      );

  final baseText = brightness == Brightness.dark
      ? ThemeData.dark().textTheme
      : ThemeData.light().textTheme;

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    extensions: [p],
    colorScheme: ColorScheme.fromSeed(
      seedColor: p.primary,
      brightness: brightness,
      primary: p.primary,
      surface: p.surface,
    ),
    scaffoldBackgroundColor: p.bg,
    dividerColor: p.line,
    cardColor: p.surface,
    dialogTheme: DialogThemeData(backgroundColor: p.surface),
    popupMenuTheme: PopupMenuThemeData(color: p.surface),
    textTheme: baseText.apply(bodyColor: p.ink, displayColor: p.ink),
    appBarTheme: AppBarTheme(
      backgroundColor: p.surface,
      foregroundColor: p.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0.5,
      shadowColor: p.line,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.inputBg,
      hintStyle: TextStyle(color: p.muted),
      labelStyle: TextStyle(color: p.muted),
      prefixIconColor: p.muted,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: border(p.line),
      enabledBorder: border(p.line),
      disabledBorder: border(p.line),
      focusedBorder: border(p.primary, 1.6),
      errorBorder: border(p.danger),
      focusedErrorBorder: border(p.danger, 1.6),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.primary,
        minimumSize: const Size(0, 46),
        side: BorderSide(color: p.line, width: 1.2),
        backgroundColor: p.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    chipTheme: ChipThemeData(
      selectedColor: p.primarySoft,
      backgroundColor: p.inputBg,
      checkmarkColor: p.primary,
      side: BorderSide(color: p.line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      labelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.ink),
    ),
  );
}

ThemeData buildTheme() => _buildFor(AppPalette.light, Brightness.light);
ThemeData buildDarkTheme() => _buildFor(AppPalette.dark, Brightness.dark);
