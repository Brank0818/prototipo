import 'dart:async';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart' show Color;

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

/// Notificaciones del sistema (barra de Android). Tocar una que tenga cliente lo
/// anuncia en [toques] con el id del cliente (la app abre su detalle).
abstract class Notificador {
  Future<void> preparar();
  Future<void> mostrar(int id, String titulo, String cuerpo, {String? clienteId, bool movimiento = false});
  Stream<String> get toques;

  /// Cliente de la notificación que abrió la app (si se abrió así).
  Future<String?> clienteDeArranque();
}

class NotificadorAndroid implements Notificador {
  /// Pedir el permiso necesita la pantalla de la app: en el isolate del push en
  /// segundo plano no hay Activity y el plugin falla (NullPointerException) sin mostrar nada.
  final bool pedirPermiso;
  NotificadorAndroid({this.pedirPermiso = true});

  final _plugin = FlutterLocalNotificationsPlugin();
  final _toques = StreamController<String>.broadcast();
  var _listo = false;

  @override
  Stream<String> get toques => _toques.stream;

  @override
  Future<void> preparar() async {
    if (_listo) return;
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('@drawable/ic_notificacion')),
      onDidReceiveNotificationResponse: (r) {
        final id = r.payload;
        if (id != null && id.isNotEmpty) _toques.add(id);
      },
    );
    _listo = true;
    if (pedirPermiso) {
      try {
        await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
      } catch (e) {
        debugPrint('No se pudo pedir el permiso de notificaciones: $e');
      }
    }
  }

  @override
  Future<String?> clienteDeArranque() async {
    final d = await _plugin.getNotificationAppLaunchDetails();
    if (d == null || !d.didNotificationLaunchApp) return null;
    final id = d.notificationResponse?.payload;
    return id == null || id.isEmpty ? null : id;
  }

  @override
  Future<void> mostrar(int id, String titulo, String cuerpo, {String? clienteId, bool movimiento = false}) async {
    await preparar();
    // Canales con importancia alta: Android las muestra flotantes (heads-up).
    await _plugin.show(
      id: id,
      title: titulo,
      body: cuerpo,
      payload: clienteId,
      notificationDetails: NotificationDetails(
        android: movimiento
            ? AndroidNotificationDetails(
                'glp_movimientos',
                'Movimientos registrados',
                channelDescription: 'Cada movimiento que registra otro usuario',
                importance: Importance.high,
                priority: Priority.high,
                color: const Color(0xFFB6A8FF),
                styleInformation: BigTextStyleInformation(cuerpo),
              )
            : AndroidNotificationDetails(
                'glp_avisos',
                'Avisos de GLP Control',
                channelDescription: 'Operaciones rechazadas, deudas sin movimientos y avisos de la cuenta',
                importance: Importance.high,
                priority: Priority.high,
                color: const Color(0xFFB6A8FF),
                styleInformation: BigTextStyleInformation(cuerpo),
              ),
      ),
    );
  }
}

class NotificadorMemoria implements Notificador {
  final mostradas = <String>[];
  final cuerpos = <String>[];
  final _toques = StreamController<String>.broadcast();
  @override
  Stream<String> get toques => _toques.stream;

  /// Simula tocar una notificación (pruebas).
  void tocar(String clienteId) => _toques.add(clienteId);
  @override
  Future<void> preparar() async {}
  @override
  Future<String?> clienteDeArranque() async => null;
  @override
  Future<void> mostrar(int id, String titulo, String cuerpo, {String? clienteId, bool movimiento = false}) async {
    mostradas.add(titulo);
    cuerpos.add(cuerpo);
  }
}

Future<String> nombreDispositivo() async {
  try {
    final a = await DeviceInfoPlugin().androidInfo;
    return '${a.manufacturer} ${a.model}'.trim();
  } catch (_) {
    return 'Android';
  }
}
