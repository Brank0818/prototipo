// Pruebas de integración contra un PostgreSQL real.
//
//   DATABASE_URL_PRUEBAS=postgresql://postgres@127.0.0.1:5432/glp_pruebas?sslmode=disable dart test
//
// La base indicada se BORRA y se vuelve a crear en cada ejecución.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:glp_dominio/glp_dominio.dart';
import 'package:glp_servidor/glp_servidor.dart';
import 'package:http/http.dart' as http;
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:test/test.dart';

final url = Platform.environment['DATABASE_URL_PRUEBAS'];

late HttpServer servidor;
late BaseDatos bd;
late Api api;
String base = '';

Future<(int, Map<String, dynamic>)> llamar(String metodo, String ruta, {String? token, Object? cuerpo}) async {
  final req = http.Request(metodo, Uri.parse('$base$ruta'));
  if (token != null) req.headers['authorization'] = 'Bearer $token';
  if (cuerpo != null) {
    req.headers['content-type'] = 'application/json';
    req.body = jsonEncode(cuerpo);
  }
  final r = await http.Response.fromStream(await req.send());
  return (r.statusCode, jsonDecode(r.body) as Map<String, dynamic>);
}

Future<String> entrar(String usuario, String clave) async {
  final (estado, j) = await llamar('POST', '/auth/login', cuerpo: {'usuario': usuario, 'clave': clave, 'dispositivo': 'Pruebas'});
  expect(estado, 200, reason: '$j');
  return j['token'] as String;
}

Future<List<dynamic>> enviar(String token, List<Map<String, Object?>> ops) async {
  final (estado, j) = await llamar('POST', '/sync/operaciones', token: token, cuerpo: {'operaciones': ops});
  expect(estado, 200, reason: '$j');
  return j['resultados'] as List;
}

Map<String, Object?> opCliente(String id, String nombre, {String tipoDoc = '', String numDoc = ''}) => {
      'id': nuevoUuid(),
      'tipo': 'crear_cliente',
      'cliente_id': id,
      'fecha': DateTime.now().toUtc().toIso8601String(),
      'datos': {'nombre': nombre, 'tipo_doc': tipoDoc, 'num_doc': numDoc, 'telefono': '', 'direccion': ''},
    };

Map<String, Object?> opMovimiento(String clienteId, List<Map<String, Object?>> detalles, {String? id}) => {
      'id': id ?? nuevoUuid(),
      'tipo': 'registrar_movimiento',
      'cliente_id': clienteId,
      'fecha': DateTime.now().toUtc().toIso8601String(),
      'datos': {'contrato_id': nuevoUuid(), 'detalles': detalles, 'notas': ''},
    };

Future<Map<String, dynamic>> cliente(String token, String id) async {
  final (estado, j) = await llamar('GET', '/clientes/$id', token: token);
  expect(estado, 200);
  return j['cliente'] as Map<String, dynamic>;
}

