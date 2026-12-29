import 'package:flutter/material.dart';

/// Paleta «Noche» de DRESSIA: fondo ciruela muy oscuro, acento durazno (complementario cálido)
/// y lila como secundario (análogo al ciruela). Todos los pares texto/fondo cumplen WCAG AA.
abstract final class Paleta {
  static const fondo = Color(0xFF150D1C);
  static const superficie = Color(0xFF1C1226); // hojas, diálogos
  static const tarjeta = Color(0xFF221630); // tarjetas y campos
  static const realce = Color(0xFF2A1640); // tarjetas destacadas, barra de navegación
  static const realceAlto = Color(0xFF3B2557); // mosaicos dentro de una tarjeta destacada
  static const durazno = Color(0xFFFFB68F);
  static const lila = Color(0xFFC8A8FF);
  static const mantequilla = Color(0xFFFFD58A);
  static const texto = Color(0xFFF3ECF8);
  static const suave = Color(0xFFB9A9C9);
  static const borde = Color(0xFF3B2C4A);
  static const control = Color(0xFF33224A); // campos, chips y selectores: se distinguen sobre el fondo y sobre las tarjetas
}

const _titulos = 'Bricolage';
const _cuerpo = 'Inter';

ThemeData temaArmario() {
  const esquema = ColorScheme(
    brightness: Brightness.dark,
    primary: Paleta.durazno,
    onPrimary: Paleta.realce,
    primaryContainer: Color(0xFF5A3322),
    onPrimaryContainer: Color(0xFFFFDBC9),
    secondary: Paleta.lila,
    onSecondary: Paleta.fondo,
    secondaryContainer: Paleta.realceAlto,
    onSecondaryContainer: Color(0xFFEBDDFF),
    tertiary: Paleta.mantequilla,
    onTertiary: Color(0xFF3D2E00),
    tertiaryContainer: Color(0xFF4A3A12),
    onTertiaryContainer: Color(0xFFFFE7A3),
    error: Color(0xFFFFB4AB),
    onError: Color(0xFF690005),
    errorContainer: Color(0xFF93000A),
    onErrorContainer: Color(0xFFFFDAD6),
    surface: Paleta.fondo,
    onSurface: Paleta.texto,
    onSurfaceVariant: Paleta.suave,
    surfaceContainerLowest: Color(0xFF110A17),
    surfaceContainerLow: Paleta.superficie,
    surfaceContainer: Paleta.tarjeta,
    surfaceContainerHigh: Paleta.realce,
    surfaceContainerHighest: Paleta.realceAlto,
    outline: Color(0xFF8C7A9C),
    outlineVariant: Paleta.borde,
    inverseSurface: Paleta.texto,
    onInverseSurface: Paleta.fondo,
    inversePrimary: Color(0xFF8A4A2A),
    shadow: Colors.black,
    scrim: Colors.black,
  );

  final base = ThemeData(colorScheme: esquema, useMaterial3: true, fontFamily: _cuerpo);
  final tx = base.textTheme;
  TextStyle? titulo(TextStyle? s, FontWeight w) => s?.copyWith(fontFamily: _titulos, fontWeight: w, letterSpacing: -.2);
  final texto = tx.copyWith(
    displayLarge: titulo(tx.displayLarge, FontWeight.w800),
    displayMedium: titulo(tx.displayMedium, FontWeight.w800),
    displaySmall: titulo(tx.displaySmall, FontWeight.w700),
    headlineLarge: titulo(tx.headlineLarge, FontWeight.w700),
    headlineMedium: titulo(tx.headlineMedium, FontWeight.w700),
    headlineSmall: titulo(tx.headlineSmall, FontWeight.w700),
    titleLarge: titulo(tx.titleLarge, FontWeight.w700),
    titleMedium: tx.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    titleSmall: tx.titleSmall?.copyWith(fontWeight: FontWeight.w600),
    labelLarge: tx.labelLarge?.copyWith(fontWeight: FontWeight.w600),
  );

  const pildora = StadiumBorder();
  return base.copyWith(
    textTheme: texto,
    scaffoldBackgroundColor: Paleta.fondo,
    canvasColor: Paleta.fondo,
    dividerTheme: const DividerThemeData(color: Paleta.borde, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: Paleta.fondo,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: texto.titleLarge?.copyWith(color: Paleta.texto, fontSize: 24),
    ),
    cardTheme: const CardThemeData(
      elevation: 0,
      color: Paleta.tarjeta,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(24))),
      clipBehavior: Clip.antiAlias,
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: pildora,
      side: BorderSide.none,
      backgroundColor: Paleta.control,
      selectedColor: Paleta.texto,
      checkmarkColor: Paleta.fondo,
      // Seleccionado: píldora clara con texto oscuro (como los filtros del armario).
      labelStyle: TextStyle(
        fontFamily: _cuerpo,
        fontWeight: FontWeight.w500,
        color: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.selected) ? Paleta.fondo : Paleta.texto),
      ),
      iconTheme: const IconThemeData(color: Color(0xFF8C7A9C), size: 18),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    ),
    // Borde de los campos #766388: contraste ≥ 3:1 con el fondo y las tarjetas (WCAG 1.4.11), para que se vea dónde escribir.
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Paleta.control,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: Color(0xFF766388))),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: Color(0xFF766388))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: Paleta.lila, width: 2)),
      errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: Color(0xFFFFB4AB))),
      labelStyle: const TextStyle(color: Paleta.suave),
      hintStyle: const TextStyle(color: Paleta.suave),
      prefixIconColor: Paleta.suave,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 52),
        shape: pildora,
        textStyle: const TextStyle(fontFamily: _cuerpo, fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: pildora,
        foregroundColor: Paleta.texto,
        side: const BorderSide(color: Paleta.borde, width: 1.5),
        textStyle: const TextStyle(fontFamily: _cuerpo, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 44),
        shape: pildora,
        textStyle: const TextStyle(fontFamily: _cuerpo, fontWeight: FontWeight.w600),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(minimumSize: const Size(44, 44))),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: Paleta.control,
        selectedBackgroundColor: Paleta.texto,
        selectedForegroundColor: Paleta.fondo,
        foregroundColor: Paleta.texto,
        side: BorderSide.none,
        shape: pildora,
        minimumSize: const Size(48, 46),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: Paleta.durazno,
      foregroundColor: Paleta.realce,
      shape: StadiumBorder(),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Paleta.superficie,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      dragHandleColor: Paleta.borde,
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: Paleta.superficie,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(28))),
    ),
    popupMenuTheme: const PopupMenuThemeData(
      color: Paleta.realce,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(18))),
    ),
    listTileTheme: const ListTileThemeData(iconColor: Paleta.suave),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Paleta.durazno, linearTrackColor: Paleta.realceAlto),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Paleta.texto,
      contentTextStyle: TextStyle(fontFamily: _cuerpo, color: Paleta.fondo, fontWeight: FontWeight.w500),
      actionTextColor: Color(0xFF8A4A2A),
      shape: StadiumBorder(),
    ),
    tooltipTheme: const TooltipThemeData(
      decoration: BoxDecoration(color: Paleta.texto, borderRadius: BorderRadius.all(Radius.circular(10))),
      textStyle: TextStyle(fontFamily: _cuerpo, color: Paleta.fondo, fontSize: 12),
    ),
    datePickerTheme: const DatePickerThemeData(backgroundColor: Paleta.superficie, surfaceTintColor: Colors.transparent),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
    }),
  );
}
