import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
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
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// App con sesión iniciada, sin conexión y un cliente con deuda.
const utf8Json = {'content-type': 'application/json; charset=utf-8'};

/// Con [servidor], las peticiones van a ese cliente HTTP falso en vez de fallar por falta de red.
Future<EstadoApp> estadoSinConexion(String rol, {http.Client? servidor}) async {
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
  final e = EstadoApp(almacen: almacen, api: Api('http://servidor', cliente: servidor ?? sinRed), credenciales: credenciales, notificador: NotificadorMemoria());
  await e.cargar(servidorPorDefecto: 'http://servidor');
  return e;
}

Widget app(EstadoApp e) => ChangeNotifierProvider.value(value: e, child: MaterialApp(theme: temaGlp(), home: const PantallaInicio()));

/// El kebab de la barra superior (cada movimiento tiene además el suyo, pequeño).
final kebabCliente = find.byWidgetPredicate((w) => w is MenuKebab && !w.pequeno);
final kebabMovimiento = find.byWidgetPredicate((w) => w is MenuKebab && w.pequeno);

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

  testWidgets('el check de los clientes sin deuda va pegado a la derecha', (t) async {
    final e = await estadoSinConexion(rolAdmin);
    await e.almacen.guardarClientes([Cliente(id: 'c2', nombre: 'ANA', creadoEn: DateTime.utc(2026, 1, 1)).toJson()]);
    await e.cargar(servidorPorDefecto: 'http://servidor');
    await t.pumpWidget(app(e));
    await t.pumpAndSettle();
    final abrir = find.textContaining('sin deuda');
    if (abrir.evaluate().isNotEmpty) {
      await t.tap(abrir.first);
      await t.pumpAndSettle();
    }
    final fila = t.getRect(find.ancestor(of: find.text('ANA'), matching: find.byType(InkWell)).first);
    final marca = t.getRect(find.byType(MarcaSaldado));
    expect(fila.right - marca.right, 12); // el relleno derecho de la fila
  });

  testWidgets('atrás y kebab: sin texto al mantenerlos pulsados; la tinta del kebab tiene su propia capa', (t) async {
    await t.pumpWidget(app(await estadoSinConexion(rolAdmin)));
    await t.tap(find.text('ROSA QUISPE'));
    await t.pumpAndSettle();
    final kebab = kebabCliente;
    final atras = find.byWidgetPredicate((w) => w is BotonIcono && w.icono == Ic.back);
    // El InkWell del menú pinta en un Material transparente propio (sobre el fondo de la barra).
    final tinta = find.descendant(of: kebab, matching: find.byType(InkWell)).first;
    final capa = t.widget<Material>(find.ancestor(of: tinta, matching: find.byType(Material)).first);
    expect(capa.type, MaterialType.transparency);

    expect(find.ancestor(of: atras, matching: find.byType(Tooltip)), findsNothing);
    expect(find.descendant(of: kebab, matching: find.byWidgetPredicate((w) => w is Tooltip && w.message != '')), findsNothing);
    final gesto = await t.startGesture(t.getCenter(atras));
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Back'), findsNothing);
    await gesto.cancel();
    await t.longPress(kebab);
    await t.pumpAndSettle();
    expect(find.text('Menú'), findsNothing);
    expect(find.text('Back'), findsNothing);
  });

  testWidgets('detalle: sin documento bajo el nombre, solo el nombre abre los datos y el trabajador no desactiva', (t) async {
    await t.pumpWidget(app(await estadoSinConexion(rolTrabajador)));
    await t.tap(find.text('ROSA QUISPE'));
    await t.pumpAndSettle();
    expect(find.textContaining('45781236'), findsNothing);

    await t.tap(kebabCliente);
    await t.pumpAndSettle();
    expect(find.text('Ver datos'), findsOneWidget);
    expect(find.text('Desactivar'), findsNothing);
    await t.tapAt(const Offset(5, 300)); // cierra el menú
    await t.pumpAndSettle();

    // Tocar el saldo de la tarjeta no abre nada; el nombre sí.
    await t.tap(find.text('S/ 120.00'));
    await t.pumpAndSettle();
    expect(find.text('Documento'), findsNothing);
    await t.tap(find.text('ROSA QUISPE'));
    await t.pumpAndSettle();
    expect(find.text('Documento'), findsOneWidget);
    expect(find.text('Cliente desde'), findsNothing);
    expect(find.textContaining('45781236'), findsOneWidget);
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
    // Sin aviso de copia, sin contador y sin el código de la deuda.
    expect(find.textContaining('registros guardados'), findsNothing);
    expect(find.textContaining('registro'), findsNothing);
    expect(find.textContaining('DE-0001'), findsNothing);
    expect(find.text('ROSA QUISPE'), findsOneWidget);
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

  testWidgets('si al refrescar el servidor falla, la auditoría sigue mostrando lo guardado', (t) async {
    var falla = false;
    final hoy = DateTime.now().toUtc().toIso8601String();
    final servidor = MockClient((r) async {
      if (r.url.path != '/auditoria') throw const SocketException('solo auditoría');
      if (falla) return http.Response('{"error":"Error interno."}', 500);
      return http.Response(
          jsonEncode({
            'registros': [
              {'id': 7, 'fecha': hoy, 'tipo': 'movimiento', 'accion': 'Pago registrado', 'descripcion': 'DE-0001 · ROSA QUISPE', 'usuario_nombre': 'Lucía Paredes', 'cliente_id': 'c1'},
            ],
            'hay_mas': false,
          }),
          200,
          headers: utf8Json);
    });
    final e = await estadoSinConexion(rolAdmin, servidor: servidor);
    await t.pumpWidget(app(e));
    await t.tap(find.text('Auditoría'));
    await t.pumpAndSettle();
    expect(find.text('Pago registrado'), findsOneWidget);

    falla = true;
    await t.fling(find.text('Pago registrado'), const Offset(0, 400), 1000);
    await t.pumpAndSettle();
    expect(find.text('Pago registrado'), findsOneWidget);
  });

  test('volver a entrar con el mismo usuario conserva la auditoría guardada; cerrar sesión la borra', () async {
    final e = await estadoSinConexion(rolAdmin,
        servidor: MockClient((r) async => r.url.path == '/auth/login'
            ? http.Response('{"token":"t2","usuario":{"id":"u1","usuario":"lucia","nombre":"Lucía Paredes","rol":"admin","activo":true}}', 200, headers: utf8Json)
            : throw const SocketException('sin red')));
    await e.guardarAuditoria([
      {'id': 3, 'fecha': '2026-12-18T10:00:00Z', 'tipo': 'movimiento', 'accion': 'Pago registrado', 'descripcion': 'X', 'usuario_nombre': 'Lucía Paredes'},
    ]);
    await e.iniciarSesion('http://servidor', 'lucia', '1234');
    expect(await e.auditoriaGuardada(), hasLength(1));
    await e.cerrarSesion();
    expect(await e.auditoriaGuardada(), isEmpty);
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

    // Pago mayor que la deuda: se permite y el saldo queda negativo.
    await t.tap(find.text('Pago efectivo'));
    await t.pump();
    final importe = find.descendant(of: find.widgetWithText(Campo, 'Importe'), matching: find.byType(TextField));
    await t.enterText(importe, '150');
    await t.tap(find.text('Guardar movimiento'));
    await t.pumpAndSettle();
    expect(find.text('¿Registrar movimiento?'), findsOneWidget);
    await t.runAsync(() async {
      await t.tap(find.text('Confirmar'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await t.pumpAndSettle();

    expect(e.enCola, hasLength(1));
    expect(saldoCliente(e.cliente('c1')!).dinero, -3000);
    expect(find.text('− S/ 30.00'), findsOneWidget);
    expect(find.byType(PuntoPendiente), findsWidgets);
    expect(find.text('Sin enviar'), findsNothing);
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
    await t.tap(kebabCliente);
    await t.pumpAndSettle();
    expect(find.text('Desactivar'), findsOneWidget);
    expect(find.textContaining('@lucia'), findsNothing);
    expect(find.text('Eliminar'), findsNothing);
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();

    // Encabezado de la deuda activa: solo la fecha de inicio, sin hora ni antigüedad.
    expect(find.byWidgetPredicate((w) => w is Text && RegExp(r'^Inicio [^:]+$').hasMatch(w.data ?? '')), findsOneWidget);

    // Tocar un movimiento muestra lo que se debía justo después de él.
    await t.tap(find.text('Debe efectivo'));
    await t.pumpAndSettle();
    final saldo = find.byKey(const ValueKey('saldo-movimiento'));
    expect(saldo, findsOneWidget);
    expect(find.text('Saldo'), findsNothing);
    for (final b in balones) {
      expect(find.descendant(of: saldo, matching: find.text(b.etiqueta)), findsOneWidget);
    }
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    expect(saldo, findsNothing);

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
      // Cliente nuevo sin conexión con una deuda nueva (punto de «Sin enviar» y «Deuda nueva»).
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
    await t.tap(find.byWidgetPredicate((w) => w is BotonIcono && w.icono == Ic.back));
    await t.pumpAndSettle();
    for (final pestana in ['Resumen', 'Auditoría', 'Ajustes']) {
      await t.tap(find.text(pestana).last);
      await t.pumpAndSettle();
      final error = t.takeException();
      expect(error, isNull, reason: 'Pantalla $pestana: $error');
      // Solo el detalle del cliente tiene menú kebab.
      expect(find.byType(MenuKebab), findsNothing, reason: pestana);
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
    expect(find.text('Saldada'), findsNothing); // solo el punto gris
    await t.longPress(find.textContaining(RegExp(r'^Fin ')));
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

  testWidgets('Ajustes: botón del ahorro de batería solo si restringe la app, sin texto de aviso, y abre sus ajustes', (t) async {
    t.view.physicalSize = const Size(720, 1400);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    const canal = MethodChannel('glp/sistema');
    final llamadas = <String>[];
    for (final libre in [false, true]) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (llamada) async {
        llamadas.add(llamada.method);
        return llamada.method == 'sinRestriccionBateria' ? libre : null;
      });
      await t.pumpWidget(const SizedBox()); // sin reutilizar el estado de la vuelta anterior
      await t.pumpWidget(app(await estadoSinConexion(rolTrabajador)));
      await t.tap(find.text('Ajustes').last);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final boton = find.text('Quitar restricción de batería');
      expect(boton, libre ? findsNothing : findsOneWidget, reason: 'libre: $libre');
      expect(find.textContaining('El ahorro de batería limita'), findsNothing);
      if (!libre) {
        // La barra inferior flotante tapa el final de la lista: se desplaza hasta el último botón.
        await t.scrollUntilVisible(find.text('Cerrar sesión'), 200, scrollable: find.byType(Scrollable).last);
        await t.pumpAndSettle();
        await t.tap(boton);
        await t.pump();
        expect(llamadas, contains('abrirAjustesApp'));
      }
    }
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null);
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

  testWidgets('cada movimiento tiene su kebab con Editar y Eliminar; eliminar recalcula la deuda', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    // El servidor falso solo responde al DELETE: devuelve el cliente sin su única deuda.
    final borrados = <String>[];
    final servidor = MockClient((req) async {
      if (req.method != 'DELETE') throw const SocketException('sin red');
      borrados.add(req.url.path);
      final sinDeudas = Cliente(id: 'c1', nombre: 'ROSA QUISPE', creadoEn: DateTime.utc(2026, 1, 1), tipoDoc: 'DNI', numDoc: '45781236');
      return http.Response(jsonEncode({'cliente': sinDeudas.toJson(), 'reabierta': false, 'saldada': false, 'deuda_eliminada': true}), 200, headers: utf8Json);
    });
    final e = await estadoSinConexion(rolTrabajador, servidor: servidor);
    await t.pumpWidget(app(e));
    await t.pumpAndSettle();
    await t.tap(find.text('ROSA QUISPE'));
    await t.pumpAndSettle();

    // Un kebab por movimiento, a la derecha de la fila de fecha y responsable.
    expect(kebabMovimiento, findsOneWidget);
    expect(t.getTopRight(kebabMovimiento).dx, greaterThan(t.getTopRight(find.text('Lucía Paredes')).dx));
    // El monto termina donde empieza el kebab (con su pequeña separación).
    final finMonto = t.getTopRight(find.text('+ S/ 120.00')).dx;
    expect(finMonto, lessThanOrEqualTo(t.getTopLeft(kebabMovimiento).dx));
    expect(finMonto, greaterThan(t.getTopLeft(kebabMovimiento).dx - 6));
    await t.tap(kebabMovimiento);
    await t.pumpAndSettle();
    expect(find.text('Editar'), findsOneWidget);
    expect(find.text('Eliminar'), findsOneWidget);
    // Una línea divisora separa Editar de Eliminar.
    final linea = find.byWidgetPredicate((w) => w is Container && w.constraints == const BoxConstraints.tightFor(height: 1));
    expect(linea, findsOneWidget);
    expect(t.getCenter(linea).dy, inExclusiveRange(t.getCenter(find.text('Editar')).dy, t.getCenter(find.text('Eliminar')).dy));
    await t.tap(find.text('Eliminar'));
    await t.pumpAndSettle();
    expect(find.text('¿Eliminar movimiento?'), findsOneWidget);
    // Solo la pregunta y los botones, sin texto debajo.
    expect(find.textContaining('No se puede deshacer'), findsNothing);
    await t.runAsync(() async {
      await t.tap(find.text('Eliminar'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await t.pumpAndSettle();
    expect(borrados, ['/clientes/c1/movimientos/m1']);
    expect(find.text('Movimiento eliminado · deuda eliminada'), findsOneWidget);
    expect(find.text('Sin deudas'), findsOneWidget);
    expect(kebabMovimiento, findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('editar desde el kebab abre el formulario con los conceptos del movimiento', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    final e = await estadoSinConexion(rolTrabajador);
    await t.runAsync(() async {
      await e.registrarMovimiento('c1', [const Detalle.dinero(pagoDinero, 2000)], '');
      await e.sincronizar();
    });
    await t.pumpWidget(app(e));
    await t.pumpAndSettle();
    await t.tap(find.text('ROSA QUISPE'));
    await t.pumpAndSettle();
    // El pago sin enviar no tiene menú; el primer movimiento (ya no es el último) sí.
    expect(kebabMovimiento, findsOneWidget);
    await t.tap(kebabMovimiento);
    await t.pumpAndSettle();
    await t.tap(find.text('Editar'));
    await t.pumpAndSettle();
    expect(find.text('Modificar movimiento'), findsWidgets);
    expect(find.widgetWithText(TextField, '120.00'), findsOneWidget);
  });

  testWidgets('al buscar se vuelve a «Todos» y la «x» también', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    await t.pumpWidget(app(await estadoSinConexion(rolTrabajador)));
    await t.pumpAndSettle();
    bool elegida(String texto) => t.widget<Ficha>(find.widgetWithText(Ficha, texto)).seleccionada;
    expect(elegida('Todos'), isTrue);

    await t.tap(find.text('Solo balones'));
    await t.pumpAndSettle();
    expect(elegida('Todos'), isFalse);
    expect(find.text('ROSA QUISPE'), findsNothing);
    await t.enterText(find.byType(TextField).first, 'rosa');
    await t.pumpAndSettle();
    expect(elegida('Solo balones'), isFalse);
    expect(elegida('Todos'), isTrue);
    expect(find.text('ROSA QUISPE'), findsOneWidget);

    // Durante la búsqueda se puede volver a elegir; seguir escribiendo no lo quita.
    await t.ensureVisible(find.text('Solo dinero'));
    await t.pumpAndSettle();
    await t.tap(find.text('Solo dinero'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'rosa q');
    await t.pumpAndSettle();
    expect(elegida('Solo dinero'), isTrue);

    await t.tap(find.byTooltip('Limpiar búsqueda'));
    await t.pumpAndSettle();
    expect(elegida('Solo dinero'), isFalse);
    expect(elegida('Todos'), isTrue);
    expect(find.text('Clientes sin deuda'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('filtros de clientes: uno solo a la vez y excluyentes', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    final e = await estadoSinConexion(rolTrabajador);
    Cliente conDeuda(String id, String nombre, List<Detalle> detalles, int dias) {
      final c = Cliente(id: id, nombre: nombre, creadoEn: DateTime.utc(2026, 1, 1));
      aplicarMovimiento(
        c,
        Movimiento(id: 'm$id', fecha: DateTime.now().toUtc().subtract(Duration(days: dias)), responsable: 'Ana', detalles: detalles, orden: 1),
        nuevoContrato: () => Contrato(id: 'k$id', codigo: 'DE-000$id', creadoEn: DateTime.utc(2026, 1, 1), creadoPor: 'Ana'),
      );
      return c;
    }

    await e.almacen.guardarClientes([
      ...e.clientes,
      conDeuda('2', 'BODEGA AMBOS', [const Detalle.dinero(deudaDinero, 500), const Detalle.balones(deudaBalon, '10', 1)], 5),
      conDeuda('3', 'TIENDA BALONES', [const Detalle.balones(deudaBalon, '10', 2)], 1),
      Cliente(id: '4', nombre: 'ANA SIN DEUDA', creadoEn: DateTime.utc(2026, 1, 1)),
    ].map((c) => c.toJson()).toList());
    await e.cargar(servidorPorDefecto: 'http://servidor');
    await t.pumpWidget(app(e));
    await t.pumpAndSettle();
    // ROSA QUISPE debe solo dinero desde hace 3 días (y unos instantes).
    // Una sola fila de filtros: los cuatro a la misma altura y sin barra de desplazamiento.
    final alturas = {for (final f in ['Todos', 'Solo balones', 'Solo dinero', 'Más de 3 días']) t.getCenter(find.text(f)).dy};
    expect(alturas, hasLength(1));
    expect(find.descendant(of: find.byType(FilaFichas), matching: find.byType(RawScrollbar)), findsNothing);
    Future<List<bool>> visibles(String filtro) async {
      // Si no caben en el ancho, la fila se desplaza en horizontal.
      await t.ensureVisible(find.text(filtro));
      await t.pumpAndSettle();
      await t.tap(find.text(filtro));
      await t.pumpAndSettle();
      expect(t.widget<Ficha>(find.widgetWithText(Ficha, filtro)).seleccionada, isTrue);
      expect(find.byWidgetPredicate((w) => w is Ficha && w.seleccionada), findsOneWidget, reason: 'un solo filtro elegido');
      return [for (final n in ['ROSA QUISPE', 'BODEGA AMBOS', 'TIENDA BALONES']) find.text(n).evaluate().isNotEmpty];
    }

    expect(await visibles('Solo balones'), [false, false, true]);
    expect(find.text('Clientes sin deuda'), findsNothing);
    expect(await visibles('Solo dinero'), [true, false, false]);
    expect(await visibles('Más de 3 días'), [true, true, false]);
    expect(await visibles('Todos'), [true, true, true]);
    expect(find.text('Clientes sin deuda'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('deslizar hacia abajo refresca sin animación', (t) async {
    var veces = 0;
    await t.pumpWidget(ChangeNotifierProvider.value(
      value: await estadoSinConexion(rolTrabajador),
      child: MaterialApp(
        theme: temaGlp(),
        home: Pantalla(titulo: 'Prueba', sincronizacion: false, alRefrescar: () async => veces++, hijos: const [Text('fila')]),
      ),
    ));
    await t.drag(find.text('fila'), const Offset(0, 300));
    await t.pump();
    expect(find.byType(RefreshIndicator), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(veces, 1);
    await t.pumpAndSettle();
    // Un deslizamiento corto o hacia arriba no refresca.
    await t.drag(find.text('fila'), const Offset(0, 40));
    await t.drag(find.text('fila'), const Offset(0, -300));
    await t.pumpAndSettle();
    expect(veces, 1);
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
