part of '../comunes.dart';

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

  /// Acción destructiva (eliminar): icono y texto en rojo.
  final bool peligro;

  /// Una línea divisora la separa de la opción anterior.
  final bool lineaAntes;
  const OpcionMenu(this.etiqueta, this.icono, this.accion, {this.peligro = false, this.lineaAntes = false});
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
    if (alRefrescar != null) lista = _DeslizarParaRefrescar(alRefrescar: alRefrescar!, child: lista);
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
  Widget build(BuildContext context) {
    final boton = Semantics(button: true, label: tooltip, excludeSemantics: true, child: _CajaIcono(icono, redondo: redondo, pequeno: pequeno, alPulsar: alPulsar));
    // Los redondos de la barra superior (atrás) no muestran su texto al mantenerlos pulsados.
    return redondo ? boton : Tooltip(message: tooltip, child: boton);
  }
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
    // Los redondos (atrás y kebab de la barra superior) van sin fondo ni borde: al pulsarlos se
    // ilumina un círculo ([_resaltado]).
    final ShapeBorder forma = redondo
        ? const CircleBorder()
        : RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(pequeno ? 9 : Radios.sm),
            side: pequeno ? BorderSide(color: Colores.linea2) : BorderSide.none,
          );
    final caja = SizedBox(width: lado, height: lado, child: Center(child: Icono(icono, tamano: pequeno ? 16 : 19)));
    return Material(
      type: MaterialType.transparency,
      shape: forma,
      child: alPulsar == null
          ? caja
          : InkWell(customBorder: forma, highlightColor: redondo ? _resaltado : null, onTap: alPulsar, child: caja),
    );
  }
}

/// `.kebab` + `.menu`: opciones de la pantalla (solo el detalle del cliente tiene menú en la
/// barra superior) o, [pequeno], de cada movimiento de su historial.
class MenuKebab extends StatelessWidget {
  final List<OpcionMenu> opciones;
  final String? titulo;
  final bool pequeno;
  const MenuKebab({super.key, required this.opciones, this.titulo, this.pequeno = false});

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Menú',
        // Sin texto al mantenerlo pulsado (tooltip vacío). El Material transparente recibe la tinta
        // del InkWell del PopupMenuButton: sin él se pintaría debajo del fondo de la barra superior.
        child: Material(
        type: MaterialType.transparency,
        shape: const CircleBorder(),
        // El resaltado al pulsar también se ve en las opciones del menú (heredan este tema).
        child: Theme(
          data: Theme.of(context).copyWith(highlightColor: _resaltado),
          child: PopupMenuButton<VoidCallback>(
          tooltip: '',
          offset: Offset(0, pequeno ? 38 : 48),
          constraints: BoxConstraints.tightFor(width: pequeno ? 200 : 268),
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
            for (final o in opciones) ...[
              if (o.lineaAntes)
                _FijoMenu(alto: 9, child: Center(child: Container(height: 1, color: Colores.linea))),
              PopupMenuItem<VoidCallback>(
                value: o.accion,
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  Icono(o.icono, tamano: 18, color: o.peligro ? Colores.rojo : Colores.texto2),
                  const SizedBox(width: 12),
                  Flexible(
                      child: Text(o.etiqueta, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: o.peligro ? Colores.rojo : Colores.texto2))),
                ]),
              ),
            ],
          ],
          // El InkWell es del PopupMenuButton: círculo y resaltado como el botón de atrás.
          borderRadius: BorderRadius.circular(pequeno ? 17 : 20),
          child: _CajaIcono(Ic.kebab, redondo: true, pequeno: pequeno),
        ),
        ),
        ),
      );
}

/// Resaltado al pulsar los botones sin fondo de la barra superior (el tema lo deja transparente).
Color get _resaltado => Colores.superficie3;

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

/// Deslizar hacia abajo desde el inicio de la lista llama a [alRefrescar] sin ninguna animación
/// (no hay círculo de carga): una vez por gesto y sin repetir mientras la anterior no termina.
class _DeslizarParaRefrescar extends StatefulWidget {
  final Future<void> Function() alRefrescar;
  final Widget child;
  const _DeslizarParaRefrescar({required this.alRefrescar, required this.child});

  @override
  State<_DeslizarParaRefrescar> createState() => _DeslizarParaRefrescarState();
}

class _DeslizarParaRefrescarState extends State<_DeslizarParaRefrescar> {
  /// Lo que hay que tirar más allá del inicio para que cuente.
  static const _umbral = 80.0;
  var _tirado = 0.0;
  var _lanzado = false;
  var _ocupado = false;

  Future<void> _refrescar() async {
    if (_ocupado) return;
    _ocupado = true;
    try {
      await widget.alRefrescar();
    } finally {
      _ocupado = false;
    }
  }

  bool _alDesplazar(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    if (n is ScrollStartNotification) {
      _tirado = 0;
      _lanzado = false;
    } else if (n is OverscrollNotification && n.dragDetails != null && n.overscroll < 0) {
      _tirado -= n.overscroll;
      if (!_lanzado && _tirado >= _umbral) {
        _lanzado = true;
        _refrescar();
      }
    } else if (n is ScrollUpdateNotification && n.metrics.pixels > n.metrics.minScrollExtent) {
      _tirado = 0;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollNotification>(onNotification: _alDesplazar, child: widget.child);
}

/// Cierra la sesión tras confirmar (antes intenta enviar lo pendiente de este usuario).
Future<void> cerrarSesion(BuildContext context) async {
  final e = context.read<EstadoApp>();
  final mias = e.enCola.where((p) => p.usuarioId == e.usuario?.id).length;
  if (mias > 0) {
    await e.sincronizar();
    if (!context.mounted) return;
  }
  final ok = await confirmar(context,
      titulo: '¿Cerrar sesión?',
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
