import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glp_control/datos/almacen.dart';
import 'package:glp_control/datos/api.dart';
import 'package:glp_control/datos/estado.dart';
import 'package:glp_control/datos/servicios.dart';
import 'package:glp_control/pantallas/inicio.dart';
import 'package:glp_control/tema.dart';
import 'package:glp_control/widgets/comunes.dart';
import 'package:glp_dominio/glp_dominio.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// App con sesión iniciada, sin conexión y un cliente con deuda.
Future<EstadoApp> estadoSinConexion(String rol) async {
  final almacen = AlmacenMemoria();
  final usuario = Usuario(id: 'u1', usuario: 'lucia', nombre: 'Lucía Paredes', rol: rol);
  await almacen.escribir('usuario', '{"id":"u1","usuario":"lucia","nombre":"Lucía Paredes","rol":"$rol","activo":true}');
  final cliente = Cliente(id: 'c1', nombre: 'ROSA QUISPE', creadoEn: DateTime.utc(2026, 1, 1), tipoDoc: 'DNI', numDoc: '45781236');
  aplicarMovimiento(
    cliente,
    Movimiento(id: 'm1', fecha: DateTime.now().toUtc().subtract(const Duration(days: 3)), responsable: usuario.nombre, detalles: [const Detalle.dinero(deudaDinero, 12000)], orden: 1),
    nuevoContrato: () => Contrato(id: 'k1', codigo: 'DE-0001', creadoEn: DateTime.utc(2026, 1, 1), creadoPor: usuario.nombre),
  );
  await almacen.guardarClientes([cliente.toJson()]);
  final credenciales = CredencialesMemoria()..valor = 'token';
  final sinRed = MockClient((_) => throw const SocketException('sin red'));
  final e = EstadoApp(almacen: almacen, api: Api('http://servidor', cliente: sinRed), credenciales: credenciales, notificador: NotificadorMemoria());
  await e.cargar(servidorPorDefecto: 'http://servidor');
  return e;
}

Widget app(EstadoApp e) => ChangeNotifierProvider.value(value: e, child: MaterialApp(theme: temaGlp(), home: const PantallaInicio()));

void main() {
  testWidgets('el trabajador no ve la pestaña de auditoría', (t) async {
    await t.pumpWidget(app(await estadoSinConexion(rolTrabajador)));
    expect(find.text('Clientes'), findsWidgets);
    expect(find.text('Auditoría'), findsNothing);
  });

  testWidgets('el administrador sí ve la auditoría', (t) async {
    await t.pumpWidget(app(await estadoSinConexion(rolAdmin)));
    expect(find.text('Auditoría'), findsOneWidget);
  });

  testWidgets('registrar un pago sin conexión queda en el celular y actualiza el saldo', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    final e = await estadoSinConexion(rolTrabajador);
    await t.runAsync(e.sincronizar); // falla: sin conexión
    await t.pumpWidget(app(e));
    await t.pumpAndSettle();
    expect(find.text('ROSA QUISPE'), findsOneWidget);
    expect(find.text('S/ 120.00'), findsOneWidget);
    expect(find.textContaining('Sin conexión'), findsNothing); // sin nada por enviar no hay aviso

    await t.tap(find.text('ROSA QUISPE'));
    await t.pumpAndSettle();
    await t.tap(find.text('Nuevo movimiento'));
    await t.pumpAndSettle();

    // Pago mayor que la deuda: no se permite.
    await t.tap(find.text('Pago efectivo'));
    await t.pump();
    final importe = find.descendant(of: find.widgetWithText(Campo, 'Importe'), matching: find.byType(TextField));
    await t.enterText(importe, '150');
    await t.tap(find.text('Guardar movimiento'));
    await t.pumpAndSettle();
    expect(find.textContaining('supera la deuda de dinero'), findsOneWidget); // en ventana emergente
    await t.tap(find.text('Entendido'));
    await t.pumpAndSettle();

    await t.enterText(importe, '50');
    await t.tap(find.text('Guardar movimiento'));
    await t.pumpAndSettle();
    expect(find.text('¿Registrar movimiento?'), findsOneWidget);
    await t.runAsync(() async {
      await t.tap(find.text('Confirmar'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await t.pumpAndSettle();

    expect(e.enCola, hasLength(1));
    expect(saldoCliente(e.cliente('c1')!).dinero, 7000);
    expect(find.text('S/ 70.00'), findsOneWidget);
    expect(find.text('Sin enviar'), findsWidgets);
  });

  testWidgets('todas las pantallas caben en un celular angosto (360 dp)', (t) async {
    t.view.physicalSize = const Size(720, 1400);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final e = await estadoSinConexion(rolAdmin);
    await t.runAsync(() async {
      await e.sincronizar();
      // Cliente nuevo sin conexión con una deuda nueva (etiquetas «Sin enviar» y «Deuda nueva»).
      final id = await e.registrarCliente(const DatosCliente(nombre: 'Restaurante El Buen Sabor S.A.C.', tipoDoc: 'RUC', numDoc: '20512345678', telefono: '01 456 7890'));
      final r = await e.registrarMovimiento(id, [const Detalle.dinero(deudaDinero, 8500000), const Detalle.balones(deudaBalon, '45', 3), const Detalle.balones(deudaBalon, '10', 12)], 'Instalación inicial de cocina');
      expect(r.enCola, isTrue);
      expect(contratoActivo(e.cliente(id)!)!.codigo, isNull);
    });
    await t.pumpWidget(app(e));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull, reason: 'Lista de clientes');
    // Como en la web, la lista pasa por debajo de la barra inferior flotante: se desplaza antes de tocar.
    await t.drag(find.byType(ListView).first, const Offset(0, -400));
    await t.pumpAndSettle();
    await t.tap(find.text('RESTAURANTE EL BUEN SABOR S.A.C.'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull, reason: 'Detalle del cliente');
    expect(find.text('Detalle del cliente'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Deuda nueva'), 200, scrollable: find.byType(Scrollable).last);
    expect(find.text('Deuda nueva'), findsOneWidget);
    expect(find.text('Instalación inicial de cocina'), findsOneWidget);
    expect(t.takeException(), isNull, reason: 'Deudas del cliente');
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    for (final pestana in ['Resumen', 'Avisos', 'Auditoría', 'Ajustes']) {
      await t.tap(find.text(pestana).last);
      await t.pumpAndSettle();
      final error = t.takeException();
      expect(error, isNull, reason: 'Pantalla $pestana: $error');
    }
    await t.scrollUntilVisible(find.text('Usuarios y sesiones'), 200, scrollable: find.byType(Scrollable).last);
    expect(find.text('Usuarios y sesiones'), findsOneWidget);
    expect(find.textContaining('por enviar'), findsWidgets);
  });
}
