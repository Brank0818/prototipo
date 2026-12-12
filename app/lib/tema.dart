import 'package:material_ui/material_ui.dart';

/// Colores del prototipo (panel financiero oscuro con acento lavanda).
abstract final class Colores {
  static const fondo = Color(0xFF0C0C11);
  static const superficie = Color(0xFF13131A);
  static const superficie2 = Color(0xFF191921);
  static const superficie3 = Color(0xFF22222C);
  static const linea = Color(0xFF24242E);
  static const linea2 = Color(0xFF30303C);
  static const texto = Color(0xFFF4F4F6);
  static const texto2 = Color(0xFFA3A3B1);
  static const apagado = Color(0xFF74747F);
  static const acento = Color(0xFFB6A8FF);
  static const acentoTinta = Color(0xFF15121F);
  static const acentoSuave = Color(0x24B6A8FF);

  /// Rojo: pagos, sin deuda y errores.
  static const rojo = Color(0xFFF0464D);
  static const rojoSuave = Color(0x24F0464D);

  /// Verde: deuda.
  static const verde = Color(0xFF3ECF6E);
  static const verdeSuave = Color(0x243ECF6E);
  static const ambar = Color(0xFFF2B84B);

  static const heroe = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF17151F), Color(0xFF251F45)]);
  static const heroeSuave = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF16151C), Color(0xFF1B1929)]);
}

ThemeData temaGlp() {
  const esquema = ColorScheme.dark(
    primary: Colores.acento,
    onPrimary: Colores.acentoTinta,
    secondary: Colores.acento,
    onSecondary: Colores.acentoTinta,
    surface: Colores.superficie,
    onSurface: Colores.texto,
    error: Colores.rojo,
    outline: Colores.linea2,
    outlineVariant: Colores.linea,
    surfaceContainerHighest: Colores.superficie3,
  );
  final borde = OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Colores.linea2));
  return ThemeData(
    useMaterial3: true,
    colorScheme: esquema,
    scaffoldBackgroundColor: Colores.fondo,
    canvasColor: Colores.fondo,
    dividerColor: Colores.linea,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colores.fondo,
      surfaceTintColor: Colors.transparent,
      foregroundColor: Colores.texto,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colores.texto),
    ),
    cardTheme: CardThemeData(
      color: Colores.superficie,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Colores.linea)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colores.superficie2,
      border: borde,
      enabledBorder: borde,
      focusedBorder: borde.copyWith(borderSide: const BorderSide(color: Colores.acento, width: 1.4)),
      errorBorder: borde.copyWith(borderSide: const BorderSide(color: Colores.rojo)),
      focusedErrorBorder: borde.copyWith(borderSide: const BorderSide(color: Colores.rojo, width: 1.4)),
      labelStyle: const TextStyle(color: Colores.texto2),
      hintStyle: const TextStyle(color: Colores.apagado),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Colores.acento,
        foregroundColor: Colores.acentoTinta,
        minimumSize: const Size(48, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Colores.texto,
        minimumSize: const Size(48, 50),
        side: const BorderSide(color: Colores.linea2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: Colores.acento)),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(backgroundColor: Colores.acento, foregroundColor: Colores.acentoTinta),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colores.superficie,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Colores.acentoSuave,
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? Colores.acento : Colores.texto2)),
      labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => TextStyle(fontSize: 12, color: s.contains(WidgetState.selected) ? Colores.acento : Colores.texto2, fontWeight: FontWeight.w500)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colores.superficie,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Colores.superficie, surfaceTintColor: Colors.transparent),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colores.superficie3,
      contentTextStyle: const TextStyle(color: Colores.texto),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
    ),
    chipTheme: const ChipThemeData(backgroundColor: Colores.superficie2, side: BorderSide(color: Colores.linea2)),
    popupMenuTheme: const PopupMenuThemeData(color: Colores.superficie2, surfaceTintColor: Colors.transparent),
    listTileTheme: const ListTileThemeData(iconColor: Colores.texto2),
  );
}
