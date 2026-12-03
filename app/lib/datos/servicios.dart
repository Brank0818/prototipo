import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Guarda el token de sesión fuera de la base de datos (almacenamiento cifrado de Android).
abstract class Credenciales {
  Future<String?> token();
  Future<void> guardar(String? token);
}

class CredencialesSeguras implements Credenciales {
  static const _clave = 'glp_token';
  final _s = const FlutterSecureStorage();
  @override
  Future<String?> token() => _s.read(key: _clave);
  @override
  Future<void> guardar(String? token) => token == null ? _s.delete(key: _clave) : _s.write(key: _clave, value: token);
}

class CredencialesMemoria implements Credenciales {
  String? valor;
  @override
  Future<String?> token() async => valor;
  @override
  Future<void> guardar(String? token) async => valor = token;
}

/// Notificaciones del sistema (barra de Android).
abstract class Notificador {
  Future<void> preparar();
  Future<void> mostrar(int id, String titulo, String cuerpo);
}

class NotificadorAndroid implements Notificador {
  final _plugin = FlutterLocalNotificationsPlugin();
  var _listo = false;

  @override
  Future<void> preparar() async {
    if (_listo) return;
    await _plugin.initialize(settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
    await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
    _listo = true;
  }

  @override
  Future<void> mostrar(int id, String titulo, String cuerpo) async {
    await preparar();
    await _plugin.show(
      id: id,
      title: titulo,
      body: cuerpo,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'glp_avisos',
          'Avisos de GLP Control',
          channelDescription: 'Operaciones rechazadas, deudas sin movimientos y avisos de la cuenta',
          importance: Importance.high,
          priority: Priority.high,
          styleInformation: BigTextStyleInformation(cuerpo),
        ),
      ),
    );
  }
}

class NotificadorMemoria implements Notificador {
  final mostradas = <String>[];
  @override
  Future<void> preparar() async {}
  @override
  Future<void> mostrar(int id, String titulo, String cuerpo) async => mostradas.add(titulo);
}

Future<String> nombreDispositivo() async {
  try {
    final a = await DeviceInfoPlugin().androidInfo;
    return '${a.manufacturer} ${a.model}'.trim();
  } catch (_) {
    return 'Android';
  }
}
