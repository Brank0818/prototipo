import 'dart:math' as math;

import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'detalle_cliente.dart';

/// Panel de resumen, como `js/views/summary.js`: totales, balones pendientes, semana y mayores deudas.
class PantallaResumen extends StatelessWidget {
  const PantallaResumen({super.key});

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final r = calcularResumen(e.clientes);
    final top = r.ranking.where((x) => x.situacion.saldo.dinero > 0).take(5).toList();
    final maximo = top.isEmpty ? 1 : top.first.situacion.saldo.dinero;

    final estadisticas = Tarjeta(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Seccion('Estadísticas'),
        // `.money-card`
        FondoHeroe(
          suave: true,
          radio: Radios.lg,
          borde: const Color(0x2EB6A8FF),
          relleno: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icono(Ic.cash, tamano: 17, color: Colores.acento),
              SizedBox(width: 8),
              Flexible(child: Text('Deuda total de dinero', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: Colores.texto2))),
            ]),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(formatoSoles(r.totales.dinero), style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w300, height: 1.1, letterSpacing: -0.8)),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: _Kpi('${r.deudores}', 'Clientes con deuda')),
            const SizedBox(width: 10),
            Expanded(child: _Kpi('${r.deudasActivas}', 'Deudas activas')),
            const SizedBox(width: 10),
            Expanded(child: _Kpi('${r.clientesActivos}', 'Clientes activos')),
          ]),
        ),
        const SubTitulo('Balones pendientes'),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (i, b) in balones.indexed) ...[
            if (i > 0) const SizedBox(width: 10),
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

    final semana = Tarjeta(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Seccion('Movimientos de dinero'),
        _Semana(r.semana),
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
                  Expanded(child: Column(children: [semana, mayores])),
                ])
              : Column(children: [estadisticas, semana, mayores]),
        ),
      ],
    );
  }
}

/// `.kpi`: etiqueta arriba y cifra grande y fina abajo.
class _Kpi extends StatelessWidget {
  final String valor;
  final String etiqueta;
  const _Kpi(this.valor, this.etiqueta);

  @override
  Widget build(BuildContext context) {
    final angosto = MediaQuery.sizeOf(context).width <= 360;
    return Container(
      padding: angosto ? const EdgeInsets.symmetric(horizontal: 10, vertical: 12) : const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colores.superficie2, borderRadius: BorderRadius.circular(Radios.md), border: Border.all(color: Colores.linea)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(etiqueta, style: const TextStyle(fontSize: 12, height: 1.25, color: Colores.apagado)),
        const SizedBox(height: 8),
        FittedBox(fit: BoxFit.scaleDown, child: Text(valor, style: TextStyle(fontSize: angosto ? 24 : 30, fontWeight: FontWeight.w300, height: 1))),
      ]),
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
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
        decoration: BoxDecoration(color: Colores.superficie2, borderRadius: BorderRadius.circular(Radios.md), border: Border.all(color: Colores.linea)),
        child: Column(children: [
          Text(etiqueta, style: const TextStyle(fontSize: 12.5, color: Colores.texto2)),
          const SizedBox(height: 10),
          LayoutBuilder(builder: (context, k) {
            final lado = math.min(78.0, k.maxWidth);
            return SizedBox(
              width: lado,
              height: lado,
              child: CustomPaint(
                painter: _PintorAnillo(parte),
                child: Center(child: Text('$total', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w300, height: 1))),
              ),
            );
          }),
          const SizedBox(height: 10),
          Text(pie, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, color: Colores.apagado)),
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

/// `.chart-card`: deuda (línea lavanda luminosa) y pagos (línea punteada) de los últimos 7 días.
class _Semana extends StatelessWidget {
  final List<DiaResumen> dias;
  const _Semana(this.dias);

  @override
  Widget build(BuildContext context) {
    final deuda = dias.fold(0, (s, d) => s + d.deuda);
    final pagos = dias.fold(0, (s, d) => s + d.pagos);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(gradient: Colores.tarjeta, borderRadius: BorderRadius.circular(Radios.lg), border: Border.all(color: Colores.linea)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 14, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Container(
            height: 32,
            padding: const EdgeInsets.only(left: 12, right: 10),
            decoration: BoxDecoration(color: Colores.superficie, borderRadius: BorderRadius.circular(9), border: Border.all(color: Colores.linea2)),
            child: const Row(mainAxisSize: MainAxisSize.min, children: [
              Text('Semana', style: TextStyle(fontSize: 12.5)),
              SizedBox(width: 6),
              Icono(Ic.chevronDown, tamano: 14),
            ]),
          ),
          const _Leyenda('Deuda'),
          const _Leyenda('Pagos', punteada: true),
        ]),
        const SizedBox(height: 14),
        SizedBox(height: 130, child: CustomPaint(painter: _Grafico(dias))),
        const SizedBox(height: 8),
        Row(children: [
          for (final d in dias) Expanded(child: Text(d.etiqueta, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10.5, color: Colores.apagado))),
        ]),
        const SizedBox(height: 14),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: _Total('Deuda registrada', formatoSoles(deuda), Colores.verde)),
            const SizedBox(width: 10),
            Expanded(child: _Total('Pagos recibidos', formatoSoles(pagos), Colores.rojo)),
          ]),
        ),
      ]),
    );
  }
}

