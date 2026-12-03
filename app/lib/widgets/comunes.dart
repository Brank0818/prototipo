import 'dart:async';

import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';

/// Etiqueta pequeña («Activa», «Con deuda», «Sin enviar»…).
class Etiqueta extends StatelessWidget {
  final String texto;
  final Color color;
  final Color? fondo;
  final IconData? icono;
  const Etiqueta(this.texto, {super.key, this.color = Colores.texto2, this.fondo, this.icono});

  const Etiqueta.acento(this.texto, {super.key, this.icono})
      : color = Colores.acento,
        fondo = Colores.acentoSuave;

  const Etiqueta.pendiente({super.key})
      : texto = 'Sin enviar',
        color = Colores.ambar,
        fondo = const Color(0x24F2B84B),
        icono = Icons.cloud_upload_outlined;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: fondo ?? Colores.superficie3, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icono != null) ...[Icon(icono, size: 13, color: color), const SizedBox(width: 4)],
          Text(texto, style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600)),
        ]),
      );
}

class EstadoVacio extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final String mensaje;
  final Widget? accion;
  const EstadoVacio({super.key, required this.icono, required this.titulo, this.mensaje = '', this.accion});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(color: Colores.superficie2, shape: BoxShape.circle),
            child: Icon(icono, color: Colores.texto2),
          ),
          const SizedBox(height: 14),
          Text(titulo, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600), textAlign: TextAlign.center),
          if (mensaje.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(mensaje, style: const TextStyle(color: Colores.texto2), textAlign: TextAlign.center),
          ],
          if (accion != null) ...[const SizedBox(height: 16), accion!],
        ]),
      );
}

class Seccion extends StatelessWidget {
  final String titulo;
  final Widget? extra;
  const Seccion(this.titulo, {super.key, this.extra});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
        child: Row(children: [
          Flexible(child: Text(titulo, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis)),
          if (extra != null) ...[const SizedBox(width: 8), extra!],
        ]),
      );
}

class Contador extends StatelessWidget {
  final int n;
  const Contador(this.n, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        decoration: BoxDecoration(color: Colores.superficie3, borderRadius: BorderRadius.circular(999)),
        child: Text('$n', style: const TextStyle(fontSize: 12, color: Colores.texto2)),
      );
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
  Widget build(BuildContext context) => Text(antiguedad(widget.desde), style: widget.estilo);
}

/// Saldos de balones en fichas («10 kg · 2»).
class FichasBalones extends StatelessWidget {
  final Saldo saldo;
  final bool mostrarCeros;
  const FichasBalones(this.saldo, {super.key, this.mostrarCeros = false});

  @override
  Widget build(BuildContext context) => Wrap(spacing: 6, runSpacing: 6, children: [
        for (final b in balones)
          if (mostrarCeros || saldo.balones[b.id]! > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: saldo.balones[b.id]! > 0 ? Colores.verdeSuave : Colores.superficie2,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text('${b.etiqueta} · ${saldo.balones[b.id]}',
                  style: TextStyle(fontSize: 12, color: saldo.balones[b.id]! > 0 ? Colores.verde : Colores.apagado, fontWeight: FontWeight.w600)),
            ),
      ]);
}

/// Franja superior con el estado de la conexión y la cola de envío.
class BarraSincronizacion extends StatelessWidget {
  const BarraSincronizacion({super.key});

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final cola = e.enCola.length;
    final rechazadas = e.rechazadas.length;
    if (e.enLinea && cola == 0 && rechazadas == 0) return const SizedBox.shrink();
    final String texto;
    final Color color;
    final IconData icono;
    if (rechazadas > 0) {
      texto = '${plural(rechazadas, 'operación rechazada', 'operaciones rechazadas')} · revisa Avisos';
      color = Colores.rojo;
      icono = Icons.error_outline;
    } else if (!e.enLinea) {
      texto = cola > 0 ? 'Sin conexión · ${plural(cola, 'operación', 'operaciones')} por enviar' : 'Sin conexión · trabajando con datos guardados';
      color = Colores.ambar;
      icono = Icons.cloud_off_outlined;
    } else {
      texto = 'Enviando ${plural(cola, 'operación', 'operaciones')}…';
      color = Colores.acento;
      icono = Icons.cloud_upload_outlined;
    }
    return Material(
      color: color.withValues(alpha: 0.12),
      child: InkWell(
        onTap: e.sincronizando ? null : e.sincronizar,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(children: [
            Icon(icono, size: 18, color: color),
            const SizedBox(width: 8),
            Expanded(child: Text(texto, style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w500))),
            if (e.sincronizando)
              SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: color))
            else
              Icon(Icons.refresh, size: 18, color: color),
          ]),
        ),
      ),
    );
  }
}

void avisar(BuildContext context, String mensaje, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(children: [
        Icon(error ? Icons.error_outline : Icons.check_circle_outline, color: error ? Colores.rojo : Colores.acento, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(mensaje)),
      ]),
    ));
}

Future<bool> confirmar(BuildContext context, {required String titulo, required String mensaje, String aceptar = 'Confirmar', IconData icono = Icons.help_outline}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      icon: Icon(icono, color: Colores.acento),
      title: Text(titulo),
      content: Text(mensaje, style: const TextStyle(color: Colores.texto2)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar', style: TextStyle(color: Colores.texto2))),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(aceptar)),
      ],
    ),
  );
  return r ?? false;
}

Future<void> alerta(BuildContext context, {required String titulo, required String mensaje, IconData icono = Icons.error_outline}) => showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        icon: Icon(icono, color: icono == Icons.error_outline ? Colores.rojo : Colores.acento),
        title: Text(titulo),
        content: Text(mensaje, style: const TextStyle(color: Colores.texto2)),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Entendido'))],
      ),
    );

/// Ejecuta una acción y muestra su error (sin conexión, reglas, etc.) si falla.
Future<T?> intentar<T>(BuildContext context, Future<T> Function() accion, {String tituloError = 'No se pudo completar'}) async {
  try {
    return await accion();
  } on Fallo catch (f) {
    if (context.mounted) {
      await alerta(context, titulo: f == falloSinConexion ? 'Sin conexión' : tituloError, mensaje: f.mensaje,
          icono: f == falloSinConexion ? Icons.cloud_off_outlined : Icons.error_outline);
    }
    return null;
  }
}
