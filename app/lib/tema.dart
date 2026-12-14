import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Paleta de colores. La oscura es la del prototipo web (variables de `:root` en
/// `css/styles.css`); la clara se elige en Ajustes.
class Paleta {
  final Brightness brillo;
  final Color pagina, fondo, lateral, superficie, superficie2, superficie3, linea, linea2;
  final Color texto, texto2, apagado;
  final Color acento, acento2, acentoTinta, acentoSuave, acentoLinea;
  final Color rojo, rojoSuave, verde, verdeSuave, ambar, ambarSuave;
  final Color navFondo, fantasma, fantasmaLinea;
  final List<BoxShadow> sombra;
  final LinearGradient heroe, heroeSuave;
  final Color heroeBrillo, heroeSuaveBrillo;
  final Color onda, seleccionTexto;
  const Paleta({
    required this.brillo,
    required this.pagina,
    required this.fondo,
    required this.lateral,
    required this.superficie,
    required this.superficie2,
    required this.superficie3,
    required this.linea,
    required this.linea2,
    required this.texto,
    required this.texto2,
    required this.apagado,
    required this.acento,
    required this.acento2,
    required this.acentoTinta,
    required this.acentoSuave,
    required this.acentoLinea,
    required this.rojo,
    required this.rojoSuave,
    required this.verde,
    required this.verdeSuave,
    required this.ambar,
    required this.ambarSuave,
    required this.navFondo,
    required this.fantasma,
    required this.fantasmaLinea,
    required this.sombra,
    required this.heroe,
    required this.heroeBrillo,
    required this.heroeSuave,
    required this.heroeSuaveBrillo,
    required this.onda,
    required this.seleccionTexto,
  });

  static const oscura = Paleta(
    brillo: Brightness.dark,
    pagina: Color(0xFF050507), // --page
    fondo: Color(0xFF0C0C11), // --bg
    lateral: Color(0xFF0A0A0E), // --side
    superficie: Color(0xFF13131A), // --surface (tarjetas)
    superficie2: Color(0xFF191921), // --surface-2 (controles, cabeceras)
    superficie3: Color(0xFF22222C), // --surface-3 (seleccionados neutros)
    linea: Color(0xFF24242E), // --line (bordes de tarjetas)
    linea2: Color(0xFF30303C), // --line-2 (bordes de controles)
    texto: Color(0xFFF4F4F6), // --text
    texto2: Color(0xFFA3A3B1), // --text-2
    apagado: Color(0xFF74747F), // --muted
    acento: Color(0xFFB6A8FF), // --accent (lavanda)
    acento2: Color(0xFFC9BFFF), // --accent-2
    acentoTinta: Color(0xFF15121F), // --accent-ink
    acentoSuave: Color(0x24B6A8FF), // --accent-soft (14 %)
    acentoLinea: Color(0x73B6A8FF), // --accent-line (45 %)
    rojo: Color(0xFFF0464D),
    rojoSuave: Color(0x24F0464D),
    verde: Color(0xFF3ECF6E),
    verdeSuave: Color(0x243ECF6E),
    ambar: Color(0xFFF2B84B),
    ambarSuave: Color(0x24F2B84B),
    navFondo: Color(0xEB13131A), // --nav-bg
    fantasma: Color(0x0AFFFFFF), // --ghost
    fantasmaLinea: Color(0x2EFFFFFF), // --ghost-line
    sombra: [BoxShadow(color: Color(0x8C000000), offset: Offset(0, 20), blurRadius: 44)],
    heroe: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF17151F), Color(0xFF251F45)]),
    heroeBrillo: Color(0xFF5A46C9),
    heroeSuave: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF16151C), Color(0xFF1B1929)]),
    heroeSuaveBrillo: Color(0x615A46C9),
    onda: Color(0x14FFFFFF),
    seleccionTexto: Color(0x66B6A8FF),
  );

  static const clara = Paleta(
    brillo: Brightness.light,
    pagina: Color(0xFFEDEDF2),
    fondo: Color(0xFFF4F4F8),
    lateral: Color(0xFFF0F0F5),
    superficie: Color(0xFFFFFFFF),
    superficie2: Color(0xFFF3F3F7),
    superficie3: Color(0xFFE8E8EF),
    linea: Color(0xFFE3E3EA),
    linea2: Color(0xFFD3D3DD),
    texto: Color(0xFF16161D),
    texto2: Color(0xFF4F4F5E),
    apagado: Color(0xFF7D7D8B),
    acento: Color(0xFF6B55E0),
    acento2: Color(0xFF5541C4),
    acentoTinta: Color(0xFFFFFFFF),
    acentoSuave: Color(0x1F6B55E0),
    acentoLinea: Color(0x806B55E0),
    rojo: Color(0xFFD7363E),
    rojoSuave: Color(0x1FD7363E),
    verde: Color(0xFF1E9E4F),
    verdeSuave: Color(0x1F1E9E4F),
    ambar: Color(0xFFB7781A),
    ambarSuave: Color(0x24B7781A),
    navFondo: Color(0xEBFFFFFF),
    fantasma: Color(0x0A000000),
    fantasmaLinea: Color(0x24000000),
    sombra: [BoxShadow(color: Color(0x1F1E1A3C), offset: Offset(0, 14), blurRadius: 34)],
    heroe: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFF6F4FF), Color(0xFFE3DCFF)]),
    heroeBrillo: Color(0xFFB6A8FF),
    heroeSuave: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFCFBFF), Color(0xFFF0ECFF)]),
    heroeSuaveBrillo: Color(0x40B6A8FF),
    onda: Color(0x14000000),
    seleccionTexto: Color(0x446B55E0),
  );
}

