import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:glp_dominio/glp_dominio.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';

import 'bd.dart';
import 'config.dart';
import 'errores.dart';

/// Usuario autenticado en una solicitud.
class Actor implements ActorAuditoria {
  @override
  final String id;
  @override
  final String usuario;
  @override
  final String nombre;
  final String rol;
  final String sesionId;
  const Actor(this.id, this.usuario, this.nombre, this.rol, this.sesionId);

  bool get esAdmin => rol == rolAdmin;
  Usuario get perfil => Usuario(id: id, usuario: usuario, nombre: nombre, rol: rol);

  void exigirAdmin() {
    if (!esAdmin) throw const ErrorApi.prohibido('Solo un administrador puede hacer esto.');
  }
}

extension ActorDeSolicitud on Request {
  Actor get actor => context['glp.actor'] as Actor;
}

List<int> _hash(String token) => sha256.convert(utf8.encode(token)).bytes;

String _nuevoToken() {
  final r = Random.secure();
  return base64Url.encode(List<int>.generate(32, (_) => r.nextInt(256))).replaceAll('=', '');
}

/// Inicio y cierre de sesión con tokens opacos guardados (hasheados) en la tabla sesiones.
class Sesiones {
  final BaseDatos bd;
  final Config config;
  Sesiones(this.bd, this.config);

  /// Intentos fallidos por usuario: tras 5 seguidos se bloquea 5 minutos.
  final _fallos = <String, ({int veces, DateTime hasta})>{};

  Future<({String token, Usuario usuario})> iniciar(String usuario, String clave, String dispositivo) async {
    final nombreUsuario = usuario.trim().toLowerCase();
    final bloqueo = _fallos[nombreUsuario];
    if (bloqueo != null && bloqueo.veces >= 5 && bloqueo.hasta.isAfter(DateTime.now())) {
      throw const ErrorApi(429, 'Demasiados intentos fallidos. Espera 5 minutos e inténtalo de nuevo.');
    }

    final filas = await bd.pool.execute(
      Sql.named('select id, usuario, nombre, rol, activo, clave_hash = crypt(@clave, clave_hash) as ok from usuarios where usuario = @u and eliminado_en is null'),
      parameters: {'u': nombreUsuario, 'clave': clave},
    );
    if (filas.isEmpty || filas.first.toColumnMap()['ok'] != true) {
      final previo = _fallos[nombreUsuario];
      _fallos[nombreUsuario] = (veces: (previo?.veces ?? 0) + 1, hasta: DateTime.now().add(const Duration(minutes: 5)));
      throw const ErrorApi(401, 'Usuario o contraseña incorrectos.');
    }
    final f = filas.first.toColumnMap();
    if (f['activo'] != true) throw const ErrorApi(403, 'Tu usuario está desactivado. Habla con un administrador.');
    _fallos.remove(nombreUsuario);

    final perfil = Usuario(id: f['id'] as String, usuario: f['usuario'] as String, nombre: f['nombre'] as String, rol: f['rol'] as String);
    final token = _nuevoToken();
    final disp = dispositivo.trim().isEmpty ? 'Dispositivo sin nombre' : dispositivo.trim();
    await bd.pool.runTx((tx) async {
      final r = await tx.execute(
        Sql.named('insert into sesiones (usuario_id, token_hash, dispositivo, expira_en) '
            "values (@u:uuid, @h:bytea, @d, now() + make_interval(days => @dias:int4)) returning id"),
        parameters: {'u': perfil.id, 'h': _hash(token), 'd': disp, 'dias': config.diasSesion},
      );
      final actor = Actor(perfil.id, perfil.usuario, perfil.nombre, perfil.rol, r.first[0] as String);
      await auditar(tx, tipo: 'sesion', accion: 'Inicio de sesión', descripcion: '@${perfil.usuario} · $disp', usuario: actor);
      await notificar(tx,
          usuarios: [perfil.id],
          tipo: 'usuario',
          titulo: 'Nuevo inicio de sesión',
          mensaje: 'Se inició sesión con tu usuario en «$disp». Si no fuiste tú, pide a un administrador que cierre tus sesiones.');
    });
    return (token: token, usuario: perfil);
  }

  Future<void> cerrar(Actor actor) async {
    await bd.pool.runTx((tx) async {
      await tx.execute(Sql.named('update sesiones set cerrada_en = now(), fcm_token = null where id = @id:uuid and cerrada_en is null'),
          parameters: {'id': actor.sesionId});
      await auditar(tx, tipo: 'sesion', accion: 'Cierre de sesión', descripcion: '@${actor.usuario}', usuario: actor);
    });
  }

  /// Guarda el token FCM del celular de esta sesión (vacío: deja de recibir push).
  /// Un mismo celular solo queda en su sesión más reciente.
  Future<void> registrarPush(Actor actor, String token) async {
    final t = token.trim();
    await bd.pool.runTx((tx) async {
      if (t.isNotEmpty) {
        await tx.execute(Sql.named('update sesiones set fcm_token = null where fcm_token = @t and id <> @s:uuid'), parameters: {'t': t, 's': actor.sesionId});
      }
      await tx.execute(Sql.named('update sesiones set fcm_token = @t where id = @s:uuid'), parameters: {'t': t.isEmpty ? null : t, 's': actor.sesionId});
    });
  }

  /// Usuario de un token válido (sesión abierta, sin expirar y usuario activo), o null.
  Future<Actor?> validar(String token) async {
    final filas = await bd.pool.execute(
      Sql.named('update sesiones s set ultimo_uso = now(), '
          'expira_en = greatest(s.expira_en, now() + make_interval(days => @dias:int4)) '
          'from usuarios u where s.token_hash = @h:bytea and s.usuario_id = u.id and s.cerrada_en is null '
          'and s.expira_en > now() and u.activo returning s.id, u.id, u.usuario, u.nombre, u.rol'),
      parameters: {'h': _hash(token), 'dias': config.diasSesion},
    );
    if (filas.isEmpty) return null;
    final f = filas.first;
    return Actor(f[1] as String, f[2] as String, f[3] as String, f[4] as String, f[0] as String);
  }

  /// Middleware: exige `Authorization: Bearer <token>` salvo en las rutas públicas.
  Middleware middleware({required Set<String> publicas}) => (Handler interno) => (Request r) async {
        if (publicas.contains(r.url.path)) return interno(r);
        final cabecera = r.headers['authorization'] ?? '';
        if (!cabecera.startsWith('Bearer ')) return const ErrorApi.noAutenticado('Inicia sesión para continuar.').respuesta();
        final actor = await validar(cabecera.substring(7).trim());
        if (actor == null) return const ErrorApi.noAutenticado().respuesta();
        return interno(r.change(context: {'glp.actor': actor}));
      };
}
