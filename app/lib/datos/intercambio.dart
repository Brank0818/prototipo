import 'almacen.dart';
import 'api.dart';

/// Intercambio de datos con el servidor: envía la cola y descarga los clientes que cambiaron.
/// Lanza [SinConexion] o [ErrorServidor]; quien lo usa decide qué hacer con ellos.
class Intercambio {
  final Almacen almacen;
  const Intercambio(this.almacen);

  /// Hasta 100 operaciones por petición acepta el servidor.
  static const _lote = 50;

  /// Envía [operaciones] en el orden en que se registraron. Las rechazadas quedan marcadas en el
  /// almacén con su motivo; devuelve los ids de las aplicadas (se quitan de la cola después de
  /// descargar los cambios, para que el cliente nunca se vea sin ellas).
  Future<List<String>> enviarCola(Api api, List<Pendiente> operaciones) async {
    final aplicadas = <String>[];
    for (var i = 0; i < operaciones.length; i += _lote) {
      final lote = operaciones.sublist(i, (i + _lote).clamp(0, operaciones.length));
      final r = await api.post('/sync/operaciones', {'operaciones': [for (final p in lote) p.paraServidor()]});
      for (final res in (r['resultados'] as List).cast<Map>()) {
        final id = res['id'] as String?;
        if (id == null) continue;
        if (res['estado'] == 'aplicada') {
          aplicadas.add(id);
        } else {
          await almacen.rechazarPendiente(id, res['motivo'] as String? ?? 'Rechazada por el servidor.');
        }
      }
    }
    return aplicadas;
  }

  /// Descarga, desde el último cursor guardado, los clientes que cambiaron y los eliminados.
  Future<void> descargarCambios(Api api) async {
    var cursor = int.tryParse(await almacen.leer('cursor') ?? '') ?? 0;
    while (true) {
      final r = await api.get('/sync', {'desde': '$cursor'});
      await almacen.guardarClientes([for (final c in r['clientes'] as List) (c as Map).cast<String, dynamic>()]);
      await almacen.eliminarClientes([for (final id in r['eliminados'] as List? ?? const []) id as String]);
      cursor = r['cursor'] as int;
      await almacen.escribir('cursor', '$cursor');
      if (r['hay_mas'] != true) break;
    }
  }
}
