import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import 'iconos.dart';

export 'iconos.dart';

/// Componentes con el mismo aspecto que el prototipo web (`css/styles.css`, `js/ui.js`).

// ---------------------------------------------------------------------------
// Navegación principal (barra inferior flotante)
// ---------------------------------------------------------------------------

/// Pestañas de la barra inferior.
List<(String, String, List<Forma>)> pestanasDe({required bool admin}) => [
      ('clientes', 'Clientes', Ic.users),
      ('resumen', 'Resumen', Ic.chart),
      // Los trabajadores ven la auditoría de movimientos y deudas (lo limita el servidor).
      ('auditoria', 'Auditoría', Ic.audit),
      ('ajustes', 'Ajustes', Ic.sliders),
    ];

/// Cambia de pestaña desde cualquier pantalla (vuelve primero a la raíz).
abstract final class Navegacion {
  static ValueNotifier<String>? _pestana;

  static void registrar(ValueNotifier<String> n) => _pestana = n;
  static void olvidar(ValueNotifier<String> n) {
    if (identical(_pestana, n)) _pestana = null;
  }

  static void ir(BuildContext context, String id) {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).popUntil((r) => r.isFirst);
    _pestana?.value = id;
  }
}

/// `.bottom-nav`: barra flotante con desenfoque, pegada abajo.
class NavegacionInferior extends StatelessWidget {
  final String activa;
  final ValueChanged<String> alElegir;
  const NavegacionInferior({super.key, required this.activa, required this.alElegir});

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final abajo = MediaQuery.paddingOf(context).bottom;
    return Positioned(
      left: 16,
      right: 16,
      bottom: 4 + abajo,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: DecoratedBox(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(Radios.lg), boxShadow: Colores.sombra),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(Radios.lg),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                child: Container(
                  height: 66,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colores.navFondo,
                    borderRadius: BorderRadius.circular(Radios.lg),
                    border: Border.all(color: Colores.linea2),
                  ),
                  child: Row(children: [
                    for (final (i, (id, etiqueta, icono)) in pestanasDe(admin: e.esAdmin).indexed) ...[
                      if (i > 0) const SizedBox(width: 4),
                      Expanded(
                        child: _ItemNav(
                          etiqueta: etiqueta,
                          icono: icono,
                          activo: id == activa,
                          // Registros de auditoría de otros usuarios desde la última vez que se abrió la pestaña.
                          contador: id == 'auditoria' && id != activa ? e.auditoriaNuevos : 0,
                          alPulsar: () => alElegir(id),
                        ),
                      ),
                    ],
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ItemNav extends StatelessWidget {
  final String etiqueta;
  final List<Forma> icono;
  final bool activo;
  final int contador;
  final VoidCallback alPulsar;
  const _ItemNav({required this.etiqueta, required this.icono, required this.activo, this.contador = 0, required this.alPulsar});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: activo,
        child: Material(
          color: activo ? Colores.superficie3 : Colors.transparent,
          borderRadius: BorderRadius.circular(Radios.md),
          child: InkWell(
            borderRadius: BorderRadius.circular(Radios.md),
            onTap: alPulsar,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Stack(clipBehavior: Clip.none, children: [
                Icono(icono, color: activo ? Colores.acento : Colores.apagado),
                if (contador > 0) Positioned(left: 12, top: -7, child: IgnorePointer(child: _Insignia(contador))),
              ]),
              const SizedBox(height: 4),
              Text(etiqueta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, height: 1.2, color: activo ? Colores.texto : Colores.apagado)),
            ]),
          ),
        ),
      );
}

// ---------------------------------------------------------------------------
// Estructura de pantalla
// ---------------------------------------------------------------------------

class OpcionMenu {
  final String etiqueta;
  final List<Forma> icono;
  final VoidCallback accion;
  const OpcionMenu(this.etiqueta, this.icono, this.accion);
}

/// `ui.layout`: barra superior + contenido desplazable (+ botón flotante y barra inferior).
class Pantalla extends StatelessWidget {
  final String titulo;
  final bool atras;
  final List<OpcionMenu> menu;
  final String? menuTitulo;

  /// Control a la derecha del título cuando la pantalla no tiene menú (interruptor del tema en Ajustes).
  final Widget? accion;

  /// Contenido bajo el título (búsqueda), como `.topbar-extra`.
  final Widget? extra;
  final List<Widget> hijos;

  /// `.content-inner.narrow` (máx. 700 px).
  final bool estrecho;

  /// Pestaña activa cuando la pantalla muestra su propia barra inferior (detalle del cliente).
  final String? navegacion;

  /// Pantalla de una pestaña: la barra inferior la dibuja [PantallaInicio], aquí solo se deja espacio.
  final bool espacioNav;
  final Widget? fab;
  final Future<void> Function()? alRefrescar;
  final bool sincronizacion;

  /// Barra fija al pie de la pantalla (botones de un formulario), fuera de la zona que se desplaza.
  final Widget? pie;

  const Pantalla({
    super.key,
    required this.titulo,
    required this.hijos,
    this.atras = false,
    this.menu = const [],
    this.menuTitulo,
    this.accion,
    this.extra,
    this.estrecho = false,
    this.navegacion,
    this.espacioNav = false,
    this.fab,
    this.alRefrescar,
    this.sincronizacion = true,
    this.pie,
  });

  @override
  Widget build(BuildContext context) {
    final abajo = MediaQuery.paddingOf(context).bottom;
    // Con el teclado abierto (al buscar) se ocultan la barra inferior y el botón flotante.
    final teclado = MediaQuery.viewInsetsOf(context).bottom > 0;
    final conNav = !teclado && (navegacion != null || espacioNav);
    final conFab = !teclado && fab != null;
    final relleno = pie != null ? 16.0 : (conFab ? 184.0 : (conNav ? 112.0 : 32.0)) + abajo;
    Widget lista = LayoutBuilder(builder: (context, k) {
      final lado = math.max(16.0, (k.maxWidth - (estrecho ? 700 : 1120)) / 2);
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(lado, 16, lado, relleno),
        children: hijos,
      );
    });
    if (alRefrescar != null) {
      lista = RefreshIndicator(color: Colores.acento, backgroundColor: Colores.superficie2, onRefresh: alRefrescar!, child: lista);
    }
    return Scaffold(
      backgroundColor: Colores.fondo,
      body: Stack(children: [
        Column(children: [
          BarraSuperior(titulo: titulo, atras: atras, menu: menu, menuTitulo: menuTitulo, accion: accion, extra: extra),
          if (sincronizacion) const BarraSincronizacion(),
          Expanded(child: lista),
          if (pie != null)
            Container(
              decoration: BoxDecoration(color: Colores.fondo, border: Border(top: BorderSide(color: Colores.linea))),
              padding: EdgeInsets.only(top: 12, bottom: 12 + (MediaQuery.viewInsetsOf(context).bottom > 0 ? 0 : abajo)),
              child: LayoutBuilder(builder: (context, k) {
                final lado = math.max(16.0, (k.maxWidth - (estrecho ? 700 : 1120)) / 2);
                return Padding(padding: EdgeInsets.symmetric(horizontal: lado), child: pie);
              }),
            ),
        ]),
        if (conFab) Positioned(right: 16, bottom: (conNav ? 84 : 16) + abajo, child: fab!),
        if (navegacion != null && !teclado) NavegacionInferior(activa: navegacion!, alElegir: (id) => Navegacion.ir(context, id)),
      ]),
    );
  }
}

