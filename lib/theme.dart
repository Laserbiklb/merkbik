import 'package:material_ui/material_ui.dart';

/// Цвета Merkbik: тёмная неоновая и светлая тема.
class Palette {
  const Palette({
    required this.dark,
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.border,
    required this.text,
    required this.muted,
    required this.accent,
    required this.accent2,
    required this.onAccent,
    required this.track,
    required this.danger,
    required this.warn,
  });

  final bool dark;
  final Color bg, surface, surface2, border, text, muted, accent, accent2, onAccent, track, danger, warn;

  static const night = Palette(
    dark: true,
    bg: Color(0xFF0A0A12),
    surface: Color(0xFF14141F),
    surface2: Color(0xFF1D1D2C),
    border: Color(0xFF272739),
    text: Color(0xFFF2F2FA),
    muted: Color(0xFFA3A3BD),
    accent: Color(0xFF2EE6D6),
    accent2: Color(0xFFFF4FD8),
    onAccent: Color(0xFF0A0A12),
    track: Color(0xFF2A2A3E),
    danger: Color(0xFFFF5C7A),
    warn: Color(0xFFFFB347),
  );

  static const day = Palette(
    dark: false,
    bg: Color(0xFFF3F4F9),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFFFFFFF),
    border: Color(0xFFE1E3EE),
    text: Color(0xFF15151F),
    muted: Color(0xFF5D6075),
    accent: Color(0xFF0B7F77),
    accent2: Color(0xFFB4218F),
    onAccent: Color(0xFFFFFFFF),
    track: Color(0xFFDADCE8),
    danger: Color(0xFFC8324F),
    warn: Color(0xFFB05A00),
  );

  static Palette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? night : day;

  /// Стиль «Флэт»: без свечения и теней. Выставляется из настроек.
  static bool flat = true;

  /// Неоновое свечение (в светлой теме — мягкая тень). В стиле «Флэт» его нет.
  List<BoxShadow>? glow(Color c, {double strength = 1}) => flat
      ? null
      : dark
      ? [BoxShadow(color: c.withValues(alpha: 0.5 * strength), blurRadius: 18)]
      : [BoxShadow(color: c.withValues(alpha: 0.22 * strength), blurRadius: 14, offset: const Offset(0, 4))];

  List<Shadow> textGlow(Color c) => dark && !flat ? [Shadow(color: c.withValues(alpha: 0.6), blurRadius: 14)] : const [];

  ThemeData theme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: dark ? Brightness.dark : Brightness.light,
    ).copyWith(
      primary: accent,
      onPrimary: onAccent,
      secondary: accent2,
      surface: surface,
      onSurface: text,
      error: danger,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      fontFamily: 'Inter',
      textTheme: ThemeData(brightness: scheme.brightness, fontFamily: 'Inter')
          .textTheme
          .apply(bodyColor: text, displayColor: text),
      dividerColor: border,
      splashFactory: InkSparkle.splashFactory,
      dialogTheme: DialogThemeData(
        backgroundColor: surface2,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: border)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface2,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surface2,
        contentTextStyle: TextStyle(color: text, fontFamily: 'Inter'),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: border)),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: accent,
        selectionColor: accent.withValues(alpha: 0.3),
        selectionHandleColor: accent,
      ),
      timePickerTheme: TimePickerThemeData(backgroundColor: surface2),
    );
  }
}

const display = 'Unbounded';
