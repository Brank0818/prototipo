import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:googleapis_auth/auth_io.dart';
import 'package:postgres/postgres.dart';

import 'bd.dart';

/// Resultado de enviar un push a un token.
enum ResultadoPush { enviado, tokenInvalido, error }

/// Envía un mensaje de datos a un celular.
abstract interface class EnvioPush {
  Future<ResultadoPush> enviar(String token, Map<String, String> datos);
}

/// Firebase Cloud Messaging (API HTTP v1) con la clave de una cuenta de servicio.
class EnvioFcm implements EnvioPush {
  final String proyecto;
  final AutoRefreshingAuthClient _cliente;
  EnvioFcm._(this.proyecto, this._cliente);

  /// [json] es el archivo de la cuenta de servicio que se descarga en la consola de Firebase.
  static Future<EnvioFcm> desdeJson(String json) async {
    final mapa = jsonDecode(json) as Map<String, dynamic>;
    final proyecto = mapa['project_id'] as String?;
    if (proyecto == null || proyecto.isEmpty) throw const FormatException('La cuenta de servicio no tiene project_id.');
    final cliente = await clientViaServiceAccount(
        ServiceAccountCredentials.fromJson(mapa), const ['https://www.googleapis.com/auth/firebase.messaging']);
    return EnvioFcm._(proyecto, cliente);
  }

  static Future<EnvioFcm> desdeArchivo(String ruta) async => desdeJson(await File(ruta).readAsString());

  @override
  Future<ResultadoPush> enviar(String token, Map<String, String> datos) async {
    try {
      final r = await _cliente.post(
        Uri.parse('https://fcm.googleapis.com/v1/projects/$proyecto/messages:send'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({
          'message': {
            'token': token,
            // Solo datos: la app arma y muestra la notificación (igual que al sincronizar) y evita duplicados.
            'data': datos,
            'android': {'priority': 'HIGH', 'ttl': '86400s'},
          },
        }),
      );
      if (r.statusCode == 200) return ResultadoPush.enviado;
      // Token de una app desinstalada o de otro proyecto: no se vuelve a usar.
      if (r.statusCode == 404 || r.body.contains('UNREGISTERED') || r.body.contains('SENDER_ID_MISMATCH')) return ResultadoPush.tokenInvalido;
      if (r.statusCode == 400 && r.body.contains('registration token')) return ResultadoPush.tokenInvalido;
      print('FCM respondió ${r.statusCode}: ${r.body}');
      return ResultadoPush.error;
    } catch (e) {
      print('No se pudo enviar el push: $e');
      return ResultadoPush.error;
    }
  }

  void cerrar() => _cliente.close();
}

/// Envía por push las notificaciones nuevas a los celulares con sesión abierta de cada destinatario.
///
/// Se despierta con `pg_notify('glp_push')` (lo lanza un trigger al insertar una
/// notificación, solo cuando la transacción se confirma) y revisa cada 30 s por si
/// se perdió un aviso. Si el push no llega, el celular igual la recibe al sincronizar.
class RepartidorPush {
  final BaseDatos bd;
  final EnvioPush envio;
  RepartidorPush(this.bd, this.envio);

  Connection? _escucha;
  Timer? _reloj;
  Future<void>? _enCurso;
  var _otraVez = false;

  /// Escucha el canal de PostgreSQL (necesita una conexión propia, fuera del pool).
  Future<void> iniciar(String urlBaseDatos) async {
    _escucha = await Connection.openFromUrl(urlBaseDatos);
    _escucha!.channels['glp_push'].listen((_) => procesar());
    _reloj = Timer.periodic(const Duration(seconds: 30), (_) => procesar());
    unawaited(procesar());
  }

  Future<void> detener() async {
    _reloj?.cancel();
    await _escucha?.close();
  }

  /// Envía lo pendiente. Las llamadas que llegan mientras trabaja se juntan en una vuelta más.
  Future<void> procesar() {
    if (_enCurso != null) {
      _otraVez = true;
      return _enCurso!;
    }
    return _enCurso = () async {
      try {
        do {
          _otraVez = false;
          await _vuelta();
        } while (_otraVez);
      } catch (e) {
        print('Error al enviar notificaciones push: $e');
      } finally {
        _enCurso = null;
      }
    }();
  }

  Future<void> _vuelta() async {
    while (true) {
      // Solo las recientes: una notificación vieja ya llegó (o llegará) al sincronizar.
      final filas = await bd.pool.execute(
        "select id, usuario_id, tipo, titulo, mensaje, cliente_id, datos from notificaciones "
        "where push_en is null and creada_en > now() - interval '1 day' order by id limit 50",
      );
      if (filas.isEmpty) return;
      for (final f in filas) {
        final n = f.toColumnMap();
        final tokens = await bd.pool.execute(
          Sql.named('select id, fcm_token from sesiones where usuario_id = @u:uuid and fcm_token is not null '
              'and cerrada_en is null and expira_en > now()'),
          parameters: {'u': n['usuario_id']},
        );
        final datos = <String, String>{
          'id': '${n['id']}',
          'tipo': n['tipo'] as String,
          'titulo': n['titulo'] as String,
          'mensaje': n['mensaje'] as String? ?? '',
          if (n['cliente_id'] != null) 'cliente_id': n['cliente_id'] as String,
          if (n['datos'] != null) 'datos': jsonEncode(n['datos']),
        };
        for (final t in tokens) {
          final r = await envio.enviar(t[1] as String, datos);
          if (r == ResultadoPush.tokenInvalido) {
            await bd.pool.execute(Sql.named('update sesiones set fcm_token = null where id = @s:uuid'), parameters: {'s': t[0]});
          }
        }
        // Se marca aunque falle: no se reintenta en bucle, el celular la recibe al sincronizar.
        await bd.pool.execute(Sql.named('update notificaciones set push_en = now() where id = @id:int8'), parameters: {'id': n['id']});
      }
    }
  }
}