/// Colores de la app según la paleta activa ([aplicarModo] la cambia).
abstract final class Colores {
  static Paleta _p = Paleta.oscura;
  static Paleta get paleta => _p;
  static bool get claro => _p.brillo == Brightness.light;
  static void usar({required bool claro}) => _p = claro ? Paleta.clara : Paleta.oscura;

  // Superficies
  static Color get pagina => _p.pagina;
  static Color get fondo => _p.fondo;
  static Color get lateral => _p.lateral;
  static Color get superficie => _p.superficie;
  static Color get superficie2 => _p.superficie2;
  static Color get superficie3 => _p.superficie3;
  static Color get linea => _p.linea;
  static Color get linea2 => _p.linea2;

  // Texto
  static Color get texto => _p.texto;
  static Color get texto2 => _p.texto2;
  static Color get apagado => _p.apagado;

  // Acentos
  static Color get acento => _p.acento;
  static Color get acento2 => _p.acento2;
  static Color get acentoTinta => _p.acentoTinta;
  static Color get acentoSuave => _p.acentoSuave;
  static Color get acentoLinea => _p.acentoLinea;

  /// Rojo (--up): pagos, sin deuda y errores.
  static Color get rojo => _p.rojo;
  static Color get rojoSuave => _p.rojoSuave;

  /// Verde (--down): deuda.
  static Color get verde => _p.verde;
  static Color get verdeSuave => _p.verdeSuave;

  /// Solo en la app: operaciones sin enviar y avisos de conexión.
  static Color get ambar => _p.ambar;
  static Color get ambarSuave => _p.ambarSuave;

  static Color get navFondo => _p.navFondo;
  static Color get fantasma => _p.fantasma;
  static Color get fantasmaLinea => _p.fantasmaLinea;

  /// --shadow
  static List<BoxShadow> get sombra => _p.sombra;

  /// --hero: degradado violeta de la tarjeta destacada.
  static LinearGradient get heroe => _p.heroe;
  static Color get heroeBrillo => _p.heroeBrillo;

  /// --hero-soft: versión atenuada para los saldos de dinero.
  static LinearGradient get heroeSuave => _p.heroeSuave;
  static Color get heroeSuaveBrillo => _p.heroeSuaveBrillo;

  /// Degradado de tarjetas de cliente y gráfico: surface-2 → surface.
  static LinearGradient get tarjeta =>
      LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_p.superficie2, _p.superficie]);
}