class _Leyenda extends StatelessWidget {
  final String texto;
  final bool punteada;
  const _Leyenda(this.texto, {this.punteada = false});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: 18, height: 2, child: CustomPaint(painter: _TrazoLeyenda(punteada))),
        const SizedBox(width: 6),
        Text(texto, style: const TextStyle(fontSize: 11.5, color: Colores.texto2)),
      ]);
}

class _TrazoLeyenda extends CustomPainter {
  final bool punteada;
  _TrazoLeyenda(this.punteada);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = punteada ? Colores.apagado : Colores.acento
      ..strokeWidth = 2;
    if (!punteada) {
      canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), p);
      return;
    }
    for (var x = 1.0; x < size.width; x += 4) {
      canvas.drawCircle(Offset(x, size.height / 2), 1, p);
    }
  }

  @override
  bool shouldRepaint(_TrazoLeyenda old) => false;
}

class _Total extends StatelessWidget {
  final String etiqueta;
  final String valor;
  final Color color;
  const _Total(this.etiqueta, this.valor, this.color);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: Colores.superficie, borderRadius: BorderRadius.circular(Radios.md), border: Border.all(color: Colores.linea)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(etiqueta, style: const TextStyle(fontSize: 11.5, color: Colores.apagado)),
          const SizedBox(height: 2),
          FittedBox(fit: BoxFit.scaleDown, child: Text(valor, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w300, color: color))),
        ]),
      );
}

/// Gráfico de la web (viewBox 320 × 120 estirado a 130 px de alto): cada punto en el centro de su columna.
class _Grafico extends CustomPainter {
  final List<DiaResumen> dias;
  _Grafico(this.dias);

  @override
  void paint(Canvas canvas, Size size) {
    if (dias.isEmpty) return;
    const alto = 120.0, arriba = 14.0, abajo = 98.0;
    final sy = size.height / alto;
    final columna = size.width / dias.length;
    final maximo = math.max(1, dias.fold<int>(0, (m, d) => math.max(m, math.max(d.deuda, d.pagos))));
    double x(int i) => columna / 2 + i * columna;
    double y(int v) => (abajo - (v / maximo) * (abajo - arriba)) * sy;

    Path linea(int Function(DiaResumen) valor) {
      final p = Path();
      for (var i = 0; i < dias.length; i++) {
        i == 0 ? p.moveTo(x(i), y(valor(dias[i]))) : p.lineTo(x(i), y(valor(dias[i])));
      }
      return p;
    }

    void punteado(Path ruta, Paint p, double trazo, double hueco) {
      for (final m in ruta.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += trazo + hueco) {
          canvas.drawPath(m.extractPath(d, math.min(d + trazo, m.length)), p);
        }
      }
    }

    // Línea base punteada.
    punteado(
        Path()
          ..moveTo(x(0), abajo * sy)
          ..lineTo(x(dias.length - 1), abajo * sy),
        Paint()
          ..color = Colores.linea2
          ..strokeWidth = 1
          ..style = PaintingStyle.stroke,
        3,
        4);

    // Pagos: punteada gris.
    punteado(
        linea((d) => d.pagos),
        Paint()
          ..color = Colores.apagado
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke,
        0.1,
        6.9);

    // Deuda: lavanda con resplandor.
    final deuda = linea((d) => d.deuda);
    final trazo = Paint()
      ..color = Colores.acento
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    canvas.drawPath(deuda, Paint.from(trazo)
      ..color = const Color(0xB3B6A8FF)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    canvas.drawPath(deuda, trazo);
    for (var i = 0; i < dias.length; i++) {
      final c = Offset(x(i), y(dias[i].deuda));
      canvas.drawCircle(c, 2.8, Paint()..color = i == dias.length - 1 ? Colores.acento : Colores.fondo);
      canvas.drawCircle(
          c,
          2.8,
          Paint()
            ..color = Colores.acento
            ..strokeWidth = 1.8
            ..style = PaintingStyle.stroke);
    }
  }

  @override
  bool shouldRepaint(covariant _Grafico old) => true;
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
