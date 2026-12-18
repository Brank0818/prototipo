import 'dart:convert';

import 'package:shelf/shelf.dart';

/// Error de negocio o de acceso con un mensaje listo para mostrar en la app.
class ErrorApi implements Exception {
  final int estado;
  final String mensaje;

  /// Errores por campo (formularios).
  final Map<String, String>? errores;

  const ErrorApi(this.estado, this.mensaje, {this.errores});

  const ErrorApi.solicitud(String mensaje, {Map<String, String>? errores}) : this(400, mensaje, errores: errores);
  const ErrorApi.noAutenticado([String mensaje = 'Tu sesión expiró. Vuelve a iniciar sesión.']) : this(401, mensaje);
  const ErrorApi.prohibido([String mensaje = 'No tienes permiso para esta acción.']) : this(403, mensaje);
  const ErrorApi.noEncontrado(String mensaje) : this(404, mensaje);
  const ErrorApi.conflicto(String mensaje, {Map<String, String>? errores}) : this(409, mensaje, errores: errores);

  Response respuesta() => json({'error': mensaje, 'errores': ?errores}, estado: estado);

  @override
  String toString() => 'ErrorApi($estado): $mensaje';
}

Response json(Object? cuerpo, {int estado = 200}) =>
    Response(estado, body: jsonEncode(cuerpo), headers: {'content-type': 'application/json; charset=utf-8'});

/// Lee el cuerpo JSON de la solicitud como mapa.
Future<Map<String, Object?>> leerJson(Request r) async {
  final texto = await r.readAsString();
  if (texto.isEmpty) return {};
  try {
    final v = jsonDecode(texto);
    if (v is Map) return v.cast<String, Object?>();
  } on FormatException {
    // se responde abajo
  }
  throw const ErrorApi.solicitud('El cuerpo de la solicitud no es un JSON válido.');
}

String texto(Map<String, Object?> j, String clave) {
  final v = j[clave];
  return v is String ? v : '';
}

final _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

/// Id con formato UUID (los que llegan en la ruta o en el cuerpo de una petición).
bool esUuid(Object? v) => v is String && _uuid.hasMatch(v);