/// `.topbar`: título grande y fino a la izquierda; a la derecha, el menú kebab (solo si la pantalla tiene opciones) o [accion].
class BarraSuperior extends StatelessWidget {
  final String titulo;
  final bool atras;
  final List<OpcionMenu> menu;
  final String? menuTitulo;
  final Widget? accion;
  final Widget? extra;
  const BarraSuperior({super.key, required this.titulo, this.atras = false, this.menu = const [], this.menuTitulo, this.accion, this.extra});

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.fromLTRB(16, 14 + MediaQuery.paddingOf(context).top, 16, 12),
        decoration: BoxDecoration(color: Colores.fondo, border: Border(bottom: BorderSide(color: Colores.linea))),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(children: [
              if (atras) ...[
                BotonIcono(Ic.back,
                    tooltip: MaterialLocalizations.of(context).backButtonTooltip, redondo: true, alPulsar: () => Navigator.maybePop(context)),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Text(titulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w400, height: 1.2, letterSpacing: -0.22)),
              ),
              if (menu.isNotEmpty) ...[const SizedBox(width: 12), MenuKebab(opciones: menu, titulo: menuTitulo)] else if (accion != null) ...[
                const SizedBox(width: 12),
                accion!,
              ],
            ]),
          ),
          if (extra != null) Padding(padding: const EdgeInsets.only(top: 12), child: extra),
        ]),
      );
}

/// `.icon-btn` (`.round`, `.small`).
class BotonIcono extends StatelessWidget {
  final List<Forma> icono;
  final String tooltip;
  final VoidCallback? alPulsar;
  final bool redondo;
  final bool pequeno;
  const BotonIcono(this.icono, {super.key, required this.tooltip, this.alPulsar, this.redondo = false, this.pequeno = false});

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Semantics(button: true, label: tooltip, excludeSemantics: true, child: _CajaIcono(icono, redondo: redondo, pequeno: pequeno, alPulsar: alPulsar)),
      );
}

class _CajaIcono extends StatelessWidget {
  final List<Forma> icono;
  final bool redondo;
  final bool pequeno;
  final VoidCallback? alPulsar;
  const _CajaIcono(this.icono, {this.redondo = false, this.pequeno = false, this.alPulsar});

  @override
  Widget build(BuildContext context) {
    final lado = pequeno ? 34.0 : 40.0;
    final forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(pequeno ? 9 : Radios.sm),
      side: redondo || pequeno ? BorderSide(color: Colores.linea2) : BorderSide.none,
    );
    final caja = SizedBox(width: lado, height: lado, child: Center(child: Icono(icono, tamano: pequeno ? 16 : 19)));
    return Material(
      color: redondo ? Colores.superficie : Colors.transparent,
      shape: forma,
      child: alPulsar == null ? caja : InkWell(customBorder: forma, onTap: alPulsar, child: caja),
    );
  }
}

/// `.kebab` + `.menu`: opciones de la pantalla (solo el detalle del cliente tiene menú).
class MenuKebab extends StatelessWidget {
  final List<OpcionMenu> opciones;
  final String? titulo;
  const MenuKebab({super.key, required this.opciones, this.titulo});

  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Menú',
        child: PopupMenuButton<VoidCallback>(
          tooltip: '',
          offset: const Offset(0, 48),
          constraints: const BoxConstraints.tightFor(width: 268),
          onSelected: (accion) => accion(),
          itemBuilder: (_) => [
            if (titulo != null)
              _FijoMenu(
                alto: 26,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                  child: Text(titulo!.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, letterSpacing: 0.66, color: Colores.apagado)),
                ),
              ),
            for (final o in opciones)
              PopupMenuItem<VoidCallback>(
                value: o.accion,
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  Icono(o.icono, tamano: 18, color: Colores.texto2),
                  const SizedBox(width: 12),
                  Flexible(child: Text(o.etiqueta, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: Colores.texto2))),
                ]),
              ),
          ],
          child: const _CajaIcono(Ic.kebab, redondo: true),
        ),
      );
}

/// Interruptor del tema con sol (claro) y luna (oscuro) en el botón deslizante.
class InterruptorTema extends StatelessWidget {
  final bool claro;
  final ValueChanged<bool> alCambiar;
  const InterruptorTema({super.key, required this.claro, required this.alCambiar});

