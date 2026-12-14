import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// El servidor no respondió (sin conexión, sin señal o servidor caído).
class SinConexion implements Exception {
  const SinConexion();
  @override
  String toString() => 'Sin conexión con el servidor.';
}

/// Error con mensaje del servidor, listo para mostrar.
class ErrorServidor implements Exception {
  final int estado;
  final String mensaje;
  final Map<String, String> errores;
  const ErrorServidor(this.estado, this.mensaje, [this.errores = const {}]);

  bool get sesionInvalida => estado == 401;

  @override
  String toString() => mensaje;
}

/// Cliente HTTP de la API de GLP Control.
class Api {
  String baseUrl;
  String? token;
  http.Client _http;
  final bool _clientePropio;
  final Duration espera;

  Api(this.baseUrl, {this.token, http.Client? cliente, this.espera = const Duration(seconds: 15)})
      : _http = cliente ?? http.Client(),
        _clientePropio = cliente == null;

  /// Al cambiar de red, las conexiones abiertas quedan colgadas: se cortan (las peticiones en
  /// curso fallan enseguida como [SinConexion]) y las siguientes usan conexiones nuevas.
  void reiniciarConexiones() {
    if (!_clientePropio) return;
    _http.close();
    _http = http.Client();
  }

  Uri _uri(String ruta, [Map<String, String>? query]) {
    final base = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    return Uri.parse('$base$ruta').replace(queryParameters: query == null || query.isEmpty ? null : query);
  }

  Future<Map<String, dynamic>> _enviar(String metodo, String ruta, {Object? cuerpo, Map<String, String>? query}) async {
    final req = http.Request(metodo, _uri(ruta, query));
    req.headers['accept'] = 'application/json';
    if (token != null) req.headers['authorization'] = 'Bearer $token';
    if (cuerpo != null) {
      req.headers['content-type'] = 'application/json; charset=utf-8';
      req.body = jsonEncode(cuerpo);
    }
    final http.Response r;
    try {
      r = await http.Response.fromStream(await _http.send(req).timeout(espera)).timeout(espera);
    } on SocketException {
      throw const SinConexion();
    } on TimeoutException {
      throw const SinConexion();
    } on http.ClientException {
      throw const SinConexion();
    } on HandshakeException {
      throw const SinConexion();
    }
    Map<String, dynamic> j;
    try {
      j = (jsonDecode(utf8.decode(r.bodyBytes)) as Map).cast<String, dynamic>();
    } catch (_) {
      if (r.statusCode >= 500 || r.statusCode == 404) throw const SinConexion();
      throw ErrorServidor(r.statusCode, 'Respuesta no válida del servidor.');
    }
    if (r.statusCode >= 400) {
      final errores = (j['errores'] as Map?)?.map((k, v) => MapEntry('$k', '$v')) ?? const <String, String>{};
      throw ErrorServidor(r.statusCode, j['error'] as String? ?? 'Error ${r.statusCode}.', errores);
    }
    return j;
  }

  Future<Map<String, dynamic>> get(String ruta, [Map<String, String>? query]) => _enviar('GET', ruta, query: query);
  Future<Map<String, dynamic>> post(String ruta, [Object? cuerpo]) => _enviar('POST', ruta, cuerpo: cuerpo ?? const {});
  Future<Map<String, dynamic>> put(String ruta, Object cuerpo) => _enviar('PUT', ruta, cuerpo: cuerpo);
  Future<Map<String, dynamic>> delete(String ruta, [Object? cuerpo]) => _enviar('DELETE', ruta, cuerpo: cuerpo ?? const {});
}
