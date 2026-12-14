import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'almacen.dart';
import 'notificaciones.dart';
import 'servicios.dart';

/// Push con Firebase Cloud Messaging. El servidor envía mensajes solo de datos
/// (id, tipo, título, mensaje, cliente y datos de la notificación) y la app arma
/// y muestra la notificación igual que al sincronizar.
///
/// Sin `android/app/google-services.json` Firebase no arranca: [preparar] devuelve
/// false y la app sigue recibiendo las notificaciones al sincronizar (cada minuto).
abstract interface class Mensajeria {
  Future<bool> preparar();

  /// Token FCM de este celular (null si no hay push).
  Future<String?> token();
  Stream<String> get tokensNuevos;

  /// Mensajes que llegan con la app abierta.
  Stream<Map<String, String>> get mensajes;
}

class MensajeriaNula implements Mensajeria {
  const MensajeriaNula();
  @override
  Future<bool> preparar() async => false;
  @override
  Future<String?> token() async => null;
  @override
  Stream<String> get tokensNuevos => const Stream.empty();
  @override
  Stream<Map<String, String>> get mensajes => const Stream.empty();
}

class MensajeriaFcm implements Mensajeria {
  var _activa = false;

  @override
  Future<bool> preparar() async {
    if (_activa) return true;
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(recibirEnSegundoPlano);
      _activa = true;
    } catch (e) {
      debugPrint('Push desactivado (falta google-services.json o Firebase no arrancó): $e');
    }
    return _activa;
  }

  @override
  Future<String?> token() async {
    if (!_activa) return null;
    try {
      // Token de registro clásico: es el que acepta el campo `token` de la API HTTP v1 que usa el servidor.
      // ignore: deprecated_member_use
      return await FirebaseMessaging.instance.getToken();
    } catch (e) {
      debugPrint('No se pudo obtener el token FCM: $e');
      return null;
    }
  }

  @override
  // ignore: deprecated_member_use
  Stream<String> get tokensNuevos => _activa ? FirebaseMessaging.instance.onTokenRefresh : const Stream.empty();

  @override
  Stream<Map<String, String>> get mensajes =>
      _activa ? FirebaseMessaging.onMessage.map((m) => {for (final e in m.data.entries) e.key: '${e.value}'}) : const Stream.empty();
}

/// Push recibido con la app en segundo plano o cerrada (corre en un isolate aparte).
/// Muestra la notificación y anota su id para que la sincronización no la repita.
@pragma('vm:entry-point')
Future<void> recibirEnSegundoPlano(RemoteMessage mensaje) async {
  try {
    final d = mensaje.data;
    final id = int.tryParse('${d['id']}');
    if (id == null) return;
    final almacen = await AlmacenSqlite.abrir();
    final ultima = int.tryParse(await almacen.leer('ultima_notificada') ?? '');
    // Sin sesión iniciada todavía en este celular, o ya mostrada al sincronizar.
    if (ultima == null || id <= ultima || await almacen.leer('usuario') == null) return;
    final tipo = '${d['tipo'] ?? ''}';
    final texto = d['datos'];
    final datos = texto is String && texto.isNotEmpty ? (jsonDecode(texto) as Map).cast<String, dynamic>() : null;
    // Sin pedir permiso: aquí no hay pantalla (el permiso ya se pidió al abrir la app).
    await NotificadorAndroid(pedirPermiso: false).mostrar(
      id,
      tituloNotificacion(tipo, '${d['titulo'] ?? ''}', datos),
      cuerpoNotificacion(tipo, '${d['mensaje'] ?? ''}', datos),
      clienteId: d['cliente_id'] as String?,
      movimiento: tipo == 'movimiento',
    );
    await almacen.escribir('ultima_notificada', '$id');
  } catch (e, pila) {
    debugPrint('No se pudo mostrar el push en segundo plano: $e\n$pila');
  }
}