  @override
  Widget build(BuildContext context) => Semantics(
        toggled: claro,
        label: claro ? 'Modo claro' : 'Modo oscuro',
        button: true,
        excludeSemantics: true,
        child: Tooltip(
          message: claro ? 'Cambiar a modo oscuro' : 'Cambiar a modo claro',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => alCambiar(!claro),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 64,
              height: 34,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: claro ? Colores.acentoSuave : Colores.superficie2,
                borderRadius: BorderRadius.circular(17),
                border: Border.all(color: Colores.linea2),
              ),
              child: Stack(children: [
                // Icono del modo contrario, apagado, en el lado libre.
                Align(
                  alignment: claro ? Alignment.centerLeft : Alignment.centerRight,
                  child: Padding(padding: const EdgeInsets.symmetric(horizontal: 5), child: Icono(claro ? Ic.moon : Ic.sun, tamano: 15, color: Colores.apagado)),
                ),
                AnimatedAlign(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  alignment: claro ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(color: Colores.acento, shape: BoxShape.circle),
                    child: Center(child: Icono(claro ? Ic.sun : Ic.moon, tamano: 15, color: Colores.acentoTinta)),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// Contador lavanda (registros de auditoría nuevos).
class _Insignia extends StatelessWidget {
  final int n;
  const _Insignia(this.n);
  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 18),
        height: 18,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: Colores.acento, borderRadius: BorderRadius.circular(9), border: Border.all(color: Colores.fondo, width: 1.5)),
        child: Text(n > 99 ? '99+' : '$n', style: TextStyle(fontSize: 10, height: 1, fontWeight: FontWeight.w600, color: Colores.acentoTinta)),
      );
}

class _FijoMenu extends PopupMenuEntry<VoidCallback> {
  final double alto;
  final Widget child;
  const _FijoMenu({required this.alto, required this.child});
  @override
  double get height => alto;
  @override
  bool represents(VoidCallback? value) => false;
  @override
  State<_FijoMenu> createState() => _FijoMenuState();
}

class _FijoMenuState extends State<_FijoMenu> {
  @override
  Widget build(BuildContext context) => widget.child;
}

/// Cierra la sesión tras confirmar (antes intenta enviar lo pendiente de este usuario).
Future<void> cerrarSesion(BuildContext context) async {
  final e = context.read<EstadoApp>();
  final mias = e.enCola.where((p) => p.usuarioId == e.usuario?.id).length;
  if (mias > 0) {
    await e.sincronizar();
    if (!context.mounted) return;
  }
  final quedan = e.enCola.where((p) => p.usuarioId == e.usuario?.id).length;
  final ok = await confirmar(context,
      titulo: '¿Cerrar sesión?',
      mensaje: quedan > 0
          ? 'Tienes ${plural(quedan, 'operación', 'operaciones')} sin enviar. No se borrarán: se enviarán cuando vuelvas a entrar con tu usuario y haya conexión.'
          : 'Tendrás que volver a ingresar tu usuario y contraseña (con conexión).',
      aceptar: 'Cerrar sesión',
      icono: Ic.logout);
  if (!ok || !context.mounted) return;
  Navigator.of(context).popUntil((r) => r.isFirst);
  await e.cerrarSesion();
}

/// `.fab`: cuadrado lavanda con (+).
class BotonFlotante extends StatelessWidget {
  final String tooltip;
  final VoidCallback alPulsar;
  final List<Forma> icono;
  const BotonFlotante({super.key, required this.tooltip, required this.alPulsar, this.icono = Ic.plus});

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [BoxShadow(color: Color(0x4DB6A8FF), offset: Offset(0, 12), blurRadius: 30)],
          ),
          child: Material(
            color: Colores.acento,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: alPulsar,
              child: SizedBox(width: 56, height: 56, child: Center(child: Icono(icono, tamano: 24, grosor: 2.1, color: Colores.acentoTinta))),
            ),
          ),
        ),
      );
}

// ---------------------------------------------------------------------------
// Piezas reutilizables
// ---------------------------------------------------------------------------

/// `.section-head`: título a la izquierda y extra (contador) a la derecha.
class Seccion extends StatelessWidget {
  final String titulo;
  final Widget? extra;
  final double arriba;
  const Seccion(this.titulo, {super.key, this.extra, this.arriba = 0});

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: arriba, bottom: 14),
        child: Row(children: [
          Expanded(child: Text(titulo, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w400))),
          if (extra != null) ...[const SizedBox(width: 10), extra!],
        ]),
      );
}

/// `.sub-head`
class SubTitulo extends StatelessWidget {
  final String texto;
  const SubTitulo(this.texto, {super.key});
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(top: 22, bottom: 12), child: Text(texto, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w400)));
}

/// `.count-pill`
class Contador extends StatelessWidget {
  final int n;
  const Contador(this.n, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 26),
        height: 22,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        alignment: Alignment.center,
        child: Text('$n', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, height: 1)),
      );
}

/// `.tag`: etiqueta de estado con punto (verde por defecto).
/// Los colores se toman de la paleta al construir (cambian con el modo claro).
class Etiqueta extends StatelessWidget {
  final String texto;
  final Color? _color;
  final Color? _fondo;
  final bool punto;
  final _TonoEtiqueta _tono;
  const Etiqueta(this.texto, {super.key, this._color, this._fondo, this.punto = true}) : _tono = _TonoEtiqueta.verde;

  /// `.tag-dark`: lavanda, sin punto.
  const Etiqueta.oscura(this.texto, {super.key})
      : _color = null,
        _fondo = null,
        punto = false,
        _tono = _TonoEtiqueta.oscura;

  /// `.tag-debt`
  const Etiqueta.deuda(this.texto, {super.key})
      : _color = null,
        _fondo = null,
        punto = true,
        _tono = _TonoEtiqueta.deuda;

  /// `.tag-muted`
  const Etiqueta.apagada(this.texto, {super.key})
      : _color = null,
        _fondo = null,
        punto = true,
        _tono = _TonoEtiqueta.apagada;

  /// Solo en la app: registrado sin conexión, aún no enviado al servidor.
  const Etiqueta.pendiente({super.key})
      : texto = 'Sin enviar',
        _color = null,
        _fondo = null,
        punto = true,
        _tono = _TonoEtiqueta.pendiente;

  const Etiqueta.roja(this.texto, {super.key})
      : _color = null,
        _fondo = null,
        punto = true,
        _tono = _TonoEtiqueta.roja;

  Color get color =>
      _color ??
      switch (_tono) {
        _TonoEtiqueta.verde => Colores.verde,
        _TonoEtiqueta.oscura => Colores.acentoTinta,
        _TonoEtiqueta.deuda => Colores.texto2,
        _TonoEtiqueta.apagada => Colores.apagado,
        _TonoEtiqueta.pendiente => Colores.ambar,
        _TonoEtiqueta.roja => Colores.rojo,
      };

  Color get fondo =>
      _fondo ??
      switch (_tono) {
        _TonoEtiqueta.verde => Colores.verdeSuave,
        _TonoEtiqueta.oscura => Colores.acento,
        _TonoEtiqueta.deuda || _TonoEtiqueta.apagada => Colores.superficie3,
        _TonoEtiqueta.pendiente => Colores.ambarSuave,
        _TonoEtiqueta.roja => Colores.rojoSuave,
      };

  @override
  Widget build(BuildContext context) => Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(7)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (punto) ...[
            Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(texto,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, height: 1.2, color: color, fontWeight: FontWeight.w500)),
          ),
        ]),
      );
}

/// `.card`
class Tarjeta extends StatelessWidget {
  final Widget child;
  final bool anillo;
  final EdgeInsetsGeometry relleno;
  const Tarjeta({super.key, required this.child, this.anillo = false, this.relleno = const EdgeInsets.all(18)});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colores.superficie, borderRadius: BorderRadius.circular(Radios.xl), border: Border.all(color: Colores.linea)),
        child: anillo
            ? Stack(children: [
                const Positioned(right: -90, top: -110, child: AnilloDeco()),
                Padding(padding: relleno, child: child),
              ])
            : Padding(padding: relleno, child: child),
      );
}

/// `.deco-ring`: resplandor violeta decorativo.
class AnilloDeco extends StatelessWidget {
  final bool claro;
  const AnilloDeco({super.key, this.claro = false});
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: 220,
          height: 220,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: claro ? const [Color(0x59B6A8FF), Color(0x00B6A8FF)] : const [Color(0x387C64FF), Color(0x007C64FF)],
              stops: const [0, 0.7],
            ),
          ),
        ),
      );
}

