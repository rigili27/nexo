import 'package:flutter/material.dart';

class NexoColors {
  static const bg = Color(0xFF0E0F1A);
  static const surface = Color(0xFF181A2B);
  static const surfaceHigh = Color(0xFF22253A);
  static const primary = Color(0xFF7C5CFF);
  static const accent = Color(0xFF00D1B2);
  static const danger = Color(0xFFFF5370);
  static const warning = Color(0xFFFFB547);
  static const textDim = Color(0xFF9AA0BC);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: NexoColors.primary,
    brightness: Brightness.dark,
  ).copyWith(
    primary: NexoColors.primary,
    secondary: NexoColors.accent,
    surface: NexoColors.surface,
    error: NexoColors.danger,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: NexoColors.bg,
    appBarTheme: const AppBarTheme(
      backgroundColor: NexoColors.bg,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white),
    ),
    cardTheme: CardThemeData(
      color: NexoColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: NexoColors.surface,
      indicatorColor: NexoColors.primary.withValues(alpha: 0.25),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
    ),
    sliderTheme: const SliderThemeData(trackHeight: 10),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: NexoColors.surfaceHigh,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    ),
  );
}

IconData osIcon(String os) => os == 'windows' ? Icons.window : Icons.terminal;

void showMessage(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? NexoColors.danger : NexoColors.surfaceHigh,
      duration: const Duration(seconds: 2),
    ));
}
