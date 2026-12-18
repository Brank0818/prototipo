part of '../comunes.dart';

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