/// Degradado radial elíptico como `radial-gradient(rx% ry% at cx% cy%, color 0%, transparent fin%)`.
RadialGradient brilloRadial(Color color, {required double cx, required double cy, double rx = 1.2, double ry = 0.9, double fin = 0.6}) =>
    RadialGradient(radius: 0.5, colors: [color, color.withAlpha(0)], stops: [0, fin], transform: _Elipse(cx, cy, rx, ry));

class _Elipse extends GradientTransform {
  final double cx, cy, rx, ry;
  const _Elipse(this.cx, this.cy, this.rx, this.ry);

  @override
  Matrix4 transform(Rect b, {TextDirection? textDirection}) {
    // El degradado base es un círculo de radio s centrado en la caja: se lleva a la elipse pedida.
    final s = b.shortestSide / 2;
    final sx = rx * b.width / s, sy = ry * b.height / s;
    final tx = b.left + cx * b.width, ty = b.top + cy * b.height;
    return Matrix4(sx, 0, 0, 0, 0, sy, 0, 0, 0, 0, 1, 0, tx - sx * b.center.dx, ty - sy * b.center.dy, 0, 1);
  }
}

/// Fondo `--hero` / `--hero-soft`: degradado vertical violeta con brillo abajo a la derecha.
class FondoHeroe extends StatelessWidget {
  final bool suave;
  final double radio;
  final Color borde;
  final EdgeInsetsGeometry relleno;
  final Widget child;
  const FondoHeroe({super.key, required this.child, this.suave = false, this.radio = Radios.xl, this.borde = const Color(0x4DB6A8FF), this.relleno = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: suave ? Colores.heroeSuave : Colores.heroe,
          borderRadius: BorderRadius.circular(radio),
          border: Border.all(color: borde),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: suave
                ? brilloRadial(Colores.heroeSuaveBrillo, cx: 0.85, cy: 1.2)
                : brilloRadial(Colores.heroeBrillo, cx: 0.85, cy: 1.1),
          ),
          child: Padding(padding: relleno, child: child),
        ),
      );
}

/// `.empty`
class EstadoVacio extends StatelessWidget {
  final List<Forma> icono;
  final String titulo;
  final String mensaje;
  final Widget? accion;
  const EstadoVacio({super.key, required this.icono, required this.titulo, this.mensaje = '', this.accion});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 30),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: Colores.superficie2, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colores.linea2)),
            child: Center(child: Icono(icono, tamano: 24, color: Colores.acento)),
          ),
          const SizedBox(height: 14),
          Text(titulo, style: const TextStyle(fontWeight: FontWeight.w500), textAlign: TextAlign.center),
          if (mensaje.isNotEmpty) ...[
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Text(mensaje, style: TextStyle(fontSize: 13.5, color: Colores.texto2), textAlign: TextAlign.center),
            ),
          ],
          if (accion != null) ...[const SizedBox(height: 18), accion!],
        ]),
      );
}

/// `.muted-note`
class NotaApagada extends StatelessWidget {
  final String texto;
  const NotaApagada(this.texto, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 4, 2, 8),
        child: Text(texto, style: TextStyle(fontSize: 13.5, color: Colores.texto2)),
      );
}

enum _TonoEtiqueta { verde, oscura, deuda, apagada, pendiente, roja }

/// `.hint`: icono y texto secundario.
class Pista extends StatelessWidget {
  final List<Forma> icono;
  final String texto;
  final Color? color;
  const Pista(this.icono, this.texto, {super.key, this.color});
  @override
  Widget build(BuildContext context) {
    final c = color ?? Colores.texto2;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: Icono(icono, tamano: 17, color: c)),
        const SizedBox(width: 8),
        Expanded(child: Text(texto, style: TextStyle(fontSize: 13, color: c))),
      ]),
    );
  }
}

/// `.form-alert`: recuadro rojo con el error general del formulario.
class AlertaFormulario extends StatelessWidget {
  final String texto;
  final Color? color;
  final Color? fondo;
  final List<Forma> icono;
  const AlertaFormulario(this.texto, {super.key, this.color, this.fondo, this.icono = Ic.alert});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 6, bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
            color: fondo ?? Colores.rojoSuave, borderRadius: BorderRadius.circular(Radios.md), border: Border.all(color: (color ?? Colores.rojo).withAlpha(0x66))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: Icono(icono, tamano: 19, color: color ?? Colores.rojo)),
          const SizedBox(width: 10),
          Expanded(child: Text(texto, style: const TextStyle(fontSize: 13.5))),
        ]),
      );
}

/// Iniciales del cliente en un cuadro de color (`.cc-avatar`).
class AvatarCliente extends StatelessWidget {
  final String nombre;
  final bool apagado;
  const AvatarCliente(this.nombre, {super.key, this.apagado = false});

  static String iniciales(String nombre) {
    final letras = nombre.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w.characters.first).join().toUpperCase();
    return letras.isEmpty ? '?' : letras;
  }

  @override
  Widget build(BuildContext context) => Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: apagado ? Colores.superficie3 : Colores.acento, borderRadius: BorderRadius.circular(11)),
        child: Text(iniciales(nombre),
            style: TextStyle(fontSize: 13, height: 1, fontWeight: FontWeight.w600, letterSpacing: 0.26, color: apagado ? Colores.texto2 : Colores.acentoTinta)),
      );
}

/// `.avatar`: círculo con borde fino e icono de usuario lavanda.
class AvatarUsuario extends StatelessWidget {
  final double tamano;
  final List<Forma> icono;
  final Color? color;
  const AvatarUsuario({super.key, this.tamano = 40, this.icono = Ic.user, this.color});
  @override
  Widget build(BuildContext context) => Container(
        width: tamano,
        height: tamano,
        decoration: BoxDecoration(color: Colores.superficie2, shape: BoxShape.circle, border: Border.all(color: Colores.linea2)),
        child: Center(child: Icono(icono, tamano: tamano >= 60 ? 30 : tamano / 2, color: color ?? Colores.acento)),
      );
}

/// `.row-check`: círculo verde con visto.
class MarcaSaldado extends StatelessWidget {
  const MarcaSaldado({super.key});
  @override
  Widget build(BuildContext context) => Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(color: Colores.verde, shape: BoxShape.circle),
        child: Center(child: Icono(Ic.check, tamano: 14, grosor: 2.6, color: Colores.fondo)),
      );
}

