import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:glp_servidor/glp_servidor.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;

/// Arranque: migraciones, administrador inicial, API y revisión periódica de deudas antiguas.
Future<void> main() async {
  final config = Config.desdeEntorno();
  final bd = BaseDatos.conectar(config.urlBaseDatos);

  final carpeta = Directory(Platform.environment['MIGRACIONES'] ?? 'migraciones');
  final nuevas = await bd.migrar(carpeta);
  if (nuevas.isNotEmpty) print('Migraciones aplicadas: ${nuevas.join(', ')}');

  final api = Api(bd, config);
  var clave = config.adminClave;
  final generada = clave == null || clave.isEmpty;
  if (generada) {
    final r = Random.secure();
    clave = List.generate(12, (_) => 'abcdefghjkmnpqrstuvwxyz23456789'[r.nextInt(31)]).join();
  }
  if (await api.usuarios.asegurarAdministrador(usuario: config.adminUsuario, clave: clave, nombre: config.adminNombre)) {
    print('Administrador inicial creado: ${config.adminUsuario}${generada ? ' / contraseña: $clave (cámbiala al entrar)' : ''}');
  }

  Future<void> revisar() async {
    try {
      final n = await api.avisos.revisarDeudasAntiguas(config.diasDeudaAntigua);
      if (n > 0) print('Notificaciones de deudas antiguas: $n');
    } catch (e) {
      print('No se pudieron revisar las deudas antiguas: $e');
    }
  }

  unawaited(revisar());
  Timer.periodic(const Duration(hours: 1), (_) => revisar());

  // Push con Firebase Cloud Messaging (opcional): sin credenciales, los celulares reciben las notificaciones al sincronizar.
  RepartidorPush? push;
  final credenciales = config.fcmCredenciales;
  if (credenciales == null) {
    print('Push desactivado: define FCM_CREDENCIALES con la ruta del JSON de la cuenta de servicio de Firebase.');
  } else if (!File(credenciales).existsSync()) {
    print('Push desactivado: no existe $credenciales.');
  } else {
    try {
      final envio = await EnvioFcm.desdeArchivo(credenciales);
      push = RepartidorPush(bd, envio);
      await push.iniciar(config.urlBaseDatos);
      print('Push con FCM activo (proyecto ${envio.proyecto}).');
    } catch (e) {
      print('Push desactivado: no se pudo usar $credenciales: $e');
    }
  }

  final handler = const Pipeline().addMiddleware(logRequests()).addHandler(api.handler);
  final server = await io.serve(handler, InternetAddress.anyIPv4, config.puerto);
  print('GLP Control escuchando en el puerto ${server.port}');

  ProcessSignal.sigterm.watch().listen((_) async {
    await server.close();
    await push?.detener();
    await bd.cerrar();
    exit(0);
  });
}