void main() {
  setUpAll(() async {
    final u = Uri.parse(url!);
    final nombreBase = u.pathSegments.first;
    final admin = await Connection.open(
      Endpoint(host: u.host, port: u.port, database: 'postgres', username: u.userInfo.split(':').first),
      settings: const ConnectionSettings(sslMode: SslMode.disable),
    );
    await admin.execute('drop database if exists $nombreBase with (force)');
    await admin.execute('create database $nombreBase');
    await admin.close();

    bd = BaseDatos.conectar(url!);
    await bd.migrar(Directory('migraciones'));
    api = Api(bd, Config(urlBaseDatos: url!, diasDeudaAntigua: 30));
    await api.usuarios.asegurarAdministrador(usuario: 'admin', clave: '1234', nombre: 'Carlos Ramírez');
    servidor = await io.serve(api.handler, InternetAddress.loopbackIPv4, 0);
    base = 'http://127.0.0.1:${servidor.port}';
  });

  tearDownAll(() async {
    await servidor.close(force: true);
    await bd.cerrar();
  });

  late String admin;
  late String ana;
  late String luis;

  test('inicio de sesión, roles y sesiones', () async {
    expect((await llamar('POST', '/auth/login', cuerpo: {'usuario': 'admin', 'clave': 'mal'})).$1, 401);
    admin = await entrar('admin', '1234');
    expect((await llamar('GET', '/auth/yo')).$1, 401);
    expect((await llamar('GET', '/auth/yo', token: admin)).$2['usuario']['rol'], 'admin');

    for (final u in ['ana', 'luis']) {
      final (e, j) = await llamar('POST', '/usuarios', token: admin, cuerpo: {'usuario': u, 'nombre': '${u.toUpperCase()} Trabajador', 'rol': 'trabajador', 'clave': 'clave1'});
      expect(e, 201, reason: '$j');
    }
    ana = await entrar('ana', 'clave1');
    luis = await entrar('luis', 'clave1');

    // Los trabajadores no gestionan usuarios; de la auditoría solo ven movimientos y deudas.
    final (estadoAud, audAna) = await llamar('GET', '/auditoria', token: ana);
    expect(estadoAud, 200);
    expect((audAna['registros'] as List).map((r) => r['tipo']).toSet().difference({'movimiento', 'contrato'}), isEmpty);
    expect((await llamar('GET', '/auditoria?tipo=sesion', token: ana)).$2['registros'], isEmpty);
    expect((await llamar('GET', '/usuarios', token: ana)).$1, 403);
    expect((await llamar('GET', '/auditoria', token: admin)).$1, 200);

    // Cerrar sesión invalida el token.
    final otro = await entrar('ana', 'clave1');
    expect((await llamar('POST', '/auth/logout', token: otro)).$1, 200);
    expect((await llamar('GET', '/auth/yo', token: otro)).$1, 401);
  });

  test('alta y movimientos idempotentes; la deuda se abre y se salda sola', () async {
    final c = nuevoUuid();
    final mov = opMovimiento(c, [
      {'concepto': 'deuda_dinero', 'monto': 12000},
      {'concepto': 'deuda_balon', 'balon': '10', 'cantidad': 2},
    ]);
    final r = await enviar(ana, [opCliente(c, 'rosa  quispe', tipoDoc: 'DNI', numDoc: '45781236'), mov]);
    expect(r.map((x) => x['estado']), ['aplicada', 'aplicada']);

    // Reenviar la misma operación no la duplica.
    final otra = await enviar(ana, [mov]);
    expect(otra.single['duplicada'], isTrue);

    var j = await cliente(ana, c);
    expect(j['nombre'], 'ROSA QUISPE');
    expect(j['contratos'], hasLength(1));
    expect(j['contratos'][0]['codigo'], 'DE-0001');
    expect(j['contratos'][0]['movimientos'], hasLength(1));

    final pago = await enviar(ana, [
      opMovimiento(c, [
        {'concepto': 'pago_dinero', 'monto': 12000},
        {'concepto': 'entrega_balon', 'balon': '10', 'cantidad': 2},
      ]),
    ]);
    expect(pago.single['estado'], 'aplicada');
    j = await cliente(ana, c);
    expect(j['contratos'][0]['estado'], 'cancelado');

    // La auditoría guarda los conceptos; los demás usuarios reciben el aviso (quien lo registró, no).
    final (_, aud) = await llamar('GET', '/auditoria?tipo=movimiento&q=ROSA', token: ana);
    final registro = (aud['registros'] as List).last;
    expect(registro['descripcion'], 'DE-0001 · ROSA QUISPE');
    expect(registro['datos']['detalles'], hasLength(2));
    final (_, nAdmin) = await llamar('GET', '/notificaciones', token: admin);
    final aviso = (nAdmin['notificaciones'] as List).firstWhere((n) => n['tipo'] == 'movimiento');
    expect(aviso['titulo'], 'Movimiento registrado');
    expect(aviso['cliente_id'], c);
    expect(aviso['datos']['responsable'], 'ANA Trabajador');
    expect(aviso['datos']['detalles'], hasLength(2));
    final (_, nAna) = await llamar('GET', '/notificaciones', token: ana);
    expect((nAna['notificaciones'] as List).where((n) => n['tipo'] == 'movimiento'), isEmpty);
  });

  test('dos cobros sin conexión de la misma deuda: el segundo se rechaza y se notifica', () async {
    final c = nuevoUuid();
    await enviar(ana, [
      opCliente(c, 'Pollería Don Lucho'),
      opMovimiento(c, [{'concepto': 'deuda_dinero', 'monto': 5000}]),
    ]);
    // Ana y Luis cobraron S/ 50 cada uno sin conexión.
    final r1 = await enviar(ana, [opMovimiento(c, [{'concepto': 'pago_dinero', 'monto': 5000}])]);
    final r2 = await enviar(luis, [opMovimiento(c, [{'concepto': 'pago_dinero', 'monto': 5000}])]);
    expect(r1.single['estado'], 'aplicada');
    expect(r2.single['estado'], 'rechazada');
    expect(r2.single['motivo'], contains('no tiene una deuda activa'));

    final (_, notifLuis) = await llamar('GET', '/notificaciones', token: luis);
    expect((notifLuis['notificaciones'] as List).first['tipo'], 'rechazo');
    final (_, notifAdmin) = await llamar('GET', '/notificaciones', token: admin);
    expect((notifAdmin['notificaciones'] as List).any((n) => n['tipo'] == 'rechazo'), isTrue);

    final (_, revLuis) = await llamar('GET', '/operaciones/revision', token: luis);
    expect(revLuis['operaciones'], hasLength(1));
    final opId = revLuis['operaciones'][0]['id'];
    expect((await llamar('POST', '/operaciones/$opId/resolver', token: luis, cuerpo: {})).$1, 403);
    expect((await llamar('POST', '/operaciones/$opId/resolver', token: admin, cuerpo: {'nota': 'Se devolvió el dinero'})).$1, 200);
  });

  test('la misma operación enviada dos veces a la vez se aplica una sola vez', () async {
    final c = nuevoUuid();
    await enviar(ana, [opCliente(c, 'Bodega Sofía')]);
    final mov = opMovimiento(c, [{'concepto': 'deuda_dinero', 'monto': 2000}]);
    final r = await Future.wait([enviar(ana, [mov]), enviar(ana, [mov]), enviar(ana, [mov])]);
    expect(r.map((x) => x.single['estado']), everyElement('aplicada'));
    final j = await cliente(ana, c);
    expect(j['contratos'][0]['movimientos'], hasLength(1));
  });

  test('pago mayor que la deuda: se aplica y el saldo queda negativo con la deuda activa', () async {
    final c = nuevoUuid();
    await enviar(ana, [
      opCliente(c, 'Panadería San José'),
      opMovimiento(c, [{'concepto': 'deuda_dinero', 'monto': 1000}]),
    ]);
    final r = await enviar(ana, [opMovimiento(c, [{'concepto': 'pago_dinero', 'monto': 1500}, {'concepto': 'entrega_balon', 'balon': '10', 'cantidad': 1}])]);
    expect(r.single['estado'], 'aplicada', reason: '${r.single['motivo']}');
    final cli = Cliente.fromJson(await cliente(ana, c));
    expect(contratoActivo(cli), isNotNull);
    expect(saldoCliente(cli).dinero, -500);
    expect(saldoCliente(cli).balones['10'], -1);
  });

  test('documento duplicado sin conexión: se registra sin documento y se avisa', () async {
    final c = nuevoUuid();
    final r = await enviar(luis, [opCliente(c, 'Otra Rosa', tipoDoc: 'DNI', numDoc: '45781236')]);
    expect(r.single['estado'], 'aplicada');
    expect(r.single['aviso'], contains('ROSA QUISPE'));
    expect((await cliente(luis, c))['num_doc'], '');
  });

  test('cualquier movimiento se modifica (con conexión) y puede reabrir la deuda', () async {
    final c = nuevoUuid();
    final m1 = nuevoUuid();
    final m2 = nuevoUuid();
    await enviar(ana, [
      opCliente(c, 'Juan Mendoza'),
      opMovimiento(c, [{'concepto': 'deuda_dinero', 'monto': 3800}], id: m1),
      opMovimiento(c, [{'concepto': 'pago_dinero', 'monto': 3800}], id: m2),
    ]);
    // El primero (no es el último): la deuda saldada se reabre.
    var (e, j) = await llamar('PUT', '/clientes/$c/movimientos/$m1', token: ana, cuerpo: {
      'detalles': [{'concepto': 'deuda_dinero', 'monto': 5000}],
    });
    expect(e, 200, reason: '$j');
    expect(j['reabierta'], isTrue);

    // Pagar de más deja el saldo negativo.
    (e, j) = await llamar('PUT', '/clientes/$c/movimientos/$m2', token: ana, cuerpo: {
      'detalles': [{'concepto': 'pago_dinero', 'monto': 9999}],
    });
    expect(e, 200, reason: '$j');
    expect(saldoCliente(Cliente.fromJson((j['cliente'] as Map).cast())).dinero, 5000 - 9999);

    (e, j) = await llamar('PUT', '/clientes/$c/movimientos/$m2', token: ana, cuerpo: {
      'detalles': [{'concepto': 'pago_dinero', 'monto': 1000}],
      'notas': 'Pagó solo 10',
    });
    expect(e, 200, reason: '$j');

    // Un trabajador no puede desactivar; un administrador tampoco si hay deuda.
    expect((await llamar('POST', '/clientes/$c/estado', token: ana, cuerpo: {'estado': 'inactivo'})).$1, 403);
    expect((await llamar('POST', '/clientes/$c/estado', token: admin, cuerpo: {'estado': 'inactivo'})).$1, 409);

    final (_, aud) = await llamar('GET', '/auditoria?q=modificado', token: admin);
    expect((aud['registros'] as List).first['descripcion'], contains('antes: Pago efectivo S/ 99.99'));
  });

  test('cualquier movimiento se elimina (con conexión): recalcula la deuda y queda en la auditoría', () async {
    final c = nuevoUuid();
    final m1 = nuevoUuid();
    final m2 = nuevoUuid();
    final m3 = nuevoUuid();
    await enviar(ana, [
      opCliente(c, 'Carmen Flores'),
      opMovimiento(c, [{'concepto': 'deuda_dinero', 'monto': 2000}], id: m1),
      opMovimiento(c, [{'concepto': 'pago_dinero', 'monto': 500}], id: m2),
      opMovimiento(c, [{'concepto': 'pago_dinero', 'monto': 1500}], id: m3),
    ]);
    final (_, antes) = await llamar('GET', '/sync?desde=0', token: luis);
    final cursor = antes['cursor'] as int;

    // Quitar un pago intermedio reabre la deuda saldada.
    var (e, j) = await llamar('DELETE', '/clientes/$c/movimientos/$m2', token: ana);
    expect(e, 200, reason: '$j');
    expect(j['reabierta'], isTrue);
    var cli = Cliente.fromJson((j['cliente'] as Map).cast());
    expect(saldoCliente(cli).dinero, 500);
    expect(buscarMovimiento(cli, m2), isNull);
    expect((await bd.pool.execute(Sql.named('select count(*) from movimiento_detalles where movimiento_id = @m:uuid'), parameters: {'m': m2})).first[0], 0);

    // El cambio llega a los demás dispositivos por /sync.
    final (_, cambios) = await llamar('GET', '/sync?desde=$cursor', token: luis);
    expect((cambios['clientes'] as List).map((x) => x['id']), contains(c));

    // Quitar la deuda deja el saldo negativo; quitar el último movimiento elimina también la deuda.
    (e, j) = await llamar('DELETE', '/clientes/$c/movimientos/$m1', token: ana);
    expect(e, 200, reason: '$j');
    expect(saldoCliente(Cliente.fromJson((j['cliente'] as Map).cast())).dinero, -1500);
    (e, j) = await llamar('DELETE', '/clientes/$c/movimientos/$m3', token: ana);
    expect(e, 200, reason: '$j');
    expect(j['deuda_eliminada'], isTrue);
    cli = Cliente.fromJson((j['cliente'] as Map).cast());
    expect(cli.contratos, isEmpty);

    expect((await llamar('DELETE', '/clientes/$c/movimientos/$m3', token: ana)).$1, 409);
    final (_, aud) = await llamar('GET', '/auditoria?q=eliminado', token: admin);
    final eliminados = [for (final r in aud['registros'] as List) if (r['accion'] == 'Movimiento eliminado') r['descripcion'] as String];
    expect(eliminados.where((d) => d.contains('CARMEN FLORES')), hasLength(3));
    expect(eliminados.any((d) => d.contains('Pago efectivo S/ 5.00')), isTrue);
  });

  test('sincronización incremental por versión', () async {
    final (_, todo) = await llamar('GET', '/sync?desde=0', token: ana);
    final cursor = todo['cursor'] as int;
    expect((todo['clientes'] as List).length, greaterThanOrEqualTo(4));
    final (_, nada) = await llamar('GET', '/sync?desde=$cursor', token: ana);
    expect(nada['clientes'], isEmpty);

    final c = nuevoUuid();
    await enviar(ana, [opCliente(c, 'Cliente Nuevo')]);
    final (_, nuevo) = await llamar('GET', '/sync?desde=$cursor', token: luis);
    expect((nuevo['clientes'] as List).map((x) => x['id']), [c]);
  });

  test('eliminar clientes: solo un administrador, desactivados y escribiendo el nombre', () async {
    final c = nuevoUuid();
    await enviar(ana, [
      opCliente(c, 'Cliente Para Borrar'),
      opMovimiento(c, [{'concepto': 'deuda_dinero', 'monto': 1000}]),
      opMovimiento(c, [{'concepto': 'pago_dinero', 'monto': 1000}]),
    ]);
    final (_, antes) = await llamar('GET', '/sync?desde=0', token: ana);
    final cursor = antes['cursor'] as int;

    expect((await llamar('DELETE', '/clientes/$c', token: ana, cuerpo: {'nombre': 'CLIENTE PARA BORRAR'})).$1, 403);
    var (e, j) = await llamar('DELETE', '/clientes/$c', token: admin, cuerpo: {'nombre': 'CLIENTE PARA BORRAR'});
    expect(e, 409);
    expect(j['error'], contains('desactivados'));
    expect((await llamar('POST', '/clientes/$c/estado', token: admin, cuerpo: {'estado': 'inactivo'})).$1, 200);
    expect((await llamar('DELETE', '/clientes/$c', token: admin, cuerpo: {'nombre': 'otro'})).$1, 400);
    (e, j) = await llamar('DELETE', '/clientes/$c', token: admin, cuerpo: {'nombre': '  cliente para   borrar '});
    expect(e, 200, reason: '$j');

    expect((await llamar('GET', '/clientes/$c', token: ana)).$1, 404);
    final (_, despues) = await llamar('GET', '/sync?desde=$cursor', token: ana);
    expect(despues['eliminados'], [c]);
    expect(despues['clientes'], isEmpty);
    final (_, aud) = await llamar('GET', '/auditoria?q=eliminado', token: admin);
    expect((aud['registros'] as List).first['descripcion'], contains('CLIENTE PARA BORRAR · 1 deuda · 2 movimientos'));

    // Un movimiento que llegue después (registrado sin conexión) se rechaza.
    final r = await enviar(ana, [opMovimiento(c, [{'concepto': 'deuda_dinero', 'monto': 500}])]);
    expect(r.single['estado'], 'rechazada');
  });

  test('eliminar deudas saldadas: solo un administrador y nunca la activa', () async {
    final c = nuevoUuid();
    await enviar(ana, [
      opCliente(c, 'Deudas Para Borrar'),
      opMovimiento(c, [{'concepto': 'deuda_dinero', 'monto': 1000}]),
      opMovimiento(c, [{'concepto': 'pago_dinero', 'monto': 1000}]),
      opMovimiento(c, [{'concepto': 'deuda_dinero', 'monto': 300}]),
    ]);
    final contratos = (await cliente(ana, c))['contratos'] as List;
    final saldada = contratos.firstWhere((k) => k['estado'] != 'activo')['id'];
    final activa = contratos.firstWhere((k) => k['estado'] == 'activo')['id'];
    final (_, antes) = await llamar('GET', '/sync?desde=0', token: ana);

    expect((await llamar('DELETE', '/clientes/$c/contratos/$saldada', token: ana)).$1, 403);
    expect((await llamar('DELETE', '/clientes/$c/contratos/$activa', token: admin)).$1, 409);
    final (e, j) = await llamar('DELETE', '/clientes/$c/contratos/$saldada', token: admin);
    expect(e, 200, reason: '$j');
    expect([for (final k in (j['cliente'] as Map)['contratos'] as List) k['id']], [activa]);

    final (_, despues) = await llamar('GET', '/sync?desde=${antes['cursor']}', token: ana);
    expect([for (final x in despues['clientes'] as List) x['id']], contains(c));
    final (_, aud) = await llamar('GET', '/auditoria?q=Deuda eliminada', token: ana);
    expect((aud['registros'] as List).first['descripcion'], contains('DEUDAS PARA BORRAR · 2 movimientos'));
  });

  test('contador de auditoría: registros visibles de otros usuarios', () async {
    final (_, cero) = await llamar('GET', '/auditoria/nuevos', token: ana);
    expect(cero['nuevos'], 0);
    final c = nuevoUuid();
    await enviar(admin, [opCliente(c, 'Contador Auditoria'), opMovimiento(c, [{'concepto': 'deuda_dinero', 'monto': 100}])]);
    final (_, ana1) = await llamar('GET', '/auditoria/nuevos?desde=${cero['ultimo']}', token: ana);
    // Ana (trabajadora) no ve el alta del cliente, solo el movimiento y la deuda.
    expect(ana1['nuevos'], 2);
    final (_, propio) = await llamar('GET', '/auditoria/nuevos?desde=${cero['ultimo']}', token: admin);
    expect(propio['nuevos'], 0);
  });

  test('push con FCM: cada notificación nueva va a los celulares con sesión abierta', () async {
    final envio = _EnvioFalso();
    final push = RepartidorPush(bd, envio);
    await push.iniciar(url!);
    addTearDown(push.detener);

    final celularAna = await entrar('ana', 'clave1');
    expect((await llamar('POST', '/auth/push', token: celularAna, cuerpo: {'token': 'tok-ana'})).$1, 200);
    // El mismo celular con una sesión anterior: solo la más reciente recibe el push.
    expect((await llamar('POST', '/auth/push', token: ana, cuerpo: {'token': 'tok-ana'})).$1, 200);
    expect((await llamar('POST', '/auth/push', token: celularAna, cuerpo: {'token': 'tok-ana'})).$1, 200);

    final c = nuevoUuid();
    await enviar(admin, [opCliente(c, 'Cliente Push'), opMovimiento(c, [{'concepto': 'deuda_dinero', 'monto': 700}])]);
    List<(String, Map<String, String>)> aAna() => envio.enviados.where((e) => e.$1 == 'tok-ana' && e.$2['cliente_id'] == c).toList();
    for (var i = 0; i < 50 && aAna().isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await push.procesar();
    expect(aAna(), hasLength(1));
    expect(aAna().single.$2['tipo'], 'movimiento');
    final datos = aAna().single.$2;
    expect(datos['cliente_id'], c);
    expect((jsonDecode(datos['datos']!) as Map)['cliente'], 'CLIENTE PUSH');

    // Token inválido: se borra; al cerrar sesión tampoco se envía.
    envio.invalidos.add('tok-ana');
    await enviar(admin, [opMovimiento(c, [{'concepto': 'deuda_dinero', 'monto': 100}])]);
    await push.procesar();
    final fila = await bd.pool.execute('select count(*) from sesiones where fcm_token is not null');
    expect(fila.first[0], 0);
  });

  test('desactivar un usuario cierra sus sesiones; queda al menos un admin', () async {
    final (_, lista) = await llamar('GET', '/usuarios', token: admin);
    final luisId = (lista['usuarios'] as List).firstWhere((u) => u['usuario'] == 'luis')['id'];
    final adminId = (lista['usuarios'] as List).firstWhere((u) => u['usuario'] == 'admin')['id'];
    expect((await llamar('PUT', '/usuarios/$luisId', token: admin, cuerpo: {'activo': false})).$1, 200);
    expect((await llamar('GET', '/auth/yo', token: luis)).$1, 401);
    expect((await llamar('POST', '/auth/login', cuerpo: {'usuario': 'luis', 'clave': 'clave1'})).$1, 403);
    expect((await llamar('PUT', '/usuarios/$adminId', token: admin, cuerpo: {'rol': 'trabajador'})).$1, 409);
  });

  test('eliminar usuarios: solo desactivados; su nombre queda libre y el historial intacto', () async {
    final (_, lista) = await llamar('GET', '/usuarios', token: admin);
    final anaId = (lista['usuarios'] as List).firstWhere((u) => u['usuario'] == 'ana')['id'];
    final luisId = (lista['usuarios'] as List).firstWhere((u) => u['usuario'] == 'luis')['id'];
    final adminId = (lista['usuarios'] as List).firstWhere((u) => u['usuario'] == 'admin')['id'];

    expect((await llamar('DELETE', '/usuarios/$luisId', token: ana)).$1, 403);
    expect((await llamar('DELETE', '/usuarios/$anaId', token: admin)).$1, 409); // activa
    expect((await llamar('DELETE', '/usuarios/$adminId', token: admin)).$1, 409); // uno mismo
    final (e, j) = await llamar('DELETE', '/usuarios/$luisId', token: admin); // luis ya está desactivado
    expect(e, 200, reason: '$j');
    expect((await llamar('DELETE', '/usuarios/$luisId', token: admin)).$1, 404);

    final (_, despues) = await llamar('GET', '/usuarios', token: admin);
    expect([for (final u in despues['usuarios'] as List) u['usuario']], isNot(contains('luis')));
    expect((await llamar('POST', '/auth/login', cuerpo: {'usuario': 'luis', 'clave': 'clave1'})).$1, 401);
    // El nombre de usuario se puede volver a usar.
    final (creado, _) = await llamar('POST', '/usuarios', token: admin, cuerpo: {'usuario': 'luis', 'nombre': 'Luis Nuevo', 'rol': 'trabajador', 'clave': 'clave2'});
    expect(creado, 201);
    final (_, aud) = await llamar('GET', '/auditoria?q=Usuario eliminado', token: admin);
    expect((aud['registros'] as List).first['descripcion'], contains('@luis'));
  });

  test('deudas antiguas generan una notificación una sola vez', () async {
    final c = nuevoUuid();
    final viejo = DateTime.now().toUtc().subtract(const Duration(days: 45)).toIso8601String();
    await enviar(ana, [
      {...opCliente(c, 'Restaurante El Buen Sabor'), 'fecha': viejo},
      {...opMovimiento(c, [{'concepto': 'deuda_dinero', 'monto': 85000}]), 'fecha': viejo},
    ]);
    expect(await api.avisos.revisarDeudasAntiguas(30), greaterThanOrEqualTo(1));
    expect(await api.avisos.revisarDeudasAntiguas(30), 0);
    final (_, n) = await llamar('GET', '/notificaciones', token: ana);
    final aviso = (n['notificaciones'] as List).firstWhere((x) => x['tipo'] == 'deuda_antigua');
    expect(aviso['mensaje'], contains('S/ 850.00'));
    expect(n['no_leidas'], greaterThan(0));
    await llamar('POST', '/notificaciones/leidas', token: ana, cuerpo: {});
    final (_, n2) = await llamar('GET', '/notificaciones', token: ana);
    expect(n2['no_leidas'], 0);
  });
}

class _EnvioFalso implements EnvioPush {
  final enviados = <(String, Map<String, String>)>[];
  final invalidos = <String>{};
  @override
  Future<ResultadoPush> enviar(String token, Map<String, String> datos) async {
    if (invalidos.contains(token)) return ResultadoPush.tokenInvalido;
    enviados.add((token, datos));
    return ResultadoPush.enviado;
  }
}