/// `.mov-ico` / `.tile-ico`: icono del concepto con insignia de signo
/// (verde = suma deuda, rojo = paga o devuelve).
class IconoConcepto extends StatelessWidget {
  final Concepto concepto;
  final double tamano;
  final bool seleccionado;
  final Color? fondoInsignia;
  const IconoConcepto(this.concepto, {super.key, this.tamano = 36, this.seleccionado = false, this.fondoInsignia});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: tamano,
        height: tamano,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(color: seleccionado ? Colores.acento : Colores.superficie3, borderRadius: BorderRadius.circular(10)),
              child: Center(
                child: Icono(concepto.esDinero ? Ic.cash : Ic.cylinder,
                    tamano: tamano > 36 ? 18 : (tamano < 32 ? 15 : 17), color: seleccionado ? Colores.acentoTinta : Colores.texto),
              ),
            ),
          ),
          Positioned(
            right: tamano < 32 ? -4 : -5,
            top: tamano < 32 ? -4 : -5,
            child: Container(
              width: tamano < 32 ? 14 : 17,
              height: tamano < 32 ? 14 : 17,
              decoration: BoxDecoration(
                color: concepto.esDeuda ? Colores.verde : Colores.rojo,
                shape: BoxShape.circle,
                border: Border.all(color: fondoInsignia ?? Colores.superficie, width: 2),
              ),
              child: Center(
                child: Text(concepto.esDeuda ? '+' : '−',
                    style: TextStyle(fontSize: tamano < 32 ? 10 : 12, height: 1, fontWeight: FontWeight.w600, color: concepto.esDeuda ? Colors.white : Colores.fondo)),
              ),
            ),
          ),
        ]),
      );
}

/// Concepto de un movimiento (`.mov-line`): icono, nombre y valor (verde = deuda, rojo = pago o entrega).
/// Lo usan el historial de deudas y la auditoría.
class FilaConcepto extends StatelessWidget {
  final Detalle d;
  const FilaConcepto(this.d, {super.key});
  @override
  Widget build(BuildContext context) => Row(children: [
        IconoConcepto(d.info),
        const SizedBox(width: 12),
        Expanded(child: Text(d.info.etiqueta, style: TextStyle(fontSize: 13.5, color: Colores.texto2))),
        const SizedBox(width: 12),
        Text(valorDetalle(d), style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: d.info.esDeuda ? Colores.verde : Colores.rojo)),
      ]);
}

/// Fichas de balones pendientes (`.cyl-chip`): solo los tipos con saldo distinto de cero.
class FichasBalones extends StatelessWidget {
  final Saldo saldo;

  /// Fichas que van antes, en la misma fila (p. ej. «Sin enviar»).
  final List<Widget> antes;

  /// Todas las fichas en una fila, sin saltos (quien la usa decide cómo reducirla si no cabe).
  final bool unaFila;
  const FichasBalones(this.saldo, {super.key, this.antes = const [], this.unaFila = false});

  @override
  Widget build(BuildContext context) {
    final fichas = <Widget>[
        ...antes,
        for (final b in balones)
          if (saldo.balones[b.id] != 0)
            Container(
              height: 26,
              padding: const EdgeInsets.only(left: 3, right: 9),
              decoration: BoxDecoration(color: Colores.superficie3, borderRadius: BorderRadius.circular(8)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  constraints: const BoxConstraints(minWidth: 20),
                  height: 20,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: Colores.superficie2, borderRadius: BorderRadius.circular(6)),
                  child: Text('${saldo.balones[b.id]}', style: TextStyle(fontSize: 11.5, height: 1, fontWeight: FontWeight.w500, color: Colores.texto2)),
                ),
                const SizedBox(width: 6),
                Text(b.etiqueta, style: TextStyle(fontSize: 11.5, height: 1.2, color: Colores.texto2)),
              ]),
            ),
      ];
    if (!unaFila) return Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: fichas);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < fichas.length; i++) ...[if (i > 0) const SizedBox(width: 6), fichas[i]],
    ]);
  }
}

/// Antigüedad que se actualiza sola cada 30 s («hace 3 días»).
class Antiguedad extends StatefulWidget {
  final DateTime desde;
  final TextStyle? estilo;
  const Antiguedad(this.desde, {super.key, this.estilo});
  @override
  State<Antiguedad> createState() => _AntiguedadState();
}

class _AntiguedadState extends State<Antiguedad> {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(antiguedad(widget.desde), style: widget.estilo, maxLines: 1, overflow: TextOverflow.ellipsis);
}

/// Separador `1px dashed var(--line-2)`.
class LineaPunteada extends StatelessWidget {
  final Color? color;
  final bool vertical;
  const LineaPunteada({super.key, this.color, this.vertical = false});
  @override
  Widget build(BuildContext context) => CustomPaint(
        size: vertical ? const Size(1, double.infinity) : const Size(double.infinity, 1),
        painter: _Punteado(color ?? Colores.linea2, vertical: vertical),
      );
}

class _Punteado extends CustomPainter {
  final Color color;
  final bool vertical;
  final RRect? Function(Size)? caja;
  _Punteado(this.color, {this.vertical = false}) : caja = null;
  _Punteado.caja(this.color, double radio)
      : vertical = false,
        caja = ((s) => RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(radio)).deflate(0.5));

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    final ruta = Path();
    final r = caja?.call(size);
    if (r != null) {
      ruta.addRRect(r);
    } else if (vertical) {
      ruta
        ..moveTo(0.5, 0)
        ..lineTo(0.5, size.height);
    } else {
      ruta
        ..moveTo(0, 0.5)
        ..lineTo(size.width, 0.5);
    }
    for (final m in ruta.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, math.min(d + 4, m.length)), p);
      }
    }
  }

  @override
  bool shouldRepaint(_Punteado old) => old.color != color;
}

/// Lista con separadores punteados entre elementos (`.mov`, `.rank-row`, `.audit-item`).
class ListaPunteada extends StatelessWidget {
  final List<Widget> hijos;
  const ListaPunteada(this.hijos, {super.key});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, h) in hijos.indexed) ...[if (i > 0) const LineaPunteada(), h],
      ]);
}

/// `.stat-rows`: etiqueta a la izquierda, cifra fina a la derecha, separadas por líneas punteadas.
class FilasEstadistica extends StatelessWidget {
  final List<(String, String)> filas;
  const FilasEstadistica(this.filas, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (etiqueta, valor) in filas) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 11),
              child: Row(
                  // El sobrante de la etiqueta (Flexible) va entre ambos textos: el valor queda pegado a la derecha.
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                Flexible(child: Text(etiqueta, style: TextStyle(fontSize: 13.5, color: Colores.texto2))),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(valor,
                      textAlign: TextAlign.right,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: valor.length > 14 ? 14 : 18, fontWeight: FontWeight.w300)),
                ),
              ]),
            ),
            const LineaPunteada(),
          ],
        ]),
      );
}

// ---------------------------------------------------------------------------
// Botones
// ---------------------------------------------------------------------------

enum TipoBoton { primario, secundario, punteado, fantasma }

