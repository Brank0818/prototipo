import 'dart:math' as math;

import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'detalle_cliente.dart';

/// Panel con totales, balones pendientes, semana y mayores deudas.
class PantallaResumen extends StatelessWidget {
  const PantallaResumen({super.key});

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final r = calcularResumen(e.clientes);
    final top = r.ranking.where((x) => x.situacion.saldo.dinero > 0).take(5).toList();
    final maximo = top.isEmpty ? 1 : top.first.situacion.saldo.dinero;

    Widget kpi(String valor, String etiqueta) => Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                FittedBox(fit: BoxFit.scaleDown, child: Text(valor, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w300))),
                const SizedBox(height: 2),
                Text(etiqueta, style: const TextStyle(fontSize: 12, color: Colores.texto2)),
              ]),
            ),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Resumen')),
      body: Column(children: [
        const BarraSincronizacion(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: e.sincronizar,
            child: ListView(padding: const EdgeInsets.fromLTRB(12, 4, 12, 32), children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(gradient: Colores.heroe, borderRadius: BorderRadius.circular(22), border: Border.all(color: Colores.linea)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Row(children: [
                    Icon(Icons.payments_outlined, size: 18, color: Colores.texto2),
                    SizedBox(width: 6),
                    Flexible(child: Text('Deuda total de dinero', style: TextStyle(color: Colores.texto2), overflow: TextOverflow.ellipsis)),
                  ]),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(formatoSoles(r.totales.dinero), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w200)),
                  ),
                ]),
              ),
              const SizedBox(height: 8),
              Row(children: [
                kpi('${r.deudores}', 'Clientes con deuda'),
                const SizedBox(width: 8),
                kpi('${r.deudasActivas}', 'Deudas activas'),
                const SizedBox(width: 8),
                kpi('${r.clientesActivos}', 'Clientes activos'),
              ]),
              const Seccion('Balones pendientes'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Row(children: [
                    for (final b in balones)
                      Expanded(
                        child: Column(children: [
                          Text(b.etiqueta, style: const TextStyle(color: Colores.texto2, fontSize: 12)),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: 64,
                            height: 64,
                            child: Stack(alignment: Alignment.center, children: [
                              SizedBox.expand(
                                child: CircularProgressIndicator(
                                  value: r.deudores == 0 ? 0 : r.deudoresPorBalon[b.id]! / r.deudores,
                                  strokeWidth: 5,
                                  color: Colores.acento,
                                  backgroundColor: Colores.superficie3,
                                ),
                              ),
                              Text('${r.totales.balones[b.id]}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
                            ]),
                          ),
                          const SizedBox(height: 8),
                          Text(plural(r.deudoresPorBalon[b.id]!, 'cliente', 'clientes'), style: const TextStyle(color: Colores.texto2, fontSize: 12)),
                        ]),
                      ),
                  ]),
                ),
              ),
              const Seccion('Últimos 7 días'),
              _Semana(r.semana),
              Seccion('Mayores deudas', extra: top.isEmpty ? null : Contador(top.length)),
              if (top.isEmpty) const EstadoVacio(icono: Icons.verified_outlined, titulo: 'Sin deudas de dinero'),
              for (final x in top)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PantallaDetalleCliente(x.cliente.id))),
                    title: Text(x.cliente.nombre, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(value: x.situacion.saldo.dinero / maximo, minHeight: 6, color: Colores.acento, backgroundColor: Colores.superficie3),
                      ),
                    ),
                    trailing: Text(formatoSoles(x.situacion.saldo.dinero), style: const TextStyle(color: Colores.verde, fontWeight: FontWeight.w600)),
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Semana extends StatelessWidget {
  final List<DiaResumen> dias;
  const _Semana(this.dias);

  @override
  Widget build(BuildContext context) {
    final deuda = dias.fold(0, (s, d) => s + d.deuda);
    final pagos = dias.fold(0, (s, d) => s + d.pagos);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Row(children: [
            _Leyenda(Colores.acento, 'Deuda'),
            SizedBox(width: 14),
            _Leyenda(Colores.rojo, 'Pagos'),
          ]),
          const SizedBox(height: 10),
          SizedBox(height: 120, child: CustomPaint(painter: _Grafico(dias))),
          const SizedBox(height: 6),
          Row(children: [
            for (final d in dias) Expanded(child: Text(d.etiqueta, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colores.texto2))),
          ]),
          const Divider(height: 24),
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Deuda registrada', style: TextStyle(fontSize: 12, color: Colores.texto2)),
                Text(formatoSoles(deuda), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
              ]),
            ),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Pagos recibidos', style: TextStyle(fontSize: 12, color: Colores.texto2)),
                Text(formatoSoles(pagos), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
              ]),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _Leyenda extends StatelessWidget {
  final Color color;
  final String texto;
  const _Leyenda(this.color, this.texto);
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 14, height: 3, color: color),
        const SizedBox(width: 6),
        Text(texto, style: const TextStyle(fontSize: 12, color: Colores.texto2)),
      ]);
}

class _Grafico extends CustomPainter {
  final List<DiaResumen> dias;
  _Grafico(this.dias);

  @override
  void paint(Canvas canvas, Size size) {
    final maximo = math.max(1, dias.fold<int>(0, (m, d) => math.max(m, math.max(d.deuda, d.pagos))));
    final ancho = size.width / dias.length;
    Offset punto(int i, int v) => Offset(ancho * i + ancho / 2, size.height - 6 - (v / maximo) * (size.height - 16));

    canvas.drawLine(Offset(ancho / 2, size.height - 6), Offset(size.width - ancho / 2, size.height - 6), Paint()..color = Colores.linea2);
    void linea(int Function(DiaResumen) valor, Color color) {
      final path = Path();
      for (var i = 0; i < dias.length; i++) {
        final p = punto(i, valor(dias[i]));
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round);
      for (var i = 0; i < dias.length; i++) {
        canvas.drawCircle(punto(i, valor(dias[i])), 2.8, Paint()..color = color);
      }
    }

    linea((d) => d.pagos, Colores.rojo);
    linea((d) => d.deuda, Colores.acento);
  }

  @override
  bool shouldRepaint(covariant _Grafico old) => true;
}
