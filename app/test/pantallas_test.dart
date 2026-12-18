import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glp_control/datos/almacen.dart';
import 'package:glp_control/datos/api.dart';
import 'package:glp_control/datos/estado.dart';
import 'package:glp_control/datos/notificaciones.dart';
import 'package:glp_control/datos/servicios.dart';
import 'package:glp_control/pantallas/clientes.dart';
import 'package:glp_control/pantallas/formulario_cliente.dart';
import 'package:glp_control/pantallas/inicio.dart';
import 'package:glp_control/pantallas/login.dart';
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
  testWidgets('el trabajador ve la auditoría solo de movimientos y deudas', (t) async {
    await t.pumpWidget(app(await estadoSinConexion(rolTrabajador)));
    expect(find.text('Clientes'), findsWidgets);
    expect(find.text('Avisos'), findsNothing); // ya no es una pestaña
    await t.tap(find.text('Auditoría'));
    await t.pumpAndSettle();
    expect(find.text('Movimientos'), findsOneWidget);
    expect(find.text('Deudas'), findsOneWidget);
    expect(find.text('Sesión'), findsNothing);
    expect(find.text('Usuarios'), findsNothing);
  });

  testWidgets('el administrador sí ve la auditoría', (t) async {
    await t.pumpWidget(app(await estadoSinConexion(rolAdmin)));
    expect(find.text('Auditoría'), findsOneWidget);
  });

  testWidgets('sin conexión, la auditoría muestra los registros guardados y filtra aquí', (t) async {
    final e = await estadoSinConexion(rolAdmin);
    final hoy = DateTime.now().toUtc().toIso8601String();
    await e.guardarAuditoria([
      {'id': 7, 'fecha': hoy, 'tipo': 'movimiento', 'accion': 'Pago registrado', 'descripcion': 'DE-0001 · ROSA QUISPE', 'usuario_nombre': 'Lucía Paredes', 'cliente_id': 'c1'},
      {'id': 5, 'fecha': hoy, 'tipo': 'cliente', 'accion': 'Cliente creado', 'descripcion': 'JUAN PÉREZ', 'usuario_nombre': 'Admin', 'cliente_id': null},
    ]);
    await t.pumpWidget(app(e));
    await t.tap(find.text('Auditoría'));
    await t.pumpAndSettle();
    expect(find.text('Sin conexión · registros guardados en el celular'), findsOneWidget);
    expect(find.text('Pago registrado'), findsOneWidget);
    expect(find.text('Cliente creado'), findsOneWidget);
    await t.tap(find.descendant(of: find.byType(FilaFichas), matching: find.text('Clientes')));
    await t.pumpAndSettle();
    expect(find.text('Pago registrado'), findsNothing);
    expect(find.text('Cliente creado'), findsOneWidget);
  });

  testWidgets('sin conexión y sin nada guardado, la auditoría pide conexión', (t) async {
    await t.pumpWidget(app(await estadoSinConexion(rolAdmin)));
    await t.tap(find.text('Auditoría'));
    await t.pumpAndSettle();
    expect(find.text('La auditoría necesita conexión'), findsOneWidget);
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

  testWidgets('conceptos del movimiento por columnas, popover de saldo y menú sin perfil', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    await t.pumpWidget(app(await estadoSinConexion(rolAdmin)));
    await t.pumpAndSettle();
    await t.tap(find.text('ROSA QUISPE'));
    await t.pumpAndSettle();

    // Kebab: opciones del cliente, sin mini perfil; «Eliminar» solo con el cliente desactivado.
    await t.tap(find.byTooltip('Menú'));
    await t.pumpAndSettle();
    expect(find.text('Desactivar'), findsOneWidget);
    expect(find.textContaining('@lucia'), findsNothing);
    expect(find.text('Eliminar'), findsNothing);
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();

    // Tocar un movimiento muestra lo que se debía justo después de él.
    await t.tap(find.text('Debe efectivo'));
    await t.pumpAndSettle();
    expect(find.text('Saldo'), findsOneWidget);
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    expect(find.text('Saldo'), findsNothing);

    await t.tap(find.text('Nuevo movimiento'));
    await t.pumpAndSettle();
    expect(find.text('S/ 120.00'), findsOneWidget); // mini resumen en lugar de «Deuda DE-0001 · desde …»
    expect(find.text('Agregar concepto'), findsNothing);
    // Ningún concepto elegido de entrada.
    expect(find.widgetWithText(Campo, 'Importe'), findsNothing);
    expect(find.widgetWithText(Campo, 'Tipo de balón'), findsNothing);

    // Dos conceptos de la misma columna: importe y balones.
    await t.tap(find.text('Debe efectivo'));
    await t.tap(find.text('Debe balon(es)'));
    await t.pump();
    expect(find.widgetWithText(Campo, 'Importe'), findsOneWidget);
    expect(find.widgetWithText(Campo, 'Tipo de balón'), findsOneWidget);

    // Uno de la otra columna deja solo ese.
    await t.tap(find.text('Entrega balon(es)'));
    await t.pump();
    expect(find.widgetWithText(Campo, 'Importe'), findsNothing);
    expect(find.widgetWithText(Campo, 'Tipo de balón'), findsOneWidget);
    await t.tap(find.text('Pago efectivo'));
    await t.pump();
    expect(find.widgetWithText(Campo, 'Importe'), findsOneWidget);
    expect(find.widgetWithText(Campo, 'Tipo de balón'), findsOneWidget);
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
      final r = await e.registrarMovimiento(id, [const Detalle.dinero(deudaDinero, 8500000), const Detalle.balones(deudaBalon, '45', 3)], 'Instalación inicial de cocina');
      expect(r.enCola, isTrue);
      expect(contratoActivo(e.cliente(id)!)!.codigo, isNull);
      // Sin conexión el registro no espera el envío: se deja terminar el intento.
      await e.sincronizar();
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
    // La cabecera de la deuda ya no muestra su código («Deuda nueva» mientras no se envía).
    await t.scrollUntilVisible(find.text('Instalación inicial de cocina'), 200, scrollable: find.byType(Scrollable).last);
    expect(find.text('Deuda nueva'), findsNothing);
    expect(t.takeException(), isNull, reason: 'Deudas del cliente');
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    for (final pestana in ['Resumen', 'Auditoría', 'Ajustes']) {
      await t.tap(find.text(pestana).last);
      await t.pumpAndSettle();
      final error = t.takeException();
      expect(error, isNull, reason: 'Pantalla $pestana: $error');
      // Solo el detalle del cliente tiene menú kebab.
      expect(find.byTooltip('Menú'), findsNothing, reason: pestana);
    }
    expect(find.text('Usuarios y sesiones'), findsOneWidget);
    expect(find.text('Modo claro'), findsNothing); // el interruptor (sol/luna) está en la barra superior
    expect(find.textContaining('Los datos se guardan'), findsNothing);
    await t.scrollUntilVisible(find.text('Cerrar sesión'), 200, scrollable: find.byType(Scrollable).last);
    expect(find.text('Cerrar sesión'), findsOneWidget);
    expect(find.textContaining('por enviar'), findsWidgets);

    // Modo claro: se aplica, se guarda y toda la app se redibuja sin errores.
    addTearDown(() => Colores.usar(claro: false));
    await t.tap(find.byType(InterruptorTema));
    await t.pumpAndSettle();
    expect(Colores.claro, isTrue);
    expect(e.modoClaro, isTrue);
    expect(await e.almacen.leer('tema'), 'claro');
    for (final pestana in ['Clientes', 'Resumen', 'Auditoría', 'Ajustes']) {
      await t.tap(find.text(pestana).last);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: 'Modo claro · $pestana');
    }
  });

  test('notificación de movimiento: el cliente de título, un concepto por fila y el responsable, sin fecha ni códigos', () {
    final datos = {
      'cliente': 'ROSA QUISPE',
      'detalles': [const Detalle.dinero(deudaDinero, 4500).toJson(), const Detalle.balones(deudaBalon, '10', 2).toJson()],
      'responsable': 'Lucía Paredes',
      'fecha': DateTime.utc(2026, 12, 10, 15, 30).toIso8601String(),
    };
    expect(tituloNotificacion('movimiento', 'Movimiento registrado', datos), 'ROSA QUISPE');
    final texto = cuerpoNotificacion('movimiento', 'respaldo', datos);
    expect(texto.split('\n'), ['Debe efectivo S/ 45.00', 'Debe balon(es) 2 × 10 kg', 'Lucía Paredes']);
    expect(texto, isNot(contains('DE-')));
    expect(texto, isNot(contains('2026')));
    expect(tituloNotificacion('rechazo', 'Operación rechazada', null), 'Operación rechazada');
    expect(cuerpoNotificacion('rechazo', 'Texto del servidor', null), 'Texto del servidor');
  });

  testWidgets('atrás desde Resumen, Auditoría o Ajustes vuelve a Clientes', (t) async {
    await t.pumpWidget(app(await estadoSinConexion(rolAdmin)));
    for (final pestana in ['Resumen', 'Auditoría', 'Ajustes']) {
      await t.tap(find.text(pestana).last);
      await t.pumpAndSettle();
      expect(find.byType(PantallaClientes).hitTestable(), findsNothing, reason: pestana);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(PantallaClientes).hitTestable(), findsOneWidget, reason: pestana);
    }
  });

  testWidgets('el administrador mantiene pulsada una deuda saldada para eliminarla', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    final e = await estadoSinConexion(rolAdmin);
    await t.runAsync(() async {
      await e.registrarMovimiento('c1', [const Detalle.dinero(pagoDinero, 12000)], '');
      // Sin conexión el registro no espera el envío: se deja terminar el intento.
      await e.sincronizar();
    });
    await t.pumpWidget(app(e));
    await t.tap(find.text('Clientes sin deuda'));
    await t.pumpAndSettle();
    await t.tap(find.text('ROSA QUISPE'));
    await t.pumpAndSettle();
    await t.longPress(find.text('Saldada'));
    await t.pumpAndSettle();
    await t.tap(find.text('Eliminar deuda'));
    await t.pumpAndSettle();
    expect(find.text('¿Eliminar deuda saldada?'), findsOneWidget);
    await t.tap(find.text('Eliminar'));
    await t.pumpAndSettle();
    // El pago aún no se envió: no se elimina.
    expect(find.textContaining('sin enviar al servidor'), findsOneWidget);
  });

  testWidgets('login: logo y título centrados, sin ilustración ni saludo; la contraseña se puede ver con el ojo', (t) async {
    final almacen = AlmacenMemoria();
    final e = EstadoApp(
        almacen: almacen,
        api: Api('http://servidor', cliente: MockClient((_) => throw const SocketException('sin red'))),
        credenciales: CredencialesMemoria(),
        notificador: NotificadorMemoria());
    await e.cargar(servidorPorDefecto: 'http://servidor');
    await t.pumpWidget(ChangeNotifierProvider.value(value: e, child: MaterialApp(theme: temaGlp(), home: const PantallaLogin())));
    expect(find.text('GLP Control'), findsOneWidget);
    expect(find.text('¡Hola!'), findsNothing);
    expect(find.text('Control de deudas de dinero y balones'), findsNothing);
    expect(t.takeException(), isNull);

    TextField clave() => t.widget<TextField>(find.byType(TextField).at(1));
    expect(clave().obscureText, isTrue);
    await t.tap(find.bySemanticsLabel('Ver contraseña'));
    await t.pump();
    expect(clave().obscureText, isFalse);
    await t.tap(find.bySemanticsLabel('Ocultar contraseña'));
    await t.pump();
    expect(clave().obscureText, isTrue);
  });

  testWidgets('Ajustes: reporte PDF solo para administradores', (t) async {
    for (final (rol, ve) in [(rolAdmin, true), (rolTrabajador, false)]) {
      await t.pumpWidget(app(await estadoSinConexion(rol)));
      await t.tap(find.text('Ajustes').last);
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.text('Cerrar sesión'), 200, scrollable: find.byType(Scrollable).last);
      expect(find.text('Imprimir reporte de deudas'), ve ? findsOneWidget : findsNothing, reason: rol);
    }
  });

  testWidgets('búsqueda sin resultados: ofrece agregar el cliente con lo buscado', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    await t.pumpWidget(app(await estadoSinConexion(rolTrabajador)));
    await t.enterText(find.byType(TextField).first, 'juan perez');
    await t.pumpAndSettle();
    expect(find.text('Sin resultados'), findsOneWidget);
    await t.tap(find.text('Agregar cliente'));
    await t.pumpAndSettle();
    expect(find.text('Nuevo cliente'), findsWidgets);
    expect(find.widgetWithText(TextField, 'JUAN PEREZ'), findsOneWidget);
    expect(t.takeException(), isNull);

    // Un número de 8 dígitos llega como DNI.
    expect(PantallaFormularioCliente.desdeBusqueda('45781236').tipoInicial, 'DNI');
    expect(PantallaFormularioCliente.desdeBusqueda('20512345678').tipoInicial, 'RUC');
  });

  testWidgets('filtros de clientes: balones, dinero y más de 3 días se suman', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    await t.pumpWidget(app(await estadoSinConexion(rolTrabajador)));
    await t.pumpAndSettle();
    // ROSA QUISPE debe solo dinero desde hace 3 días (y unos instantes).
    expect(find.text('ROSA QUISPE'), findsOneWidget);
    await t.tap(find.text('Balones'));
    await t.pumpAndSettle();
    expect(find.text('ROSA QUISPE'), findsNothing);
    expect(find.text('Clientes sin deuda'), findsNothing);
    await t.tap(find.text('Dinero'));
    await t.pumpAndSettle();
    expect(find.text('ROSA QUISPE'), findsOneWidget);
    await t.tap(find.text('Más de 3 días'));
    await t.pumpAndSettle();
    expect(find.text('ROSA QUISPE'), findsOneWidget);
    // Los filtros se suman: con «Balones» + «Más de 3 días» aparece por la antigüedad.
    await t.tap(find.text('Dinero'));
    await t.pumpAndSettle();
    expect(find.text('ROSA QUISPE'), findsOneWidget);
    await t.tap(find.text('Balones'));
    await t.pumpAndSettle();
    expect(find.text('ROSA QUISPE'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('con el teclado abierto se ocultan la barra inferior y el botón de agregar', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    await t.pumpWidget(app(await estadoSinConexion(rolTrabajador)));
    await t.pumpAndSettle();
    expect(find.byType(NavegacionInferior), findsOneWidget);
    expect(find.byType(BotonFlotante), findsOneWidget);
    t.view.viewInsets = const FakeViewPadding(bottom: 800);
    await t.pumpAndSettle();
    expect(find.byType(NavegacionInferior), findsNothing);
    expect(find.byType(BotonFlotante), findsNothing);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(find.byType(NavegacionInferior), findsOneWidget);
    expect(find.byType(BotonFlotante), findsOneWidget);
  });
}