/// `.btn` (`.btn-primary`, `.btn-secondary`, `.btn-dashed`, `.btn-ghost-light`, `.btn-sm`, `.btn-block`).
class Boton extends StatelessWidget {
  final String texto;
  final List<Forma>? icono;
  final VoidCallback? alPulsar;
  final TipoBoton tipo;
  final bool bloque;
  final bool pequeno;
  final bool cargando;
  final double? alto;
  final bool soloIcono;

  const Boton(this.texto,
      {super.key, this.icono, this.alPulsar, this.tipo = TipoBoton.primario, this.bloque = false, this.pequeno = false, this.cargando = false, this.alto, this.soloIcono = false});
  const Boton.secundario(this.texto, {super.key, this.icono, this.alPulsar, this.bloque = false, this.pequeno = false, this.cargando = false, this.alto, this.soloIcono = false})
      : tipo = TipoBoton.secundario;
  const Boton.punteado(this.texto, {super.key, this.icono, this.alPulsar, this.pequeno = false, this.alto})
      : tipo = TipoBoton.punteado,
        bloque = true,
        cargando = false,
        soloIcono = false;

  @override
  Widget build(BuildContext context) {
    final inactivo = alPulsar == null && !cargando;
    final (fondo, tinta, borde) = inactivo
        ? (Colores.superficie2, Colores.apagado, Colores.linea)
        : switch (tipo) {
            TipoBoton.primario => (Colores.acento, Colores.acentoTinta, Colors.transparent),
            TipoBoton.secundario => (Colores.superficie, Colores.texto, Colores.linea2),
            TipoBoton.punteado => (Colors.transparent, Colores.texto2, Colors.transparent),
            TipoBoton.fantasma => (Colores.fantasma, Colores.texto, Colores.fantasmaLinea),
          };
    final radio = pequeno ? 9.0 : Radios.sm;
    final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(radio), side: borde == Colors.transparent ? BorderSide.none : BorderSide(color: borde));
    final tamIcono = pequeno ? 16.0 : 18.0;
    final Widget? marca = cargando
        ? SizedBox(width: tamIcono, height: tamIcono, child: CircularProgressIndicator(strokeWidth: 2, color: tinta))
        : (icono == null ? null : Icono(icono!, tamano: tamIcono, color: tinta));
    final estilo = TextStyle(fontSize: pequeno ? 13 : 14.5, height: 1.25, fontWeight: FontWeight.w500, color: tinta);
    // `.btn` no parte el texto (salvo `.btn-block`): si no cabe, se reduce un poco en vez de recortarse.
    final contenido = soloIcono && marca != null
        ? marca
        : bloque
            ? Row(mainAxisSize: MainAxisSize.min, children: [
                if (marca != null) ...[marca, const SizedBox(width: 8)],
                Flexible(child: Text(texto, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: estilo)),
              ])
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (marca != null) ...[marca, const SizedBox(width: 8)],
                  Text(texto, maxLines: 1, style: estilo),
                ]),
              );
    Widget boton = Material(
      color: fondo,
      shape: forma,
      child: InkWell(
        customBorder: forma,
        onTap: cargando ? null : alPulsar,
        child: Container(
          constraints: BoxConstraints(minHeight: alto ?? (pequeno ? 36 : 46), minWidth: soloIcono ? (alto ?? 40) : 0),
          padding: EdgeInsets.symmetric(horizontal: soloIcono ? 0 : (pequeno ? 14 : 22), vertical: bloque ? 8 : 0),
          alignment: Alignment.center,
          child: contenido,
        ),
      ),
    );
    if (tipo == TipoBoton.punteado) boton = CustomPaint(foregroundPainter: _Punteado.caja(Colores.linea2, radio), child: boton);
    if (soloIcono) boton = Tooltip(message: texto, child: boton);
    return bloque ? SizedBox(width: double.infinity, child: boton) : boton;
  }
}

/// `.chip`: filtro o selector (tipo de documento, tipo de auditoría).
class Ficha extends StatelessWidget {
  final String texto;
  final bool seleccionada;
  final VoidCallback alPulsar;

  /// El texto se reduce si no cabe (fichas que reparten el ancho de una fila).
  final bool encoger;
  const Ficha(this.texto, {super.key, required this.seleccionada, required this.alPulsar, this.encoger = false});

  Widget _textoFicha() =>
      Text(texto, maxLines: 1, style: TextStyle(fontSize: 13, height: 1.2, color: seleccionada ? Colores.acento2 : Colores.texto2));

  @override
  Widget build(BuildContext context) {
    final forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radios.sm),
      side: BorderSide(color: seleccionada ? Colores.acentoLinea : Colores.linea2),
    );
    return Semantics(
      button: true,
      selected: seleccionada,
      child: Material(
        color: seleccionada ? Colores.acentoSuave : Colores.superficie,
        shape: forma,
        child: InkWell(
          customBorder: forma,
          onTap: alPulsar,
          child: Container(
            height: 36,
            padding: EdgeInsets.symmetric(horizontal: encoger ? 8 : 14),
            alignment: Alignment.center,
            child: encoger ? FittedBox(fit: BoxFit.scaleDown, child: _textoFicha()) : _textoFicha(),
          ),
        ),
      ),
    );
  }
}

/// Fila de fichas desplazable en horizontal (`.chips`).
class FilaFichas extends StatelessWidget {
  final List<Widget> fichas;
  const FilaFichas(this.fichas, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final (i, f) in fichas.indexed) ...[if (i > 0) const SizedBox(width: 8), f],
          ]),
        ),
      );
}

// ---------------------------------------------------------------------------
// Formularios
// ---------------------------------------------------------------------------

/// `.field`: etiqueta arriba, control y error abajo.
class Campo extends StatelessWidget {
  final String etiqueta;
  final bool opcional;
  final Widget child;
  final String? error;
  final double separacion;
  final double margen;
  const Campo({super.key, required this.etiqueta, required this.child, this.opcional = false, this.error, this.separacion = 7, this.margen = 16});

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: margen),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text.rich(TextSpan(children: [
            TextSpan(text: etiqueta),
            if (opcional) TextSpan(text: '  Opcional', style: TextStyle(fontSize: 11.5, color: Colores.apagado)),
          ]), style: TextStyle(fontSize: 12.5, color: Colores.texto2)),
          SizedBox(height: separacion),
          child,
          if (error != null) ...[SizedBox(height: separacion), ErrorCampo(error!)],
        ]),
      );
}

/// `.field-error`
class ErrorCampo extends StatelessWidget {
  final String texto;
  const ErrorCampo(this.texto, {super.key});
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: EdgeInsets.only(top: 1), child: Icono(Ic.alert, tamano: 15, color: Colores.rojo)),
        const SizedBox(width: 6),
        Expanded(child: Text(texto, style: TextStyle(fontSize: 12.5, color: Colores.rojo))),
      ]);
}

