import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';

/// The app's seed colour — a vivid electric indigo that reads as "fast".
const kSeedColor = Color(0xFF5B5BFF);

/// Builds the app theme. When [dynamicScheme] is supplied (Material You /
/// device wallpaper colours), it is used; otherwise we fall back to the brand
/// seed so the app keeps its identity.
ThemeData buildTheme(Brightness brightness, [ColorScheme? dynamicScheme]) {
  final scheme = dynamicScheme?.harmonized() ??
      ColorScheme.fromSeed(seedColor: kSeedColor, brightness: brightness);

  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    scaffoldBackgroundColor: scheme.surface,
    fontFamilyFallback: const ['Roboto'],
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: const StadiumBorder(),
        textStyle: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
        ),
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}


/// Monospaced tabular numbers keep the timer and score from jittering as digits
/// change width.
const TextStyle kTabularFigures = TextStyle(
  fontFeatures: [FontFeature.tabularFigures()],
);