/// Barras del sistema acordes con la paleta. La app se dibuja de borde a borde y la barra de
/// navegación de Android queda transparente, sin el velo claro que el sistema pone para dar
/// contraste (era la franja blanca al pie de la pantalla).
void ajustarBarrasDelSistema() {
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Colores.claro ? Brightness.dark : Brightness.light,
    statusBarBrightness: Colores.claro ? Brightness.light : Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarContrastEnforced: false,
    systemStatusBarContrastEnforced: false,
    systemNavigationBarIconBrightness: Colores.claro ? Brightness.dark : Brightness.light,
  ));
}

/// Cambia la paleta y redibuja toda la app (los colores se leen al construir cada widget).
void aplicarModo({required bool claro}) {
  if (Colores.claro == claro) return;
  Colores.usar(claro: claro);
  ajustarBarrasDelSistema();
  void marcar(Element e) {
    e.markNeedsBuild();
    // Los CustomPainter leen la paleta al pintar y solo se repintan si cambian sus datos.
    if (e is RenderObjectElement) e.renderObject.markNeedsPaint();
    e.visitChildren(marcar);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(marcar);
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
  final esquema = (Colores.claro ? ColorScheme.light : ColorScheme.dark)(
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
  final borde = OutlineInputBorder(borderRadius: BorderRadius.circular(Radios.sm), borderSide: BorderSide(color: Colores.linea2));
  final base = ThemeData(brightness: Colores.paleta.brillo, useMaterial3: true, fontFamily: fuente);
  return base.copyWith(
    colorScheme: esquema,
    scaffoldBackgroundColor: Colores.fondo,
    canvasColor: Colores.fondo,
    dividerColor: Colores.linea,
    splashFactory: InkRipple.splashFactory,
    highlightColor: Colors.transparent,
    splashColor: Colores.paleta.onda,
    hoverColor: Colores.superficie2,
    textTheme: base.textTheme
        .apply(fontFamily: fuente, bodyColor: Colores.texto, displayColor: Colores.texto)
        .copyWith(bodyMedium: TextStyle(fontFamily: fuente, fontSize: 14.5, height: 1.45, color: Colores.texto, fontWeight: FontWeight.w400)),
    iconTheme: IconThemeData(color: Colores.texto, size: 20),
    textSelectionTheme: TextSelectionThemeData(cursorColor: Colores.acento, selectionColor: Colores.paleta.seleccionTexto, selectionHandleColor: Colores.acento),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colores.superficie2,
      isDense: true,
      border: borde,
      enabledBorder: borde,
      disabledBorder: borde.copyWith(borderSide: BorderSide(color: Colores.linea)),
      focusedBorder: borde.copyWith(borderSide: BorderSide(color: Colores.acentoLinea)),
      errorBorder: borde.copyWith(borderSide: BorderSide(color: Colores.rojo)),
      focusedErrorBorder: borde.copyWith(borderSide: BorderSide(color: Colores.rojo)),
      hintStyle: TextStyle(color: Colores.apagado, fontSize: 15),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: Colores.acento),
    dialogTheme: DialogThemeData(
      backgroundColor: Colores.superficie,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radios.xl), side: BorderSide(color: Colores.linea2)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: Colores.superficie,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: Colores.linea2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radios.xl)), side: BorderSide(color: Colores.linea2)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Colores.superficie,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: Colores.claro ? const Color(0x401E1A3C) : Colors.black,
      menuPadding: const EdgeInsets.all(6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radios.lg), side: BorderSide(color: Colores.linea2)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colores.acentoTinta : Colores.texto2),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colores.acento : Colores.superficie3),
      trackOutlineColor: WidgetStatePropertyAll(Colores.linea2),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: Colors.transparent, elevation: 0),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: Colores.superficie3, borderRadius: BorderRadius.circular(8)),
      textStyle: TextStyle(fontFamily: fuente, color: Colores.texto, fontSize: 12),
    ),
  );
}
