import 'package:glp_dominio/glp_dominio.dart';
import 'package:postgres/postgres.dart';

import 'bd.dart';
import 'clientes.dart';
import 'sesiones.dart';

/// Notificaciones de cada usuario y avisos automáticos.
class ServicioAvisos {
  final BaseDatos bd;
  final ServicioClientes clientes;
  ServicioAvisos(this.bd, this.clientes);

  Future<Map<String, Object?>> listar(Actor actor, {int limite = 60}) async {
    final filas = await bd.pool.execute(
      Sql.named('select id, tipo, titulo, mensaje, cliente_id, creada_en, leida_en, datos from notificaciones '
          'where usuario_id = @u:uuid order by id desc limit @l:int4'),
      parameters: {'u': actor.id, 'l': limite},
    );
    final noLeidas = await bd.pool.execute(Sql.named('select count(*) from notificaciones where usuario_id = @u:uuid and leida_en is null'),
        parameters: {'u': actor.id});
    return {
      'no_leidas': noLeidas.first[0],
      'notificaciones': [
        for (final r in filas)
          () {
            final f = r.toColumnMap();
            return {
              'id': f['id'], 'tipo': f['tipo'], 'titulo': f['titulo'], 'mensaje': f['mensaje'], 'cliente_id': f['cliente_id'], //
              'creada_en': (f['creada_en'] as DateTime).toIso8601String(),
              'leida_en': (f['leida_en'] as DateTime?)?.toIso8601String(),
              'datos': f['datos'],
            };
          }(),
      ],
    };
  }

  /// Marca como leídas las notificaciones indicadas (o todas si [ids] es null).
  Future<void> marcarLeidas(Actor actor, List<int>? ids) async {
    await bd.pool.execute(
      Sql.named('update notificaciones set leida_en = now() where usuario_id = @u:uuid and leida_en is null '
          'and (@todas:boolean or id = any(@ids:_int8))'),
      parameters: {'u': actor.id, 'todas': ids == null, 'ids': ids ?? <int>[]},
    );
  }

  /// Avisa a todos los usuarios activos de las deudas sin movimientos desde hace [dias] días.
  /// Se repite solo si la deuda vuelve a quedarse quieta después de un movimiento nuevo.
  Future<int> revisarDeudasAntiguas(int dias) async {
    if (dias <= 0) return 0;
    return bd.pool.runTx((tx) async {
      final filas = await tx.execute(
        Sql.named('select k.cliente_id, k.id, greatest(k.creado_en, max(m.fecha)) as ultima from contratos k '
            "left join movimientos m on m.contrato_id = k.id where k.estado = 'activo' group by k.id "
            'having greatest(k.creado_en, max(m.fecha)) < now() - make_interval(days => @d:int4)'),
        parameters: {'d': dias},
      );
      if (filas.isEmpty) return 0;
      final usuarios = [for (final f in await tx.execute('select id from usuarios where activo')) f[0] as String];
      final lista = await clientes.cargar(tx, [for (final f in filas) f[0] as String]);
      var nuevas = 0;
      for (final c in lista) {
        final s = situacion(c);
        if (!s.conDeuda || s.activo == null) continue;
        final partes = [
          if (s.saldo.dinero != 0) formatoSoles(s.saldo.dinero),
          if (s.saldo.totalBalones != 0) plural(s.saldo.totalBalones, 'balón', 'balones'),
        ];
        final clave = 'deuda_antigua:${s.activo!.id}:${s.ultimoMovimientoEn!.millisecondsSinceEpoch}';
        final antes = await tx.execute(Sql.named('select count(*) from notificaciones where clave = @c'), parameters: {'c': clave});
        if ((antes.first[0] as int) > 0) continue;
        await notificar(tx,
            usuarios: usuarios,
            tipo: 'deuda_antigua',
            titulo: 'Deuda sin movimientos · ${c.nombre}',
            mensaje: '${s.activo!.etiqueta}: ${partes.join(' y ')}. Último movimiento hace ${antiguedad(s.ultimoMovimientoEn!)}.',
            clienteId: c.id,
            clave: clave);
        nuevas++;
      }
      return nuevas;
    });
  }
}
