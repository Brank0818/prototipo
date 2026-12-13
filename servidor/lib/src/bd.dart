import 'dart:io';

import 'package:postgres/postgres.dart';

/// Acceso a PostgreSQL: conexión, migraciones y utilidades comunes.
class BaseDatos {
  final Pool pool;
  BaseDatos(this.pool);

  factory BaseDatos.conectar(String url) => BaseDatos(Pool.withUrl(url));

  Future<void> cerrar() => pool.close();

  /// Aplica en orden los archivos .sql de [carpeta] que aún no se aplicaron.
  Future<List<String>> migrar(Directory carpeta) async {
    await pool.execute('create table if not exists esquema_migraciones (archivo text primary key, aplicada_en timestamptz not null default now())');
    final aplicadas = {for (final f in await pool.execute('select archivo from esquema_migraciones')) f[0] as String};
    final archivos = carpeta.listSync().whereType<File>().where((f) => f.path.endsWith('.sql')).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    final nuevas = <String>[];
    for (final f in archivos) {
      final nombre = f.uri.pathSegments.last;
      if (aplicadas.contains(nombre)) continue;
      await pool.runTx((tx) async {
        await tx.execute(await f.readAsString(), queryMode: QueryMode.simple);
        await tx.execute(Sql.named('insert into esquema_migraciones (archivo) values (@a)'), parameters: {'a': nombre});
      });
      nuevas.add(nombre);
    }
    return nuevas;
  }
}

/// Fila como mapa columna → valor.
Map<String, dynamic> fila(ResultRow r) => r.toColumnMap();

/// Marca que algo del cliente cambió para que los dispositivos lo vuelvan a descargar.
///
/// Debe ser lo último de la transacción: el bloqueo asegura que las versiones se
/// confirman en orden creciente, así ningún dispositivo se salta un cambio.
Future<void> marcarCambio(Session tx, String clienteId) async {
  await tx.execute('select pg_advisory_xact_lock(7281)');
  await tx.execute(Sql.named("update clientes set version = nextval('cambios_seq') where id = @id:uuid"), parameters: {'id': clienteId});
}

/// Registro de auditoría con el usuario responsable.
Future<void> auditar(
  Session tx, {
  required String tipo,
  required String accion,
  String descripcion = '',
  ActorAuditoria? usuario,
  String? clienteId,
  DateTime? fecha,
  Map<String, Object?>? datos,
}) async {
  await tx.execute(
    Sql.named('insert into auditoria (fecha, tipo, accion, descripcion, usuario_id, usuario_nombre, usuario, cliente_id, datos) '
        'values (coalesce(@fecha:timestamptz, now()), @tipo, @accion, @descripcion, @uid:uuid, @nombre, @usuario, @cliente:uuid, @datos:jsonb)'),
    parameters: {
      'datos': datos,
      'fecha': fecha,
      'tipo': tipo,
      'accion': accion,
      'descripcion': descripcion,
      'uid': usuario?.id,
      'nombre': usuario?.nombre ?? 'Sistema',
      'usuario': usuario?.usuario ?? '',
      'cliente': clienteId,
    },
  );
}

/// Datos mínimos del autor de una acción.
abstract interface class ActorAuditoria {
  String get id;
  String get nombre;
  String get usuario;
}

/// Crea una notificación para cada destinatario (sin repetir la misma [clave]).
Future<void> notificar(
  Session tx, {
  required Iterable<String> usuarios,
  required String tipo,
  required String titulo,
  String mensaje = '',
  String? clienteId,
  String? clave,
  Map<String, Object?>? datos,
}) async {
  for (final u in usuarios.toSet()) {
    await tx.execute(
      Sql.named('insert into notificaciones (usuario_id, tipo, titulo, mensaje, cliente_id, clave, datos) '
          'values (@u:uuid, @tipo, @titulo, @mensaje, @cliente:uuid, @clave, @datos:jsonb) on conflict (usuario_id, clave) do nothing'),
      parameters: {'u': u, 'tipo': tipo, 'titulo': titulo, 'mensaje': mensaje, 'cliente': clienteId, 'clave': clave, 'datos': datos},
    );
  }
}

/// Ids de los administradores activos.
Future<List<String>> administradores(Session tx) async =>
    [for (final f in await tx.execute("select id from usuarios where rol = 'admin' and activo")) f[0] as String];

/// Código de error de PostgreSQL (23505 = única, 23514 = check), o null.
String? codigoPg(Object e) => e is ServerException ? e.code : null;
