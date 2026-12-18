import 'package:flutter/foundation.dart';
import 'package:glp_dominio/glp_dominio.dart';

import 'almacen.dart';
import 'api.dart';
import 'servicios.dart';

/// Título de una notificación del sistema: en las de movimientos, el nombre del cliente.
String tituloNotificacion(String tipo, String titulo, Map<String, dynamic>? datos) {
  final cliente = datos?['cliente'] as String? ?? '';
  return tipo == 'movimiento' && cliente.isNotEmpty ? cliente : titulo;
}

/// Cuerpo de una notificación. En las de movimientos: un concepto por fila y el responsable (sin ids, códigos ni fecha).
String cuerpoNotificacion(String tipo, String mensaje, Map<String, dynamic>? datos) {
  if (tipo != 'movimiento' || datos == null) return mensaje;
  final detalles = detallesDesdeJson(datos['detalles']) ?? const <Detalle>[];
  return [
    for (final d in detalles) describirDetalles([d]),
    datos['responsable'] as String? ?? '',
  ].where((x) => x.isNotEmpty).join('\n');
}

/// Descarga las notificaciones del usuario y muestra en la barra de Android las nuevas.
/// `ultima_notificada` (en el almacén) evita repetirlas; también la avanza el push en segundo plano.
class BuzonNotificaciones {
  final Almacen almacen;
  final Notificador notificador;
  const BuzonNotificaciones(this.almacen, this.notificador);

  Future<void> descargar(Api api) async {
    final r = await api.get('/notificaciones');
    final lista = [for (final n in r['notificaciones'] as List) (n as Map).cast<String, dynamic>()];
    final ultimaTexto = await almacen.leer('ultima_notificada');
    final maxId = lista.fold<int>(0, (m, n) => (n['id'] as int) > m ? n['id'] as int : m);
    if (ultimaTexto != null) {
      final ultima = int.parse(ultimaTexto);
      // Las más antiguas primero, para que la más reciente quede arriba en la barra.
      for (final n in lista.reversed) {
        if ((n['id'] as int) > ultima && n['leida_en'] == null) await _mostrar(n);
      }
    }
    // En el primer ingreso no se muestran las antiguas: solo las que lleguen después.
    if (ultimaTexto == null || maxId > int.parse(ultimaTexto)) await almacen.escribir('ultima_notificada', '$maxId');
  }

  /// Al cambiar de servidor se empieza de cero.
  Future<void> olvidar() => almacen.escribir('ultima_notificada', null);

  Future<void> _mostrar(Map<String, dynamic> n) async {
    final datos = (n['datos'] as Map?)?.cast<String, dynamic>();
    final tipo = n['tipo'] as String? ?? '';
    try {
      await notificador.mostrar(
          n['id'] as int, tituloNotificacion(tipo, n['titulo'] as String, datos), cuerpoNotificacion(tipo, n['mensaje'] as String? ?? '', datos),
          clienteId: n['cliente_id'] as String?, movimiento: tipo == 'movimiento');
    } catch (error) {
      debugPrint('No se pudo mostrar la notificación ${n['id']}: $error');
    }
  }
}
