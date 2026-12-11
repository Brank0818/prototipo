import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Operación registrada en el dispositivo y pendiente de enviar al servidor.
class Pendiente {
  final String id;
  final int orden;
  final String usuarioId;
  final String usuarioNombre;
  final String tipo; // 'crear_cliente' | 'registrar_movimiento'
  final String clienteId;
  final DateTime fecha;
  final Map<String, dynamic> datos;

  /// 'pendiente' | 'rechazada'
  final String estado;
  final String? motivo;

  const Pendiente({
    required this.id,
    this.orden = 0,
    required this.usuarioId,
    required this.usuarioNombre,
    required this.tipo,
    required this.clienteId,
    required this.fecha,
    required this.datos,
    this.estado = 'pendiente',
    this.motivo,
  });

  bool get rechazada => estado == 'rechazada';

  Map<String, Object?> paraServidor() => {'id': id, 'tipo': tipo, 'cliente_id': clienteId, 'fecha': fecha.toUtc().toIso8601String(), 'datos': datos};

  Map<String, Object?> fila() => {
        'id': id,
        'usuario_id': usuarioId,
        'usuario_nombre': usuarioNombre,
        'tipo': tipo,
        'cliente_id': clienteId,
        'fecha': fecha.toUtc().toIso8601String(),
        'datos': jsonEncode(datos),
        'estado': estado,
        'motivo': motivo,
      };

  factory Pendiente.desdeFila(Map<String, Object?> f) => Pendiente(
        id: f['id'] as String,
        orden: f['orden'] as int? ?? 0,
        usuarioId: f['usuario_id'] as String,
        usuarioNombre: f['usuario_nombre'] as String? ?? '',
        tipo: f['tipo'] as String,
        clienteId: f['cliente_id'] as String,
        fecha: DateTime.parse(f['fecha'] as String),
        datos: (jsonDecode(f['datos'] as String) as Map).cast<String, dynamic>(),
        estado: f['estado'] as String,
        motivo: f['motivo'] as String?,
      );
}

/// Persistencia local del dispositivo: copia de los clientes del servidor,
/// cola de operaciones sin enviar, notificaciones y preferencias.
abstract class Almacen {
  Future<Map<String, Map<String, dynamic>>> clientes();
  Future<void> guardarClientes(List<Map<String, dynamic>> clientes);

  /// Quita de la copia local los clientes que se eliminaron en el servidor.
  Future<void> eliminarClientes(Iterable<String> ids);
  Future<List<Pendiente>> pendientes();
  Future<void> agregarPendiente(Pendiente p);
  Future<void> rechazarPendiente(String id, String motivo);
  Future<void> eliminarPendientes(Iterable<String> ids);
  Future<List<Map<String, dynamic>>> notificaciones();
  Future<void> guardarNotificaciones(List<Map<String, dynamic>> lista);
  Future<String?> leer(String clave);
  Future<void> escribir(String clave, String? valor);

  /// Borra la copia local de los datos del servidor (al cambiar de servidor).
  Future<void> vaciarCopia();
}

class AlmacenSqlite implements Almacen {
  final Database _db;
  AlmacenSqlite._(this._db);

  static Future<AlmacenSqlite> abrir() async {
    final db = await openDatabase(
      p.join(await getDatabasesPath(), 'glp_control.db'),
      version: 1,
      onCreate: (db, _) async {
        await db.execute('create table meta (clave text primary key, valor text)');
        await db.execute('create table clientes (id text primary key, version integer not null, json text not null)');
        await db.execute('create table pendientes (orden integer primary key autoincrement, id text not null unique, usuario_id text not null, '
            'usuario_nombre text, tipo text not null, cliente_id text not null, fecha text not null, datos text not null, '
            "estado text not null default 'pendiente', motivo text)");
        await db.execute('create table notificaciones (id integer primary key, json text not null)');
      },
    );
    return AlmacenSqlite._(db);
  }

  @override
  Future<Map<String, Map<String, dynamic>>> clientes() async {
    final filas = await _db.query('clientes');
    return {for (final f in filas) f['id'] as String: (jsonDecode(f['json'] as String) as Map).cast<String, dynamic>()};
  }

