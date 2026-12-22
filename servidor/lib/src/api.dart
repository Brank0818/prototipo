import 'package:glp_dominio/glp_dominio.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'auditoria.dart';
import 'avisos.dart';
import 'bd.dart';
import 'clientes.dart';
import 'config.dart';
import 'errores.dart';
import 'operaciones.dart';
import 'sesiones.dart';
import 'usuarios.dart';

/// Rutas de la API REST: traduce HTTP ↔ servicios. Las reglas y el SQL viven en los servicios.
///
/// Públicas: GET /salud, POST /auth/login. El resto exige `Authorization: Bearer <token>`.
/// Las operaciones que se pueden hacer sin conexión (alta de clientes y registro de
/// movimientos) solo entran por POST /sync/operaciones; las modificaciones exigen conexión.
class Api {
  final Sesiones sesiones;
  final ServicioClientes clientes;
  final ServicioUsuarios usuarios;
  final ServicioAvisos avisos;
  final ServicioAuditoria auditoria;
  final ServicioOperaciones operaciones;

  /// Recibe los servicios ya creados (en las pruebas se pueden sustituir).
  Api.con({
    required this.sesiones,
    required this.clientes,
    required this.usuarios,
    required this.avisos,
    required this.auditoria,
    required this.operaciones,
  });

  /// Crea los servicios sobre la misma base de datos.
  factory Api(BaseDatos bd, Config config) {
    final clientes = ServicioClientes(bd);
    return Api.con(
      sesiones: Sesiones(bd, config),
      clientes: clientes,
      usuarios: ServicioUsuarios(bd),
      avisos: ServicioAvisos(bd, clientes),
      auditoria: ServicioAuditoria(bd),
      operaciones: ServicioOperaciones(bd),
    );
  }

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
      return json({'cliente': (await clientes.obtener(id)).toJson()});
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
    r.delete('/clientes/<id>/movimientos/<mid>', (Request req, String id, String mid) async {
      final r = await clientes.eliminarMovimiento(req.actor, id, mid);
      return json({'cliente': r.cliente.toJson(), 'reabierta': r.reabierta, 'saldada': r.saldada, 'deuda_eliminada': r.deudaEliminada});
    });

    /* ---------- Auditoría (administradores: todo; trabajadores: movimientos y deudas) ---------- */
    r.get('/auditoria', (Request req) async {
      final q = req.url.queryParameters;
      final r = await auditoria.listar(req.actor,
          tipo: q['tipo'] ?? '',
          busqueda: q['q'] ?? '',
          antes: int.tryParse(q['antes'] ?? ''),
          limite: (int.tryParse(q['limite'] ?? '') ?? 60).clamp(1, 200));
      return json({'registros': r.registros, 'hay_mas': r.hayMas});
    });

    // Contador de la pestaña Auditoría: registros visibles de otros usuarios posteriores a [desde].
    r.get('/auditoria/nuevos', (Request req) async {
      final r = await auditoria.nuevos(req.actor, int.tryParse(req.url.queryParameters['desde'] ?? ''));
      return json({'nuevos': r.nuevos, 'ultimo': r.ultimo});
    });

    /* ---------- Operaciones rechazadas al sincronizar ---------- */
    r.get('/operaciones/revision', (Request req) async => json({'operaciones': await operaciones.paraRevision(req.actor)}));
    r.post('/operaciones/<id>/resolver', (Request req, String id) async {
      await operaciones.resolver(req.actor, id, texto(await leerJson(req), 'nota'));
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
    r.get('/usuarios', (Request req) async => json({'usuarios': await usuarios.listar(req.actor)}));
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
