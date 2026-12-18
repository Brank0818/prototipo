import 'package:postgres/postgres.dart';

import 'bd.dart';
import 'errores.dart';
import 'sesiones.dart';

/// Revisión de las operaciones que llegaron de los celulares rechazadas o con aviso.
class ServicioOperaciones {
  final BaseDatos bd;
  ServicioOperaciones(this.bd);

  /// Operaciones rechazadas o con aviso: las pendientes de revisar primero.
  /// El trabajador ve solo las suyas.
  Future<List<Map<String, Object?>>> paraRevision(Actor actor) async {
    final filas = await bd.pool.execute(
      Sql.named('select o.id, o.tipo, o.cliente_id, o.datos, o.fecha_dispositivo, o.recibida_en, o.estado, o.motivo, o.aviso, '
          'o.resuelta_en, o.nota_resolucion, u.nombre as usuario_nombre, c.nombre as cliente_nombre, r.nombre as resuelta_por '
          'from operaciones o join usuarios u on u.id = o.usuario_id left join clientes c on c.id = o.cliente_id '
          'left join usuarios r on r.id = o.resuelta_por '
          "where (o.estado = 'rechazada' or o.aviso is not null) and (@admin:boolean or o.usuario_id = @u:uuid) "
          'order by (o.resuelta_en is null) desc, o.recibida_en desc limit 200'),
      parameters: {'admin': actor.esAdmin, 'u': actor.id},
    );
    String? iso(Object? d) => (d as DateTime?)?.toIso8601String();
    return [
      for (final r in filas)
        () {
          final f = r.toColumnMap();
          return {
            ...f,
            'fecha_dispositivo': iso(f['fecha_dispositivo']),
            'recibida_en': iso(f['recibida_en']),
            'resuelta_en': iso(f['resuelta_en']),
          };
        }(),
    ];
  }

  /// Marca una operación como revisada, con una nota (solo administradores).
  Future<void> resolver(Actor actor, String id, String nota) async {
    actor.exigirAdmin();
    if (!esUuid(id)) throw const ErrorApi.noEncontrado('La operación no existe.');
    final texto = nota.trim();
    await bd.pool.runTx((tx) async {
      final r = await tx.execute(
        Sql.named('update operaciones set resuelta_en = now(), resuelta_por = @u:uuid, nota_resolucion = @n '
            'where id = @id:uuid and resuelta_en is null returning tipo, cliente_id'),
        parameters: {'u': actor.id, 'n': texto, 'id': id},
      );
      if (r.isEmpty) throw const ErrorApi.noEncontrado('La operación no existe o ya estaba revisada.');
      await auditar(tx,
          tipo: 'sincronizacion', accion: 'Operación revisada', descripcion: texto.isEmpty ? 'Marcada como revisada' : texto, usuario: actor);
    });
  }
}