  @override
  Future<void> guardarClientes(List<Map<String, dynamic>> clientes) async {
    final lote = _db.batch();
    for (final c in clientes) {
      lote.insert('clientes', {'id': c['id'], 'version': c['version'] ?? 0, 'json': jsonEncode(c)}, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await lote.commit(noResult: true);
  }

  @override
  Future<void> eliminarClientes(Iterable<String> ids) async {
    final lote = _db.batch();
    for (final id in ids) {
      lote.delete('clientes', where: 'id = ?', whereArgs: [id]);
    }
    await lote.commit(noResult: true);
  }

  @override
  Future<List<Pendiente>> pendientes() async => [for (final f in await _db.query('pendientes', orderBy: 'orden')) Pendiente.desdeFila(f)];

  @override
  Future<void> agregarPendiente(Pendiente p) => _db.insert('pendientes', p.fila());

  @override
  Future<void> rechazarPendiente(String id, String motivo) =>
      _db.update('pendientes', {'estado': 'rechazada', 'motivo': motivo}, where: 'id = ?', whereArgs: [id]);

  @override
  Future<void> eliminarPendientes(Iterable<String> ids) async {
    final lote = _db.batch();
    for (final id in ids) {
      lote.delete('pendientes', where: 'id = ?', whereArgs: [id]);
    }
    await lote.commit(noResult: true);
  }

  @override
  Future<List<Map<String, dynamic>>> notificaciones() async =>
      [for (final f in await _db.query('notificaciones', orderBy: 'id desc')) (jsonDecode(f['json'] as String) as Map).cast<String, dynamic>()];

  @override
  Future<void> guardarNotificaciones(List<Map<String, dynamic>> lista) async {
    await _db.transaction((tx) async {
      await tx.delete('notificaciones');
      for (final n in lista) {
        await tx.insert('notificaciones', {'id': n['id'], 'json': jsonEncode(n)});
      }
    });
  }

  @override
  Future<String?> leer(String clave) async {
    final f = await _db.query('meta', where: 'clave = ?', whereArgs: [clave]);
    return f.isEmpty ? null : f.first['valor'] as String?;
  }

  @override
  Future<void> escribir(String clave, String? valor) async {
    if (valor == null) {
      await _db.delete('meta', where: 'clave = ?', whereArgs: [clave]);
    } else {
      await _db.insert('meta', {'clave': clave, 'valor': valor}, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  @override
  Future<void> vaciarCopia() async {
    await _db.delete('clientes');
    await _db.delete('notificaciones');
    await _db.delete('meta', where: 'clave = ?', whereArgs: ['cursor']);
  }
}

/// Almacén en memoria (pruebas).
class AlmacenMemoria implements Almacen {
  final _clientes = <String, Map<String, dynamic>>{};
  final _pendientes = <Pendiente>[];
  var _notificaciones = <Map<String, dynamic>>[];
  final _meta = <String, String>{};
  var _orden = 0;

  @override
  Future<Map<String, Map<String, dynamic>>> clientes() async => Map.of(_clientes);
  @override
  Future<void> guardarClientes(List<Map<String, dynamic>> clientes) async {
    for (final c in clientes) {
      _clientes[c['id'] as String] = jsonDecode(jsonEncode(c)) as Map<String, dynamic>;
    }
  }

  @override
  Future<void> eliminarClientes(Iterable<String> ids) async => ids.forEach(_clientes.remove);

  @override
  Future<List<Pendiente>> pendientes() async => List.of(_pendientes);
  @override
  Future<void> agregarPendiente(Pendiente p) async => _pendientes.add(Pendiente.desdeFila({...p.fila(), 'orden': ++_orden}));
  @override
  Future<void> rechazarPendiente(String id, String motivo) async {
    final i = _pendientes.indexWhere((p) => p.id == id);
    if (i >= 0) _pendientes[i] = Pendiente.desdeFila({..._pendientes[i].fila(), 'orden': _pendientes[i].orden, 'estado': 'rechazada', 'motivo': motivo});
  }

  @override
  Future<void> eliminarPendientes(Iterable<String> ids) async {
    final s = ids.toSet();
    _pendientes.removeWhere((p) => s.contains(p.id));
  }

  @override
  Future<List<Map<String, dynamic>>> notificaciones() async => List.of(_notificaciones);
  @override
  Future<void> guardarNotificaciones(List<Map<String, dynamic>> lista) async => _notificaciones = List.of(lista);
  @override
  Future<String?> leer(String clave) async => _meta[clave];
  @override
  Future<void> escribir(String clave, String? valor) async => valor == null ? _meta.remove(clave) : _meta[clave] = valor;
  @override
  Future<void> vaciarCopia() async {
    _clientes.clear();
    _notificaciones = [];
    _meta.remove('cursor');
  }
}
