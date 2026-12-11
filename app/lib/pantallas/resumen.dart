import 'dart:math' as math;

import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'detalle_cliente.dart';

/// Panel de resumen, como `js/views/summary.js`: deuda total, balones pendientes y mayores deudas.
class PantallaResumen extends StatelessWidget {
  const PantallaResumen({super.key});

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final r = calcularResumen(e.clientes);
    final top = r.ranking.where((x) => x.situacion.saldo.dinero > 0).take(5).toList();
    final maximo = top.isEmpty ? 1 : top.first.situacion.saldo.dinero;

    // Estadísticas compactas: deuda total con los clientes que deben y, debajo, los balones.
    final estadisticas = Tarjeta(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Seccion('Estadísticas'),
        // `.money-card`
        FondoHeroe(
          suave: true,
          radio: Radios.lg,
          borde: const Color(0x2EB6A8FF),
          relleno: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icono(Ic.cash, tamano: 16, color: Colores.acento),
                  SizedBox(width: 8),
                  Flexible(child: Text('Deuda total de dinero', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Colores.texto2))),
                ]),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(formatoSoles(r.totales.dinero), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w300, height: 1.1, letterSpacing: -0.6)),
                ),
              ]),
            ),
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('${r.deudores}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w300, height: 1.1)),
              Text(r.deudores == 1 ? 'cliente con deuda' : 'clientes con deuda', style: TextStyle(fontSize: 11.5, color: Colores.texto2)),
            ]),
          ]),
        ),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (i, b) in balones.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _Anillo(
                etiqueta: b.etiqueta,
                total: r.totales.balones[b.id]!,
                parte: r.deudores == 0 ? 0 : r.deudoresPorBalon[b.id]! / r.deudores,
                pie: plural(r.deudoresPorBalon[b.id]!, 'cliente', 'clientes'),
              ),
            ),
          ],
        ]),
      ]),
    );

    final mayores = Tarjeta(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Seccion('Mayores deudas'),
        if (top.isEmpty)
          const EstadoVacio(icono: Ic.check, titulo: 'Sin deudas de dinero')
        else
          ListaPunteada([
            for (final x in top)
              _FilaRanking(
                nombre: x.cliente.nombre,
                valor: x.situacion.saldo.dinero,
                maximo: maximo,
                alPulsar: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PantallaDetalleCliente(x.cliente.id))),
              ),
          ]),
      ]),
    );

    return Pantalla(
      titulo: 'Resumen general',
      espacioNav: true,
      alRefrescar: e.sincronizar,
      hijos: [
        LayoutBuilder(
          builder: (context, k) => k.maxWidth >= 928
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: estadisticas),
                  const SizedBox(width: 20),
                  Expanded(child: mayores),
                ])
              : Column(children: [estadisticas, mayores]),
        ),
      ],
    );
  }
}

/// `.ring-stat`: anillo lavanda con el total de balones y los clientes que los deben.
class _Anillo extends StatelessWidget {
  final String etiqueta;
  final int total;
  final double parte;
  final String pie;
  const _Anillo({required this.etiqueta, required this.total, required this.parte, required this.pie});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        decoration: BoxDecoration(color: Colores.superficie2, borderRadius: BorderRadius.circular(Radios.md), border: Border.all(color: Colores.linea)),
        child: Column(children: [
          Text(etiqueta, style: TextStyle(fontSize: 12.5, color: Colores.texto2)),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, k) {
            final lado = math.min(60.0, k.maxWidth);
            return SizedBox(
              width: lado,
              height: lado,
              child: CustomPaint(
                painter: _PintorAnillo(parte),
                child: Center(child: Text('$total', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w300, height: 1))),
              ),
            );
          }),
          const SizedBox(height: 8),
          Text(pie, textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: Colores.apagado)),
        ]),
      );
}

class _PintorAnillo extends CustomPainter {
  final double parte;
  _PintorAnillo(this.parte);

  @override
  void paint(Canvas canvas, Size size) {
    const grosor = 5.0;
    final rect = (Offset.zero & size).deflate(grosor / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = grosor
      ..color = Colores.superficie3;
    canvas.drawOval(rect, base);
    if (parte <= 0) return;
    final barrido = 2 * math.pi * parte.clamp(0, 1);
    // Resplandor (drop-shadow lavanda) y arco.
    canvas.drawArc(rect, -math.pi / 2, barrido, false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = grosor
          ..color = const Color(0x33B6A8FF)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    canvas.drawArc(rect, -math.pi / 2, barrido, false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = grosor
          ..color = Colores.acento);
  }

  @override
  bool shouldRepaint(_PintorAnillo old) => old.parte != parte;
}

/// `.rank-row`: nombre, barra segmentada y monto.
class _FilaRanking extends StatelessWidget {
  final String nombre;
  final int valor;
  final int maximo;
  final VoidCallback alPulsar;
  const _FilaRanking({required this.nombre, required this.valor, required this.maximo, required this.alPulsar});

  @override
  Widget build(BuildContext context) {
    final angosto = MediaQuery.sizeOf(context).width <= 420;
    const segmentos = 6;
    final encendidos = valor > 0 ? math.max(1, (valor / maximo * segmentos).round()) : 0;
    return InkWell(
      onTap: alPulsar,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          Expanded(child: Text(nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14))),
          SizedBox(width: angosto ? 10 : 14),
          SizedBox(
            width: angosto ? 64 : 100,
            height: 6,
            child: Row(children: [
              for (var i = 0; i < segmentos; i++) ...[
                if (i > 0) const SizedBox(width: 3),
                Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: i < encendidos ? Colores.acento : Colores.superficie3,
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: i < encendidos ? const [BoxShadow(color: Color(0x80B6A8FF), blurRadius: 6)] : null,
                    ),
                  ),
                ),
              ],
            ]),
          ),
          SizedBox(width: angosto ? 10 : 14),
          Text(formatoSoles(valor), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w300)),
        ]),
      ),
    );
  }
}
