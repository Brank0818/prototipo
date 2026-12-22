import 'package:flutter/services.dart';

/// Ajustes de Android a los que la app no llega con plugins (canal `glp/sistema` en `MainActivity.kt`).
abstract final class Sistema {
  static const _canal = MethodChannel('glp/sistema');

  /// Si Android deja correr la app sin restricciones de batería (necesario para que la cola se envíe
  /// con la app cerrada, sobre todo en Xiaomi, Huawei u Oppo). Null si no se pudo saber (p. ej. en los tests).
  static Future<bool?> sinRestriccionBateria() async {
    try {
      return await _canal.invokeMethod<bool>('sinRestriccionBateria');
    } catch (_) {
      return null;
    }
  }

  /// Abre «Información de la app» en los ajustes del teléfono (ahí está el ahorro de batería).
  static Future<void> abrirAjustesApp() async {
    try {
      await _canal.invokeMethod<void>('abrirAjustesApp');
    } catch (_) {}
  }
}
