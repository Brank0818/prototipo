// Carga los datos de demostración del prototipo (los mismos clientes de js/seed.js)
// y crea el usuario «trabajador» / 1234. Solo se ejecuta si no hay clientes.
//
//   DATABASE_URL=postgresql://... dart run bin/sembrar.dart
import 'dart:io';

import 'package:glp_servidor/glp_servidor.dart';
import 'package:postgres/postgres.dart';

typedef Paso = (String tipo, DateTime fecha, List<Map<String, Object?>> detalles, String notas);

Future<void> main() async {
  final config = Config.desdeEntorno();
  final bd = BaseDatos.conectar(config.urlBaseDatos);
  await bd.migrar(Directory(Platform.environment['MIGRACIONES'] ?? 'migraciones'));
  final api = Api(bd, config);
  await api.usuarios.asegurarAdministrador(usuario: config.adminUsuario, clave: config.adminClave ?? '1234', nombre: 'Carlos Ramírez');

  if ((await bd.pool.execute('select 1 from clientes limit 1')).isNotEmpty) {
    print('Ya hay clientes: no se cargan los datos de demostración.');
    await bd.cerrar();
    return;
  }

  final f = (await bd.pool.execute("select id, usuario, nombre, rol from usuarios where rol = 'admin' order by creado_en limit 1")).first;
  final admin = Actor(f[0] as String, f[1] as String, f[2] as String, f[3] as String, nuevoUuid());
  if ((await bd.pool.execute("select 1 from usuarios where usuario = 'trabajador'")).isEmpty) {
    await api.usuarios.crear(admin, {'usuario': 'trabajador', 'nombre': 'Lucía Paredes', 'rol': 'trabajador', 'clave': '1234'});
  }

  final ahora = DateTime.now();
  DateTime hace({int a = 0, int m = 0, int d = 0, int h = 9, int min = 0}) {
    var t = DateTime(ahora.year - a, ahora.month - m, ahora.day - d, h, min);
    if (t.isAfter(ahora)) t = ahora.subtract(const Duration(minutes: 12));
    return t.toUtc();
  }

  Map<String, Object?> debe(num soles) => {'concepto': 'deuda_dinero', 'monto': (soles * 100).round()};
  Map<String, Object?> paga(num soles) => {'concepto': 'pago_dinero', 'monto': (soles * 100).round()};
  Map<String, Object?> presta(String b, int n) => {'concepto': 'deuda_balon', 'balon': b, 'cantidad': n};
  Map<String, Object?> devuelve(String b, int n) => {'concepto': 'entrega_balon', 'balon': b, 'cantidad': n};

  final guiones = <(Map<String, String>, DateTime, List<Paso>)>[
    ({'nombre': 'Rosa María Quispe Huamán', 'tipo_doc': 'DNI', 'num_doc': '45781236', 'telefono': '987 654 321', 'direccion': 'Av. Los Olivos 245, San Martín de Porres'},
        hace(m: 1, d: 12, h: 8, min: 40), [
      ('mov', hace(m: 1, d: 5, h: 8, min: 15), [debe(120), presta('10', 2)], 'Pedido para la bodega'),
      ('mov', hace(d: 20, h: 17, min: 40), [paga(40)], ''),
      ('mov', hace(d: 2, h: 11, min: 5), [presta('45', 1)], 'Entrega a domicilio'),
      ('mov', hace(d: 1, h: 16, min: 20), [debe(45), presta('10', 1), devuelve('10', 1)], 'Cambio de balón'),
    ]),
    ({'nombre': 'Restaurante El Buen Sabor S.A.C.', 'tipo_doc': 'RUC', 'num_doc': '20512345678', 'telefono': '01 456 7890', 'direccion': 'Jr. Huallaga 512, Cercado de Lima'},
        hace(a: 1, m: 2, d: 3), [
      ('mov', hace(a: 1, m: 2, h: 7, min: 30), [debe(850), presta('45', 3)], 'Instalación inicial de cocina'),
      ('mov', hace(m: 11, h: 15, min: 30), [paga(300)], ''),
      ('mov', hace(m: 6, h: 12), [devuelve('45', 1)], ''),
      ('mov', hace(m: 2, h: 9, min: 45), [debe(420), presta('45', 1)], ''),
      ('mov', hace(d: 4, h: 13, min: 10), [paga(250)], 'Pago parcial en efectivo'),
      ('mov', hace(h: 8, min: 30), [debe(180)], 'Recarga de 2 balones de 45 kg'),
    ]),
    ({'nombre': 'Juan Carlos Mendoza Ríos', 'tipo_doc': 'DNI', 'num_doc': '70125489', 'telefono': '945 112 380', 'direccion': 'Calle Las Begonias 118, Comas'},
        hace(d: 3, h: 8), [
      ('mov', hace(d: 3, h: 8, min: 20), [debe(38), presta('5', 1)], ''),
    ]),
    ({'nombre': 'Pollería Don Lucho', 'tipo_doc': 'RUC', 'num_doc': '10412365478', 'telefono': '956 332 140', 'direccion': 'Av. Universitaria 1820, Los Olivos'},
        hace(m: 3, d: 2, h: 10), [
      ('mov', hace(m: 3), [presta('10', 2)], ''),
      ('mov', hace(m: 2, d: 10, h: 17), [devuelve('10', 2)], 'Devolvió los envases'),
      ('mov', hace(d: 14, h: 7), [presta('10', 4)], 'Pedido semanal'),
      ('mov', hace(d: 6, h: 16), [devuelve('10', 1)], ''),
    ]),
    ({'nombre': 'Ana Lucía Torres Vega', 'tipo_doc': 'DNI', 'num_doc': '41236587', 'telefono': '912 345 678', 'direccion': 'Mz. B Lt. 7, Urb. Santa Rosa, Callao'},
        hace(m: 5, h: 11), [
      ('mov', hace(m: 4, h: 10), [debe(60), presta('10', 1)], ''),
      ('mov', hace(m: 3, d: 2, h: 18, min: 30), [paga(60), devuelve('10', 1)], 'Saldó toda la deuda'),
    ]),
    ({'nombre': 'Miguel Ángel Flores Paredes', 'tipo_doc': 'DNI', 'num_doc': '46985213', 'telefono': '998 776 554', 'direccion': 'Av. Túpac Amaru 3401, Carabayllo'},
        hace(m: 2, h: 9, min: 30), [
      ('mov', hace(d: 25), [debe(95)], ''),
      ('mov', hace(d: 5, h: 18), [paga(95)], 'Canceló el total'),
    ]),
    ({'nombre': 'Carmen Rosa Huamán Soto', 'tipo_doc': 'DNI', 'num_doc': '09874512', 'telefono': '', 'direccion': 'Jr. Las Flores 77, Independencia'},
        hace(m: 8, h: 10), [
      ('mov', hace(m: 7, h: 10, min: 15), [debe(30)], ''),
      ('mov', hace(m: 6, d: 15, h: 12), [paga(30)], ''),
      ('inactivo', hace(m: 6), [], ''),
    ]),
    ({'nombre': 'Panadería San José', 'tipo_doc': 'RUC', 'num_doc': '20601234567', 'telefono': '963 258 741', 'direccion': 'Av. Naranjal 455, Independencia'},
        hace(m: 4, h: 8), [
      ('mov', hace(d: 9, h: 7, min: 30), [debe(260)], 'Consumo de 4 balones de 45 kg'),
      ('mov', hace(d: 2, h: 18), [paga(80)], 'Yape'),
    ]),
    ({'nombre': 'Bodega Sofía', 'tipo_doc': '', 'num_doc': '', 'telefono': '921 456 789', 'direccion': 'Calle 5 Mz. H Lt. 12, Puente Piedra'},
        hace(d: 40), [
      ('mov', hace(d: 1, h: 10, min: 15), [debe(20), presta('5', 2), presta('10', 1)], ''),
    ]),
    ({'nombre': 'Luis Alberto Rojas', 'tipo_doc': '', 'num_doc': '', 'telefono': '934 567 210', 'direccion': ''}, hace(d: 1, h: 15), []),
  ];

  // Eventos en orden cronológico, igual que el prototipo.
  final eventos = <(DateTime, int, Future<void> Function())>[];
  var i = 0;
  for (final (datos, creado, pasos) in guiones) {
    final id = nuevoUuid();
    eventos.add((creado, i++, () => _op(api, admin, {'id': nuevoUuid(), 'tipo': 'crear_cliente', 'cliente_id': id, 'fecha': creado.toIso8601String(), 'datos': datos})));
    for (final (tipo, fecha, detalles, notas) in pasos) {
      eventos.add((
        fecha,
        i++,
        () async {
          if (tipo == 'inactivo') {
            await api.clientes.cambiarEstado(admin, id, 'inactivo');
          } else {
            await _op(api, admin, {
              'id': nuevoUuid(), 'tipo': 'registrar_movimiento', 'cliente_id': id, 'fecha': fecha.toIso8601String(), //
              'datos': {'contrato_id': nuevoUuid(), 'detalles': detalles, 'notas': notas},
            });
          }
        }
      ));
    }
  }
  eventos.sort((a, b) => a.$1.compareTo(b.$1) != 0 ? a.$1.compareTo(b.$1) : a.$2 - b.$2);
  for (final e in eventos) {
    await e.$3();
  }
  await bd.pool.execute(Sql.named("insert into auditoria (tipo, accion, descripcion) values ('cliente', 'Datos de demostración cargados', @d)"),
      parameters: {'d': '${guiones.length} clientes de prueba'});
  print('Datos de demostración cargados: ${guiones.length} clientes. Usuarios: ${config.adminUsuario} (admin) y trabajador / 1234.');
  await bd.cerrar();
}

Future<void> _op(Api api, Actor actor, Map<String, Object?> op) async {
  final r = await api.clientes.procesarOperacion(actor, op);
  if (r['estado'] != 'aplicada') throw StateError('No se pudo cargar: $r');
}
