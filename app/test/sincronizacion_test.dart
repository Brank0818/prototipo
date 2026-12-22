// Prueba de extremo a extremo de la app contra un servidor real con los datos de demostración:
//
//   cd servidor && DATABASE_URL=... ADMIN_CLAVE=1234 dart run bin/sembrar.dart && dart run bin/servidor.dart
//   cd app && GLP_SERVIDOR_PRUEBAS=http://127.0.0.1:8080 flutter test test/sincronizacion_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glp_control/datos/almacen.dart';
import 'package:glp_control/datos/api.dart';
import 'package:glp_control/datos/estado.dart';
import 'package:glp_control/datos/servicios.dart';
import 'package:glp_dominio/glp_dominio.dart';

final servidor = Platform.environment['GLP_SERVIDOR_PRUEBAS'];
const sinRed = 'http://127.0.0.1:9'; // puerto cerrado: simula estar sin conexión

Future<EstadoApp> celular(String usuario) async {
  final e = EstadoApp(almacen: AlmacenMemoria(), api: Api(servidor!), credenciales: CredencialesMemoria(), notificador: NotificadorMemoria());
  await e.cargar(servidorPorDefecto: servidor!);
  await e.iniciarSesion(servidor!, usuario, '1234');
  return e;
}

void desconectar(EstadoApp e) => e.api.baseUrl = sinRed;
void conectar(EstadoApp e) => e.api.baseUrl = servidor!;

