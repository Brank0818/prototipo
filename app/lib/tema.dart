import 'package:material_ui/material_ui.dart';

/// Colores del prototipo web (variables de `:root` en `css/styles.css`, tema oscuro).
abstract final class Colores {
  // Superficies
  static const pagina = Color(0xFF050507); // --page
  static const fondo = Color(0xFF0C0C11); // --bg
  static const lateral = Color(0xFF0A0A0E); // --side
  static const superficie = Color(0xFF13131A); // --surface (tarjetas)
  static const superficie2 = Color(0xFF191921); // --surface-2 (controles, cabeceras)
  static const superficie3 = Color(0xFF22222C); // --surface-3 (seleccionados neutros)
  static const linea = Color(0xFF24242E); // --line (bordes de tarjetas)
  static const linea2 = Color(0xFF30303C); // --line-2 (bordes de controles)

  // Texto
  static const texto = Color(0xFFF4F4F6); // --text
  static const texto2 = Color(0xFFA3A3B1); // --text-2
  static const apagado = Color(0xFF74747F); // --muted

  // Acentos
  static const acento = Color(0xFFB6A8FF); // --accent (lavanda)
  static const acento2 = Color(0xFFC9BFFF); // --accent-2
  static const acentoTinta = Color(0xFF15121F); // --accent-ink
  static const acentoSuave = Color(0x24B6A8FF); // --accent-soft (14 %)
  static const acentoLinea = Color(0x73B6A8FF); // --accent-line (45 %)

  /// Rojo (--up): pagos, sin deuda y errores.
  static const rojo = Color(0xFFF0464D);
  static const rojoSuave = Color(0x24F0464D);

  /// Verde (--down): deuda.
  static const verde = Color(0xFF3ECF6E);
  static const verdeSuave = Color(0x243ECF6E);

  /// Solo en la app: operaciones sin enviar y avisos de conexión.
  static const ambar = Color(0xFFF2B84B);
  static const ambarSuave = Color(0x24F2B84B);

  static const navFondo = Color(0xEB13131A); // --nav-bg
  static const fantasma = Color(0x0AFFFFFF); // --ghost
  static const fantasmaLinea = Color(0x2EFFFFFF); // --ghost-line

  /// --shadow: 0 20px 44px rgba(0, 0, 0, .55)
  static const sombra = [BoxShadow(color: Color(0x8C000000), offset: Offset(0, 20), blurRadius: 44)];

  /// --hero: degradado violeta de la tarjeta destacada.
  static const heroe = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF17151F), Color(0xFF251F45)]);
  static const heroeBrillo = Color(0xFF5A46C9);

  /// --hero-soft: versión atenuada para los saldos de dinero.
  static const heroeSuave = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF16151C), Color(0xFF1B1929)]);
  static const heroeSuaveBrillo = Color(0x615A46C9);

  /// Degradado de tarjetas de cliente y gráfico: surface-2 → surface.
  static const tarjeta = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [superficie2, superficie]);
}

/// Radios de `:root` (--r-xl … --r-sm).
abstract final class Radios {
  static const xl = 22.0;
  static const lg = 18.0;
  static const md = 13.0;
  static const sm = 10.0;
}

const fuente = 'Outfit';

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
  final borde = OutlineInputBorder(borderRadius: BorderRadius.circular(Radios.sm), borderSide: const BorderSide(color: Colores.linea2));
  final base = ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: fuente);
  return base.copyWith(
    colorScheme: esquema,
    scaffoldBackgroundColor: Colores.fondo,
    canvasColor: Colores.fondo,
    dividerColor: Colores.linea,
    splashFactory: InkRipple.splashFactory,
    highlightColor: Colors.transparent,
    splashColor: const Color(0x14FFFFFF),
    hoverColor: Colores.superficie2,
    textTheme: base.textTheme
        .apply(fontFamily: fuente, bodyColor: Colores.texto, displayColor: Colores.texto)
        .copyWith(bodyMedium: const TextStyle(fontFamily: fuente, fontSize: 14.5, height: 1.45, color: Colores.texto, fontWeight: FontWeight.w400)),
    iconTheme: const IconThemeData(color: Colores.texto, size: 20),
    textSelectionTheme: const TextSelectionThemeData(cursorColor: Colores.acento, selectionColor: Color(0x66B6A8FF), selectionHandleColor: Colores.acento),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colores.superficie2,
      isDense: true,
      border: borde,
      enabledBorder: borde,
      disabledBorder: borde.copyWith(borderSide: const BorderSide(color: Colores.linea)),
      focusedBorder: borde.copyWith(borderSide: const BorderSide(color: Colores.acentoLinea)),
      errorBorder: borde.copyWith(borderSide: const BorderSide(color: Colores.rojo)),
      focusedErrorBorder: borde.copyWith(borderSide: const BorderSide(color: Colores.rojo)),
      hintStyle: const TextStyle(color: Colores.apagado, fontSize: 15),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Colores.acento),
    dialogTheme: DialogThemeData(
      backgroundColor: Colores.superficie,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radios.xl), side: const BorderSide(color: Colores.linea2)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colores.superficie,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: Colores.linea2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radios.xl)), side: BorderSide(color: Colores.linea2)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Colores.superficie,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: Colors.black,
      menuPadding: const EdgeInsets.all(6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radios.lg), side: const BorderSide(color: Colores.linea2)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colores.acentoTinta : Colores.texto2),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colores.acento : Colores.superficie3),
      trackOutlineColor: const WidgetStatePropertyAll(Colores.linea2),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: Colors.transparent, elevation: 0),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: Colores.superficie3, borderRadius: BorderRadius.circular(8)),
      textStyle: const TextStyle(fontFamily: fuente, color: Colores.texto, fontSize: 12),
    ),
  );
}