/// `.input`: caja de texto con icono o prefijo opcional y halo al enfocar.
class Entrada extends StatefulWidget {
  final TextEditingController? controller;
  final String? pista;
  final List<Forma>? icono;
  final String? prefijo;
  final Widget? sufijo;
  final bool error;
  final bool habilitado;
  final bool compacto;
  final bool oculto;
  final bool mayusculas;
  final TextInputType? teclado;
  final List<TextInputFormatter>? formateadores;
  final int? maxLargo;
  final int maxLineas;
  final int? minLineas;
  final ValueChanged<String>? alCambiar;
  final ValueChanged<String>? alEnviar;
  final Iterable<String>? autocompletar;
  final TextInputAction? accion;
  final bool autocorregir;
  final TextAlign alineacion;
  final TextStyle? estilo;
  const Entrada({
    super.key,
    this.controller,
    this.pista,
    this.icono,
    this.prefijo,
    this.sufijo,
    this.error = false,
    this.habilitado = true,
    this.compacto = false,
    this.oculto = false,
    this.mayusculas = false,
    this.teclado,
    this.formateadores,
    this.maxLargo,
    this.maxLineas = 1,
    this.minLineas,
    this.alCambiar,
    this.alEnviar,
    this.autocompletar,
    this.accion,
    this.autocorregir = true,
    this.alineacion = TextAlign.start,
    this.estilo,
  });

  @override
  State<Entrada> createState() => _EntradaState();
}

class _EntradaState extends State<Entrada> {
  final _foco = FocusNode();

  /// Contraseña a la vista (botón del ojo, solo en campos [Entrada.oculto]).
  var _ver = false;

  @override
  void initState() {
    super.initState();
    _foco.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final rojo = OutlineInputBorder(borderRadius: BorderRadius.circular(Radios.sm), borderSide: BorderSide(color: Colores.rojo));
    final Widget? delante = w.icono != null
        ? Padding(padding: const EdgeInsets.only(left: 15, right: 11), child: Icono(w.icono!, tamano: 18, color: Colores.apagado))
        : w.prefijo != null
            ? Padding(padding: const EdgeInsets.only(left: 16, right: 10), child: Text(w.prefijo!, style: TextStyle(fontSize: 15, color: Colores.acento)))
            : null;
    final halo = w.error ? Colores.rojoSuave : (_foco.hasFocus ? Colores.acentoSuave : Colors.transparent);
    final vertical = w.compacto ? 12.0 : 14.0;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(Radios.sm), boxShadow: [BoxShadow(color: halo, spreadRadius: 3)]),
      child: TextField(
        controller: w.controller,
        focusNode: _foco,
        enabled: w.habilitado,
        obscureText: w.oculto && !_ver,
        keyboardType: w.teclado,
        inputFormatters: w.formateadores,
        maxLength: w.maxLargo,
        maxLines: w.maxLineas,
        minLines: w.minLineas,
        onChanged: w.alCambiar,
        onSubmitted: w.alEnviar,
        autofillHints: w.autocompletar,
        textInputAction: w.accion,
        autocorrect: w.autocorregir,
        textAlign: w.alineacion,
        textCapitalization: w.mayusculas ? TextCapitalization.characters : TextCapitalization.none,
        style: TextStyle(fontSize: 15, height: 1.3, color: w.habilitado ? Colores.texto : Colores.apagado, fontWeight: w.prefijo != null ? FontWeight.w500 : FontWeight.w400)
            .merge(w.estilo),
        decoration: InputDecoration(
          hintText: w.pista,
          counterText: '',
          fillColor: w.habilitado ? Colores.superficie2 : Colores.superficie,
          prefixIcon: delante,
          prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
          suffixIcon: w.oculto
              ? Semantics(
                  button: true,
                  label: _ver ? 'Ocultar contraseña' : 'Ver contraseña',
                  excludeSemantics: true,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(Radios.sm),
                    onTap: () => setState(() => _ver = !_ver),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Icono(_ver ? Ic.eyeOff : Ic.eye, tamano: 19, color: _ver ? Colores.acento : Colores.apagado),
                    ),
                  ),
                )
              : w.sufijo,
          suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
          contentPadding: EdgeInsets.fromLTRB(delante == null ? 16 : 0, vertical, 16, vertical),
          enabledBorder: w.error ? rojo : null,
          focusedBorder: w.error ? rojo : null,
        ),
      ),
    );
  }
}

/// `.search`: búsqueda con lupa y botón para limpiar.
class Buscador extends StatelessWidget {
  final TextEditingController controller;
  final String pista;
  final ValueChanged<String> alCambiar;
  final ValueChanged<String>? alEnviar;
  const Buscador({super.key, required this.controller, required this.pista, required this.alCambiar, this.alEnviar});

  @override
  Widget build(BuildContext context) => Entrada(
        controller: controller,
        pista: pista,
        icono: Ic.search,
        compacto: true,
        autocorregir: false,
        accion: TextInputAction.search,
        alCambiar: alCambiar,
        // Al terminar de buscar se suelta el foco: el teclado no vuelve a abrirse al regresar a la pantalla.
        alEnviar: (v) {
          FocusManager.instance.primaryFocus?.unfocus();
          alEnviar?.call(v);
        },
        sufijo: controller.text.isEmpty
            ? null
            : Padding(
                padding: const EdgeInsets.only(right: 7),
                child: Tooltip(
                  message: 'Limpiar búsqueda',
                  child: Material(
                    color: Colores.superficie3,
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        controller.clear();
                        alCambiar('');
                      },
                      child: const SizedBox(width: 32, height: 32, child: Center(child: Icono(Ic.close, tamano: 15))),
                    ),
                  ),
                ),
              ),
      );
}

// ---------------------------------------------------------------------------
// Sincronización
// ---------------------------------------------------------------------------

/// Franja bajo la barra superior con el estado de la conexión y la cola de envío (solo en la app).
class BarraSincronizacion extends StatelessWidget {
  const BarraSincronizacion({super.key});

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final cola = e.enCola.length;
    // Sin conexión y sin nada por enviar no se muestra aviso: se trabaja igual con los datos guardados.
    if (cola == 0) return const SizedBox.shrink();
    final String texto;
    final Color color;
    final List<Forma> icono;
    if (!e.enLinea) {
      texto = 'Sin conexión · ${plural(cola, 'operación', 'operaciones')} por enviar';
      color = Colores.ambar;
      icono = Ic.cloudOff;
    } else {
      texto = 'Enviando ${plural(cola, 'operación', 'operaciones')}…';
      color = Colores.acento;
      icono = Ic.cloudUp;
    }
    return Material(
      color: color.withAlpha(0x1A),
      child: InkWell(
        onTap: e.sincronizando ? null : e.sincronizar,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colores.linea))),
          child: Row(children: [
            Icono(icono, tamano: 17, color: color),
            const SizedBox(width: 10),
            Expanded(child: Text(texto, style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w500))),
            if (e.sincronizando)
              SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: color))
            else
              Icono(Ic.refresh, tamano: 16, color: color),
          ]),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Notificaciones y modales
