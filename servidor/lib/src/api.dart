import 'package:glp_dominio/glp_dominio.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'avisos.dart';
import 'bd.dart';
import 'clientes.dart';
import 'config.dart';
import 'errores.dart';
import 'sesiones.dart';
import 'usuarios.dart';

/// Rutas de la API REST.
///
/// Públicas: GET /salud, POST /auth/login. El resto exige `Authorization: Bearer <token>`.
/// Las operaciones que se pueden hacer sin conexión (alta de clientes y registro de
/// movimientos) solo entran por POST /sync/operaciones; las modificaciones exigen conexión.
class Api {
  final BaseDatos bd;
  final Config config;
  final Sesiones sesiones;
  final ServicioClientes clientes;
  final ServicioUsuarios usuarios;
  final ServicioAvisos avisos;

  Api(this.bd, this.config)
      : sesiones = Sesiones(bd, config),
        clientes = ServicioClientes(bd),
        usuarios = ServicioUsuarios(bd),
        avisos = ServicioAvisos(bd, ServicioClientes(bd));

  Handler get handler {
    final r = Router(notFoundHandler: (_) => const ErrorApi.noEncontrado('Ruta no encontrada.').respuesta());

    r.get('/salud', (Request _) => json({'ok': true, 'hora': DateTime.now().toUtc().toIso8601String()}));

    /* ---------- Sesión ---------- */
    r.post('/auth/login', (Request req) async {
      final j = await leerJson(req);
      final s = await sesiones.iniciar(texto(j, 'usuario'), texto(j, 'clave'), texto(j, 'dispositivo'));
      return json({'token': s.token, 'usuario': s.usuario.toJson()});
    });
    r.post('/auth/logout', (Request req) async {
      await sesiones.cerrar(req.actor);
      return json({'ok': true});
    });
    // Token de Firebase Cloud Messaging del celular de esta sesión.
    r.post('/auth/push', (Request req) async {
      await sesiones.registrarPush(req.actor, texto(await leerJson(req), 'token'));
      return json({'ok': true});
    });
    r.get('/auth/yo', (Request req) => json({'usuario': req.actor.perfil.toJson()}));
    r.post('/auth/clave', (Request req) async {
      final j = await leerJson(req);
      await usuarios.cambiarClavePropia(req.actor, texto(j, 'actual'), texto(j, 'nueva'));
      return json({'ok': true});
    });

    /* ---------- Sincronización ---------- */
    r.get('/sync', (Request req) async {
      final desde = int.tryParse(req.url.queryParameters['desde'] ?? '') ?? 0;
      final limite = (int.tryParse(req.url.queryParameters['limite'] ?? '') ?? 200).clamp(1, 500);
      final c = await clientes.cambiosDesde(desde, limite);
      return json({
        'cursor': c.cursor,
        'hay_mas': c.hayMas,
        'hora_servidor': DateTime.now().toUtc().toIso8601String(),
        'clientes': [for (final x in c.clientes) x.toJson()],
        'eliminados': c.eliminados,
      });
    });
    r.post('/sync/operaciones', (Request req) async {
      final j = await leerJson(req);
      final ops = j['operaciones'];
      if (ops is! List || ops.length > 100) throw const ErrorApi.solicitud('Envía entre 1 y 100 operaciones.');
      final resultados = <Map<String, Object?>>[];
      // En orden: un movimiento puede depender del cliente creado antes en la misma cola.
      for (final op in ops) {
        resultados.add(op is Map ? await clientes.procesarOperacion(req.actor, op.cast()) : {'estado': 'rechazada', 'motivo': 'Operación no válida.'});
      }
      return json({'resultados': resultados});
    });

    /* ---------- Solo con conexión ---------- */
    r.get('/clientes/<id>', (Request req, String id) async {
      final c = await bd.pool.runTx(settings: ServicioClientes.lectura, (s) => clientes.cargarUno(s, id));
      return json({'cliente': c.toJson()});
    });
    r.put('/clientes/<id>', (Request req, String id) async {
      final c = await clientes.editarCliente(req.actor, id, DatosCliente.fromJson(await leerJson(req)));
      return json({'cliente': c.toJson()});
    });
    r.post('/clientes/<id>/estado', (Request req, String id) async {
      final c = await clientes.cambiarEstado(req.actor, id, texto(await leerJson(req), 'estado'));
      return json({'cliente': c.toJson()});
    });
    r.delete('/clientes/<id>', (Request req, String id) async {
      await clientes.eliminarCliente(req.actor, id, texto(await leerJson(req), 'nombre'));
      return json({'ok': true});
    });
    r.delete('/clientes/<id>/contratos/<kid>', (Request req, String id, String kid) async {
      final c = await clientes.eliminarContrato(req.actor, id, kid);
      return json({'cliente': c.toJson()});
    });
    r.put('/clientes/<id>/movimientos/<mid>', (Request req, String id, String mid) async {
      final j = await leerJson(req);
      final detalles = detallesDesdeJson(j['detalles']);
      if (detalles == null) throw const ErrorApi.solicitud('Conceptos con formato no válido.');
      final r = await clientes.editarMovimiento(req.actor, id, mid, detalles, texto(j, 'notas'));
      return json({'cliente': r.cliente.toJson(), 'reabierta': r.reabierta, 'saldada': r.saldada});
    });

    /* ---------- Auditoría (administradores: todo; trabajadores: movimientos y deudas) ---------- */
    r.get('/auditoria', (Request req) async {
      final q = req.url.queryParameters;
      final tipo = q['tipo'] ?? '';
      final busqueda = (q['q'] ?? '').trim();
      final antes = int.tryParse(q['antes'] ?? '');
      final limite = (int.tryParse(q['limite'] ?? '') ?? 60).clamp(1, 200);
      final filas = await bd.pool.execute(
        Sql.named('select id, fecha, tipo, accion, descripcion, usuario_nombre, usuario, cliente_id, datos from auditoria '
            "where (@tipo = '' or tipo = @tipo) and (@antes:int8 is null or id < @antes:int8) "
            "and (@admin:boolean or tipo in ('movimiento', 'contrato')) "
            "and (@q = '' or (accion || ' ' || descripcion || ' ' || usuario_nombre) ilike '%' || @q || '%') "
            'order by id desc limit @l:int4'),
        parameters: {'admin': req.actor.esAdmin, 'tipo': tipo, 'antes': antes, 'q': busqueda.replaceAll(RegExp(r'[%_\\]'), ''), 'l': limite + 1},
      );
      final lista = [
        for (final r in filas.take(limite))
          () {
            final f = r.toColumnMap();
            return {...f, 'fecha': (f['fecha'] as DateTime).toIso8601String()};
          }(),
      ];
      return json({'registros': lista, 'hay_mas': filas.length > limite});
    });

    // Contador de la pestaña Auditoría: registros visibles de otros usuarios posteriores a [desde].
    r.get('/auditoria/nuevos', (Request req) async {
      final desde = int.tryParse(req.url.queryParameters['desde'] ?? '');
      final f = (await bd.pool.execute(
        Sql.named('select count(*) filter (where @d:int8 is not null and id > @d:int8 and usuario_id is distinct from @u:uuid) as nuevos, '
            'coalesce(max(id), 0) as ultimo from auditoria '
            "where (@admin:boolean or tipo in ('movimiento', 'contrato'))"),
        parameters: {'d': desde, 'u': req.actor.id, 'admin': req.actor.esAdmin},
      ))
          .first
          .toColumnMap();
      return json({'nuevos': f['nuevos'], 'ultimo': f['ultimo']});
    });

    /* ---------- Operaciones rechazadas al sincronizar ---------- */
    r.get('/operaciones/revision', (Request req) async {
      final actor = req.actor;
      final filas = await bd.pool.execute(
        Sql.named('select o.id, o.tipo, o.cliente_id, o.datos, o.fecha_dispositivo, o.recibida_en, o.estado, o.motivo, o.aviso, '
            'o.resuelta_en, o.nota_resolucion, u.nombre as usuario_nombre, c.nombre as cliente_nombre, r.nombre as resuelta_por '
            'from operaciones o join usuarios u on u.id = o.usuario_id left join clientes c on c.id = o.cliente_id '
            'left join usuarios r on r.id = o.resuelta_por '
            "where (o.estado = 'rechazada' or o.aviso is not null) and (@admin:boolean or o.usuario_id = @u:uuid) "
            'order by (o.resuelta_en is null) desc, o.recibida_en desc limit 200'),
        parameters: {'admin': actor.esAdmin, 'u': actor.id},
      );
      return json({
        'operaciones': [
          for (final r in filas)
            () {
              final f = r.toColumnMap();
              String? iso(Object? d) => (d as DateTime?)?.toIso8601String();
              return {
                ...f,
                'fecha_dispositivo': iso(f['fecha_dispositivo']),
                'recibida_en': iso(f['recibida_en']),
                'resuelta_en': iso(f['resuelta_en']),
              };
            }(),
        ],
      });
    });
    r.post('/operaciones/<id>/resolver', (Request req, String id) async {
      req.actor.exigirAdmin();
      if (!esUuid(id)) throw const ErrorApi.noEncontrado('La operación no existe.');
      final nota = texto(await leerJson(req), 'nota').trim();
      await bd.pool.runTx((tx) async {
        final r = await tx.execute(
          Sql.named('update operaciones set resuelta_en = now(), resuelta_por = @u:uuid, nota_resolucion = @n '
              'where id = @id:uuid and resuelta_en is null returning tipo, cliente_id'),
          parameters: {'u': req.actor.id, 'n': nota, 'id': id},
        );
        if (r.isEmpty) throw const ErrorApi.noEncontrado('La operación no existe o ya estaba revisada.');
        await auditar(tx,
            tipo: 'sincronizacion',
            accion: 'Operación revisada',
            descripcion: nota.isEmpty ? 'Marcada como revisada' : nota,
            usuario: req.actor);
      });
      return json({'ok': true});
    });

    /* ---------- Notificaciones ---------- */
    r.get('/notificaciones', (Request req) async => json(await avisos.listar(req.actor)));
    r.post('/notificaciones/leidas', (Request req) async {
      final j = await leerJson(req);
      final ids = j['ids'] is List ? [for (final x in j['ids'] as List) if (x is int) x] : null;
      await avisos.marcarLeidas(req.actor, ids);
      return json({'ok': true});
    });

    /* ---------- Usuarios (solo administradores) ---------- */
    r.get('/usuarios', (Request req) async {
      req.actor.exigirAdmin();
      return json({'usuarios': await usuarios.listar()});
    });
    r.post('/usuarios', (Request req) async {
      final u = await usuarios.crear(req.actor, await leerJson(req));
      return json({'usuario': u.toJson()}, estado: 201);
    });
    r.put('/usuarios/<id>', (Request req, String id) async {
      if (!esUuid(id)) throw const ErrorApi.noEncontrado('El usuario no existe.');
      await usuarios.actualizar(req.actor, id, await leerJson(req));
      return json({'ok': true});
    });
    r.delete('/usuarios/<id>', (Request req, String id) async {
      if (!esUuid(id)) throw const ErrorApi.noEncontrado('El usuario no existe.');
      await usuarios.eliminar(req.actor, id);
      return json({'ok': true});
    });

    return const Pipeline()
        .addMiddleware(_errores)
        .addMiddleware(sesiones.middleware(publicas: {'salud', 'auth/login'}))
        .addHandler(r.call);
  }

  /// Convierte las excepciones en respuestas JSON con el mensaje para la app.
  static Handler _errores(Handler interno) => (Request req) async {
        try {
          return await interno(req);
        } on ErrorApi catch (e) {
          return e.respuesta();
        } catch (e, st) {
          print('Error en ${req.method} /${req.url}: $e\n$st');
          return const ErrorApi(500, 'Error interno del servidor. Inténtalo de nuevo.').respuesta();
        }
      };
}
