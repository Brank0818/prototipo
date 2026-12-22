/// Panel de resumen: totales, balones pendientes, semana y mayores deudas.
library;

import 'catalogos.dart';
import 'formato.dart';
import 'modelos.dart';
import 'reglas.dart';

class DiaResumen {
  final DateTime dia;
  final String etiqueta;
  int deuda = 0;
  int pagos = 0;
  DiaResumen(this.dia, this.etiqueta);
}

class Resumen {
  final Saldo totales;

  /// Clientes que deben balones de cada tipo.
  final Map<String, int> deudoresPorBalon;
  final int deudores;
  final int deudasActivas;
  final int clientes;
  final int clientesActivos;

  /// Clientes con deuda, de mayor a menor deuda de dinero.
  final List<ClienteListado> ranking;

  /// Últimos 7 días: deuda registrada y pagos recibidos (dinero).
  final List<DiaResumen> semana;

  const Resumen(this.totales, this.deudoresPorBalon, this.deudores, this.deudasActivas, this.clientes, this.clientesActivos, this.ranking, this.semana);
}

Resumen calcularResumen(List<Cliente> todos, [DateTime? ahora]) {
  final totales = Saldo();
  final porBalon = {for (final id in idsBalones) id: 0};
  var deudores = 0;
  var activas = 0;
  final ranking = <ClienteListado>[];

  for (final c in todos) {
    final s = situacion(c);
    if (s.activo != null) activas++;
    if (!s.conDeuda) continue;
    deudores++;
    totales.dinero += s.saldo.dinero;
    for (final id in idsBalones) {
      totales.balones[id] = totales.balones[id]! + s.saldo.balones[id]!;
      if (s.saldo.balones[id]! > 0) porBalon[id] = porBalon[id]! + 1;
    }
    ranking.add(ClienteListado(c, s));
  }
  ranking.sort((a, b) {
    final d = b.situacion.saldo.dinero - a.situacion.saldo.dinero;
    return d != 0 ? d : b.situacion.saldo.totalBalones - a.situacion.saldo.totalBalones;
  });

  final hoy = (ahora ?? DateTime.now()).toLocal();
  final semana = <DiaResumen>[
    for (var i = 6; i >= 0; i--)
      () {
        final d = DateTime(hoy.year, hoy.month, hoy.day - i);
        return DiaResumen(d, diasCortos[d.weekday - 1]);
      }(),
  ];
  final indice = {for (var i = 0; i < semana.length; i++) claveDia(semana[i].dia): i};
  for (final c in todos) {
    for (final k in c.contratos) {
      for (final m in k.movimientos) {
        final i = indice[claveDia(m.fecha)];
        if (i == null) continue;
        for (final d in m.detalles) {
          if (d.concepto == deudaDinero) semana[i].deuda += d.monto!;
          if (d.concepto == pagoDinero) semana[i].pagos += d.monto!;
        }
      }
    }
  }

  return Resumen(totales, porBalon, deudores, activas, todos.length, todos.where((c) => c.activo).length, ranking, semana);
}

/* ======================= Reporte de clientes con deuda ======================= */

/// Una fila del reporte: lo que debe el cliente en su deuda activa y quién hizo el último movimiento.
class FilaReporte {
  final Cliente cliente;
  final Saldo saldo;

  /// Base del tiempo de deuda (el último movimiento del cliente, igual que en la lista).
  final DateTime? ultimoMovimientoEn;
  final String responsable;
  const FilaReporte(this.cliente, this.saldo, this.ultimoMovimientoEn, this.responsable);
}

class ReporteDeudas {
  final List<FilaReporte> filas;

  /// Suma de todas las filas: dinero y balones por tipo.
  final Saldo total;
  const ReporteDeudas(this.filas, this.total);

  int get clientes => filas.length;
}

/// Clientes con deuda pendiente (dinero o balones), por tiempo de deuda (el que lleva más
/// tiempo sin movimientos primero, como la lista de clientes), y los totales.
ReporteDeudas reporteDeudas(List<Cliente> todos) {
  final total = Saldo();
  final filas = <FilaReporte>[];
  for (final c in todos) {
    final s = situacion(c);
    if (!s.conDeuda) continue;
    total.dinero += s.saldo.dinero;
    for (final id in idsBalones) {
      total.balones[id] = total.balones[id]! + s.saldo.balones[id]!;
    }
    filas.add(FilaReporte(c, s.saldo, s.ultimoMovimientoEn, ultimoMovimiento(c)?.responsable ?? ''));
  }
  filas.sort((a, b) {
    final porTiempo = a.ultimoMovimientoEn!.compareTo(b.ultimoMovimientoEn!);
    return porTiempo != 0 ? porTiempo : compararNombres(a.cliente.nombre, b.cliente.nombre);
  });
  return ReporteDeudas(filas, total);
}
