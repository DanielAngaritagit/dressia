import 'package:flutter/material.dart';

/// Paleta análoga y elegante: ciruela (primario) con acento durazno (complementario cálido).
/// Material 3 genera tonos accesibles (contraste AA) para claro y oscuro a partir de la semilla.
const _semilla = Color(0xFF6B3FA0);

ThemeData temaArmario(Brightness brillo) {
  final esquema = ColorScheme.fromSeed(
    seedColor: _semilla,
    brightness: brillo,
    tertiary: brillo == Brightness.light ? const Color(0xFF9C4A1F) : const Color(0xFFFFB68F),
  );
  final base = ThemeData(colorScheme: esquema, useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: esquema.surface,
    appBarTheme: AppBarTheme(backgroundColor: esquema.surface, centerTitle: false, scrolledUnderElevation: 1),
    cardTheme: CardThemeData(
      elevation: 0,
      color: esquema.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: esquema.outlineVariant)),
      clipBehavior: Clip.antiAlias,
    ),
    chipTheme: base.chipTheme.copyWith(shape: const StadiumBorder()),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      filled: true,
      fillColor: esquema.surfaceContainerHighest.withValues(alpha: .35),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(48, 52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