// ---------------------------------------------------------------------------

/// `.toast`: aviso breve encima de la barra inferior.
void avisar(BuildContext context, String mensaje, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      padding: EdgeInsets.zero,
      duration: const Duration(milliseconds: 2800),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 92),
      content: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 440),
          padding: const EdgeInsets.fromLTRB(8, 8, 18, 8),
          decoration: BoxDecoration(
            color: Colores.superficie2,
            borderRadius: BorderRadius.circular(Radios.md),
            border: Border.all(color: Colores.linea2),
            boxShadow: Colores.sombra,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(color: error ? Colores.rojoSuave : Colores.verdeSuave, borderRadius: BorderRadius.circular(9)),
              child: Center(child: Icono(error ? Ic.alert : Ic.check, tamano: 16, grosor: 2.2, color: error ? Colores.rojo : Colores.verde)),
            ),
            const SizedBox(width: 12),
            Flexible(child: Text(mensaje, style: TextStyle(fontFamily: fuente, fontSize: 13.5, color: Colores.texto))),
          ]),
        ),
      ),
    ));
}

/// Muestra un diálogo con el fondo oscurecido y desenfocado de `.modal-backdrop`.
Future<T?> mostrarDialogo<T>(BuildContext context, WidgetBuilder builder) => showDialog<T>(
      context: context,
      barrierColor: const Color(0xB3030306),
      builder: (c) => BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6), child: builder(c)),
    );

/// Popover: tarjetita flotante junto a [punto] (posición global de la pulsación).
/// Se cierra al tocar fuera.
Future<void> mostrarPopover(BuildContext context, Offset punto, Widget contenido) => showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 140),
      pageBuilder: (c, _, _) => CustomSingleChildLayout(
        delegate: _PosicionPopover(punto, MediaQuery.paddingOf(c)),
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            decoration: BoxDecoration(
              color: Colores.superficie2,
              borderRadius: BorderRadius.circular(Radios.md),
              border: Border.all(color: Colores.linea2),
              boxShadow: Colores.sombra,
            ),
            child: contenido,
          ),
        ),
      ),
      transitionBuilder: (_, animacion, _, hijo) {
        final curva = CurvedAnimation(parent: animacion, curve: Curves.easeOutCubic);
        return FadeTransition(opacity: curva, child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(curva), child: hijo));
      },
    );

/// Coloca el popover encima del punto (o debajo si no cabe), sin salirse de la pantalla.
class _PosicionPopover extends SingleChildLayoutDelegate {
  final Offset punto;
  final EdgeInsets seguro;
  const _PosicionPopover(this.punto, this.seguro);

  static const _margen = 12.0;
  static const _separacion = 14.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints k) => BoxConstraints(maxWidth: math.min(280, k.maxWidth - _margen * 2), maxHeight: k.maxHeight / 2);

  @override
  Offset getPositionForChild(Size pantalla, Size hijo) {
    final x = (punto.dx - hijo.width / 2).clamp(_margen, math.max(_margen, pantalla.width - hijo.width - _margen)).toDouble();
    var y = punto.dy - hijo.height - _separacion;
    if (y < seguro.top + _margen) y = punto.dy + _separacion;
    return Offset(x, math.min(y, pantalla.height - seguro.bottom - hijo.height - _margen));
  }

  @override
  bool shouldRelayout(_PosicionPopover old) => old.punto != punto || old.seguro != seguro;
}

/// `.modal`: icono lavanda, título, texto y acciones en dos columnas.
class Modal extends StatelessWidget {
  final List<Forma> icono;
  final String titulo;
  final String? mensaje;
  final Widget? cuerpo;
  final List<Widget> acciones;
  const Modal({super.key, required this.icono, required this.titulo, this.mensaje, this.cuerpo, required this.acciones});

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 390),
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: Colores.superficie,
                  borderRadius: BorderRadius.circular(Radios.xl),
                  border: Border.all(color: Colores.linea2),
                  boxShadow: Colores.sombra,
                ),
                child: Stack(children: [
                  Positioned(
                    top: -140,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: SizedBox(
                        width: 320,
                        height: 240,
                        child: DecoratedBox(decoration: BoxDecoration(gradient: brilloRadial(const Color(0x4D7C64FF), cx: 0.5, cy: 0.5, rx: 0.5, ry: 0.5, fin: 1))),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 26, 22, 20),
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Center(
                        child: Container(
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(color: Colores.acento, borderRadius: BorderRadius.circular(16)),
                          child: Center(child: Icono(icono, tamano: 24, color: Colores.acentoTinta)),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(titulo, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w400, height: 1.3)),
                      if (mensaje != null) ...[
                        const SizedBox(height: 8),
                        Text(mensaje!, textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, color: Colores.texto2)),
                      ],
                      if (cuerpo != null) ...[const SizedBox(height: 14), cuerpo!],
                      const SizedBox(height: 22),
                      Row(children: [
                        for (final (i, a) in acciones.indexed) ...[if (i > 0) const SizedBox(width: 10), Expanded(child: a)],
                      ]),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}

Future<bool> confirmar(BuildContext context,
    {required String titulo, required String mensaje, String aceptar = 'Confirmar', String cancelar = 'Cancelar', List<Forma> icono = Ic.info}) async {
  final r = await mostrarDialogo<bool>(
    context,
    (c) => Modal(icono: icono, titulo: titulo, mensaje: mensaje, acciones: [
      Boton.secundario(cancelar, alPulsar: () => Navigator.pop(c, false)),
      Boton(aceptar, alPulsar: () => Navigator.pop(c, true)),
    ]),
  );
  return r ?? false;
}

Future<void> alerta(BuildContext context, {required String titulo, required String mensaje, List<Forma> icono = Ic.alert, String aceptar = 'Entendido'}) =>
    mostrarDialogo<void>(
      context,
      (c) => Modal(icono: icono, titulo: titulo, mensaje: mensaje, acciones: [Boton(aceptar, alPulsar: () => Navigator.pop(c))]),
    );

/// Ejecuta una acción y muestra su error (sin conexión, reglas, etc.) si falla.
Future<T?> intentar<T>(BuildContext context, Future<T> Function() accion, {String tituloError = 'No se pudo completar'}) async {
  try {
    return await accion();
  } on Fallo catch (f) {
    if (context.mounted) {
      final sinRed = f == falloSinConexion;
      await alerta(context, titulo: sinRed ? 'Sin conexión' : tituloError, mensaje: f.mensaje, icono: sinRed ? Ic.cloudOff : Ic.alert);
    }
    return null;
  }
}