void main() {
  if (servidor == null) {
    test('extremo a extremo', () {}, skip: 'Define GLP_SERVIDOR_PRUEBAS con la URL de un servidor con los datos de demostración.');
    return;
  }
  test('dos celulares sin conexión cobran la misma deuda: el segundo se rechaza', () async {
    final admin = await celular('admin');
    final lucia = await celular('trabajador');
    expect(admin.clientes, hasLength(10));
    expect(lucia.esAdmin, isFalse);

    final juan = lucia.clientes.firstWhere((c) => c.nombre.startsWith('JUAN CARLOS'));
    final deuda = saldoCliente(juan);
    expect(deuda.dinero, 3800);

    desconectar(admin);
    desconectar(lucia);
    final pago = [Detalle.dinero(pagoDinero, deuda.dinero), const Detalle.balones(entregaBalon, '5', 1)];

    // Sin conexión ambos ven la deuda y pueden registrar el cobro.
    final r1 = await admin.registrarMovimiento(juan.id, pago, 'Cobro en ruta');
    final r2 = await lucia.registrarMovimiento(juan.id, pago, '');
    expect(r1.enCola && r2.enCola, isTrue);
    expect(admin.enLinea, isFalse);
    expect(saldoCliente(admin.cliente(juan.id)!).esCero, isTrue);
    expect(contratoActivo(admin.cliente(juan.id)!), isNull);

    // Sin conexión no se puede volver a cobrar (el saldo local ya está en cero).
    expect(() => lucia.registrarMovimiento(juan.id, [const Detalle.dinero(pagoDinero, 100)], ''), throwsA(isA<Fallo>()));

    // Sin conexión no se puede editar.
    final ultimo = ultimoMovimiento(lucia.cliente(juan.id)!)!;
    expect(ultimo.pendiente, isTrue);
    await expectLater(lucia.cambiarEstadoCliente(juan.id, estadoInactivo), throwsA(same(falloSinConexion)));

    // Vuelve la señal: el primero que sincroniza gana.
    conectar(admin);
    await admin.sincronizar();
    expect(admin.enCola, isEmpty);
    expect(admin.cliente(juan.id)!.contratos.single.estado, estadoCancelado);

    conectar(lucia);
    await lucia.sincronizar();
    expect(lucia.enCola, isEmpty);
    expect(lucia.rechazadas, hasLength(1));
    expect(lucia.rechazadas.single.motivo, contains('no tiene una deuda activa'));
    expect(saldoCliente(lucia.cliente(juan.id)!).esCero, isTrue);
    // El servidor la notificó y la app la mostró en la barra de Android.
    expect((lucia.notificador as NotificadorMemoria).mostradas, isNotEmpty);
  });

  test('cliente nuevo sin conexión con su primer movimiento; luego se edita con conexión', () async {
    final lucia = await celular('trabajador');
    desconectar(lucia);
    final id = await lucia.registrarCliente(const DatosCliente(nombre: 'bodega la esquina', tipoDoc: 'DNI', numDoc: '12345678'));
    final r = await lucia.registrarMovimiento(id, [const Detalle.dinero(deudaDinero, 2500), const Detalle.balones(deudaBalon, '10', 1)], 'Primer pedido');
    expect(r.comprobacion.abriraDeuda, isTrue);
    final local = lucia.cliente(id)!;
    expect(local.pendiente, isTrue);
    expect(local.nombre, 'BODEGA LA ESQUINA');
    expect(contratoActivo(local)!.codigo, isNull); // el código DE-xxxx lo asigna el servidor

    // Documento duplicado: se detecta también sin conexión con los datos locales.
    await expectLater(lucia.registrarCliente(const DatosCliente(nombre: 'Otra', tipoDoc: 'DNI', numDoc: '12345678')), throwsA(isA<Fallo>()));

    conectar(lucia);
    await lucia.sincronizar();
    final remoto = lucia.cliente(id)!;
    expect(remoto.pendiente, isFalse);
    expect(contratoActivo(remoto)!.codigo, matches(RegExp(r'^DE-\d{4}$')));
    expect(saldoCliente(remoto).dinero, 2500);

    final mov = ultimoMovimiento(remoto)!;
    final (reabierta, saldada) = await lucia.editarMovimiento(id, mov.id, [const Detalle.dinero(deudaDinero, 3000)], 'Corregido');
    expect((reabierta, saldada), (false, false));
    expect(saldoCliente(lucia.cliente(id)!).dinero, 3000);
    expect(saldoCliente(lucia.cliente(id)!).balones['10'], 0);

    // El saldo puede quedar negativo al editar.
    await lucia.editarMovimiento(id, mov.id, [const Detalle.dinero(pagoDinero, 100)], '');
    expect(saldoCliente(lucia.cliente(id)!).dinero, -100);

    // Eliminar su único movimiento elimina también la deuda.
    final (_, _, deudaEliminada) = await lucia.eliminarMovimiento(id, mov.id);
    expect(deudaEliminada, isTrue);
    expect(lucia.cliente(id)!.contratos, isEmpty);
  });

  test('los trabajadores ven la auditoría de movimientos y deudas; los administradores, toda', () async {
    final lucia = await celular('trabajador');
    final admin = await celular('admin');
    final propia = await lucia.enLineaObligatorio((api) => api.get('/auditoria'));
    expect((propia['registros'] as List).map((r) => r['tipo']).toSet().difference({'movimiento', 'contrato'}), isEmpty);
    expect((await lucia.enLineaObligatorio((api) => api.get('/auditoria', {'tipo': 'sincronizacion'})))['registros'], isEmpty);
    final r = await admin.enLineaObligatorio((api) => api.get('/auditoria', {'tipo': 'sincronizacion'}));
    expect((r['registros'] as List).first['accion'], 'Operación rechazada');
  });

  test('la sesión cerrada en el servidor obliga a volver a entrar sin perder la cola', () async {
    final lucia = await celular('trabajador');
    final admin = await celular('admin');
    final c = lucia.clientes.firstWhere((x) => x.nombre.startsWith('PANADER'));
    desconectar(lucia);
    await lucia.registrarMovimiento(c.id, [const Detalle.dinero(pagoDinero, 1000)], '');

    final usuarios = await admin.enLineaObligatorio((api) => api.get('/usuarios'));
    final id = (usuarios['usuarios'] as List).firstWhere((u) => u['usuario'] == 'trabajador')['id'];
    await admin.enLineaObligatorio((api) => api.put('/usuarios/$id', {'cerrar_sesiones': true}));

    conectar(lucia);
    await lucia.sincronizar();
    expect(lucia.usuario, isNull);
    expect(lucia.sesionExpirada, isTrue);
    expect(lucia.enCola, hasLength(1)); // nada se pierde

    await lucia.iniciarSesion(servidor!, 'trabajador', '1234');
    expect(lucia.enCola, isEmpty);
    expect(saldoCliente(lucia.cliente(c.id)!).dinero, 26000 - 8000 - 1000);
  });
}
