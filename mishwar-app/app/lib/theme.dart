import 'package:material_ui/material_ui.dart';

/// Colours and type of the approved prototype (docs/report/prototype).
abstract final class C {
  static const olive = Color(0xFF1E4D3A);
  static const olive2 = Color(0xFF2C6650);
  static const taxi = Color(0xFFF5C518);
  static const stone = Color(0xFFEDEFE9);
  static const ink = Color(0xFF15241C);
  static const muted = Color(0xFF5C6961);
  static const line = Color(0xFFDADFD6);
  static const danger = Color(0xFFB4412F);
}

const _fallback = ['PlexLatin', 'sans-serif'];

ThemeData mishwarTheme() {
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'PlexArabic',
    fontFamilyFallback: _fallback,
    colorScheme: ColorScheme.fromSeed(
      seedColor: C.olive,
      primary: C.olive,
      secondary: C.taxi,
      onSecondary: C.ink,
      surface: Colors.white,
      onSurface: C.ink,
      error: C.danger,
    ),
    scaffoldBackgroundColor: Colors.white,
  );
  OutlineInputBorder border(Color c, [double w = 1.5]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide(color: c, width: w),
  );
  const label = TextStyle(
    fontFamily: 'PlexArabic',
    fontFamilyFallback: _fallback,
    fontWeight: FontWeight.w700,
    fontSize: 17,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  return base.copyWith(
    appBarTheme: const AppBarTheme(backgroundColor: Colors.white, foregroundColor: C.ink, elevation: 0),
    dividerTheme: const DividerThemeData(color: C.line, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
      enabledBorder: border(C.line),
      focusedBorder: border(C.olive, 2),
      errorBorder: border(C.danger),
      focusedErrorBorder: border(C.danger, 2),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56), shape: shape, textStyle: label),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: shape,
        side: const BorderSide(color: C.line, width: 1.5),
        textStyle: label.copyWith(fontSize: 16),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: C.ink),
  );
}
