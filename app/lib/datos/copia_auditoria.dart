import 'dart:convert';

import 'almacen.dart';

/// Copia en el celular de los registros de auditoría ya descargados, para verlos sin conexión.
///
/// Se guarda en el almacén (`auditoria_copia`) junto con su dueño (servidor y usuario), porque lo
/// que el servidor deja ver depende de cada usuario: la copia de otro dueño no se muestra y se
/// reemplaza al guardar. Así, volver a entrar con el mismo usuario (por ejemplo, tras expirar la
/// sesión) no la pierde.
class CopiaAuditoria {
  final Almacen almacen;
  CopiaAuditoria(this.almacen);

  static const _clave = 'auditoria_copia';

  /// Cuántos registros (los más recientes) se guardan.
  static const maximo = 500;

  /// Registros guardados por [duenio], del más nuevo al más viejo.
  Future<List<Map<String, dynamic>>> leer(String duenio) async {
    final texto = await almacen.leer(_clave);
    if (texto == null) return [];
    try {
      final j = jsonDecode(texto);
      if (j is! Map || j['duenio'] != duenio) return [];
      return [for (final x in j['registros'] as List) (x as Map).cast<String, dynamic>()];
    } on FormatException {
      return [];
    } on TypeError {
      return [];
    }
  }

  /// Añade [registros] (recién llegados del servidor) a la copia de [duenio].
  Future<void> guardar(String duenio, List<Map<String, dynamic>> registros) async {
    if (registros.isEmpty) return;
    final porId = {for (final r in await leer(duenio)) r['id']: r};
    for (final r in registros) {
      porId[r['id']] = r;
    }
    final lista = porId.values.toList()..sort((a, b) => (b['id'] as num).compareTo(a['id'] as num));
    await almacen.escribir(_clave, jsonEncode({'duenio': duenio, 'registros': lista.take(maximo).toList()}));
  }

  /// Cierre de sesión: no queda nada en el celular.
  Future<void> olvidar() => almacen.escribir(_clave, null);

  /// Los registros que coinciden con el [tipo] ('' = todos) y la [busqueda], como filtra el servidor.
  static List<Map<String, dynamic>> filtrar(List<Map<String, dynamic>> registros, {String tipo = '', String busqueda = ''}) {
    final q = busqueda.trim().toLowerCase();
    return [
      for (final a in registros)
        if ((tipo.isEmpty || a['tipo'] == tipo) &&
            (q.isEmpty || '${a['accion']} ${a['descripcion']} ${a['usuario_nombre']}'.toLowerCase().contains(q)))
          a,
    ];
  }
}
