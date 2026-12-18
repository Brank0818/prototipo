import 'package:postgres/postgres.dart';

import 'bd.dart';
import 'sesiones.dart';

/// Consultas del historial de auditoría. Los administradores ven todo; los
/// trabajadores, solo los registros de movimientos y deudas.
class ServicioAuditoria {
  final BaseDatos bd;
  ServicioAuditoria(this.bd);

  /// Registros del más nuevo al más antiguo, filtrados por [tipo] y por texto, de [limite] en [limite].
  /// [antes] es el id del último registro de la página anterior.
  Future<({List<Map<String, Object?>> registros, bool hayMas})> listar(Actor actor,
      {String tipo = '', String busqueda = '', int? antes, int limite = 60}) async {
    final filas = await bd.pool.execute(
      Sql.named('select id, fecha, tipo, accion, descripcion, usuario_nombre, usuario, cliente_id, datos from auditoria '
          "where (@tipo = '' or tipo = @tipo) and (@antes:int8 is null or id < @antes:int8) "
          "and (@admin:boolean or tipo in ('movimiento', 'contrato')) "
          "and (@q = '' or (accion || ' ' || descripcion || ' ' || usuario_nombre) ilike '%' || @q || '%') "
          'order by id desc limit @l:int4'),
      parameters: {
        'admin': actor.esAdmin,
        'tipo': tipo,
        'antes': antes,
        'q': busqueda.trim().replaceAll(RegExp(r'[%_\\]'), ''),
        'l': limite + 1,
      },
    );
    return (
      registros: [
        for (final r in filas.take(limite))
          () {
            final f = r.toColumnMap();
            return {...f, 'fecha': (f['fecha'] as DateTime).toIso8601String()};
          }(),
      ],
      hayMas: filas.length > limite,
    );
  }

  /// Contador de la pestaña Auditoría: registros visibles de otros usuarios posteriores a [desde],
  /// y el id del más reciente (lo que la app guarda como «visto»).
  Future<({int nuevos, int ultimo})> nuevos(Actor actor, int? desde) async {
    final f = (await bd.pool.execute(
      Sql.named('select count(*) filter (where @d:int8 is not null and id > @d:int8 and usuario_id is distinct from @u:uuid) as nuevos, '
          'coalesce(max(id), 0) as ultimo from auditoria '
          "where (@admin:boolean or tipo in ('movimiento', 'contrato'))"),
      parameters: {'d': desde, 'u': actor.id, 'admin': actor.esAdmin},
    ))
        .first
        .toColumnMap();
    return (nuevos: f['nuevos'] as int, ultimo: f['ultimo'] as int);
  }
}
