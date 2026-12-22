import 'package:glp_dominio/glp_dominio.dart';
import 'package:test/test.dart';

Cliente nuevoCliente() => Cliente(id: 'c1', nombre: 'ROSA', creadoEn: DateTime.utc(2026, 1, 1));

var _n = 0;
Movimiento mov(List<Detalle> d, {int? orden}) =>
    Movimiento(id: 'm${++_n}', fecha: DateTime.utc(2026, 1, 1).add(Duration(hours: _n)), responsable: 'Ana', detalles: d, orden: orden ?? _n);

Contrato contrato() => Contrato(id: 'k${++_n}', creadoEn: DateTime.utc(2026, 1, 1), creadoPor: 'Ana');

ResultadoMovimiento registrar(Cliente c, List<Detalle> d) {
  final chk = comprobarMovimiento(c, d, '');
  expect(chk.ok, isTrue, reason: chk.error);
  return aplicarMovimiento(c, mov(d), nuevoContrato: contrato);
}

void main() {
  test('formato de soles', () {
    expect(formatoSoles(0), 'S/ 0.00');
    expect(formatoSoles(123456789), 'S/ 1,234,567.89');
    expect(formatoSoles(-500), '− S/ 5.00');
    expect(leerSoles('50'), 5000);
    expect(leerSoles('50,5'), 5050);
    expect(leerSoles('0.05'), 5);
    expect(leerSoles('1.234'), isNull);
    expect(leerSoles('abc'), isNull);
  });

  test('antigüedad', () {
    final base = DateTime(2026, 1, 10, 9);
    expect(antiguedad(base, base.add(const Duration(seconds: 30))), 'Recién iniciado');
    expect(antiguedad(base, base.add(const Duration(hours: 3))), '3 horas');
    expect(antiguedad(base, DateTime(2026, 1, 13, 10)), '3 días');
    expect(antiguedad(base, DateTime(2026, 1, 26, 10)), '2 semanas y 2 días');
    expect(antiguedad(base, DateTime(2026, 2, 15, 10)), '1 mes y 5 días');
    expect(antiguedad(base, DateTime(2027, 3, 10, 10)), '1 año y 2 meses');
  });

  test('una deuda nueva se abre con la primera deuda y se salda en cero', () {
    final c = nuevoCliente();
    expect(comprobarMovimiento(c, [const Detalle.dinero(pagoDinero, 100)], '').ok, isFalse);

    final r1 = registrar(c, [const Detalle.dinero(deudaDinero, 5000), const Detalle.balones(deudaBalon, '10', 2)]);
    expect(r1.deudaAbierta, isTrue);
    expect(saldoCliente(c).dinero, 5000);
    expect(saldoCliente(c).balones['10'], 2);

    final r2 = registrar(c, [const Detalle.dinero(pagoDinero, 5000), const Detalle.balones(entregaBalon, '10', 2)]);
    expect(r2.deudaAbierta, isFalse);
    expect(r2.deudaSaldada, isTrue);
    expect(contratoActivo(c), isNull);

    final r3 = registrar(c, [const Detalle.balones(deudaBalon, '45', 1)]);
    expect(r3.deudaAbierta, isTrue);
    expect(c.contratos, hasLength(2));
  });

  test('los saldos pueden quedar negativos y la deuda sigue activa', () {
    final c = nuevoCliente();
    registrar(c, [const Detalle.dinero(deudaDinero, 1000), const Detalle.balones(deudaBalon, '5', 1)]);
    final pago = registrar(c, [const Detalle.dinero(pagoDinero, 1500), const Detalle.balones(entregaBalon, '10', 1)]);
    expect(pago.deudaSaldada, isFalse);
    expect(saldoCliente(c).dinero, -500);
    expect(saldoCliente(c).balones, {'5': 1, '10': -1, '45': 0});
    expect(situacion(c).conDeuda, isTrue);

    // Vuelve a cero (aunque sea desde negativo): la deuda se salda.
    final cierre = registrar(c, [const Detalle.dinero(deudaDinero, 500), const Detalle.balones(deudaBalon, '10', 1)]);
    expect(cierre.deudaSaldada, isFalse);
    expect(registrar(c, [const Detalle.balones(entregaBalon, '5', 1)]).deudaSaldada, isTrue);
    expect(contratoActivo(c), isNull);
  });

  test('conceptos: uno o dos, distintos y del mismo lado', () {
    final c = nuevoCliente();
    registrar(c, [const Detalle.dinero(deudaDinero, 1000), const Detalle.balones(deudaBalon, '5', 1)]);
    expect(comprobarMovimiento(c, [const Detalle.dinero(pagoDinero, 500), const Detalle.balones(entregaBalon, '5', 1)], '').ok, isTrue);
    expect(comprobarMovimiento(c, [const Detalle.dinero(deudaDinero, 500), const Detalle.dinero(pagoDinero, 500)], '').error, combinacionNoValida);
    expect(comprobarMovimiento(c, [const Detalle.dinero(deudaDinero, 500), const Detalle.balones(entregaBalon, '5', 1)], '').error, combinacionNoValida);
    expect(comprobarMovimiento(c, [const Detalle.balones(deudaBalon, '5', 1), const Detalle.balones(deudaBalon, '10', 1)], '').error,
        contains('una sola vez'));
    expect(comprobarMovimiento(c, [
      const Detalle.dinero(deudaDinero, 1),
      const Detalle.balones(deudaBalon, '5', 1),
      const Detalle.balones(deudaBalon, '10', 1),
    ], '').error, contains('como máximo'));
  });

  test('saldo hasta un movimiento y eliminación de clientes', () {
    final c = nuevoCliente();
    final r1 = registrar(c, [const Detalle.dinero(deudaDinero, 1000), const Detalle.balones(deudaBalon, '10', 2)]);
    registrar(c, [const Detalle.dinero(pagoDinero, 400)]);
    final hasta = saldoHasta(r1.contrato, r1.movimiento.id);
    expect(hasta.dinero, 1000);
    expect(hasta.balones['10'], 2);
    expect(saldoCliente(c).dinero, 600);

    expect(comprobarEliminacion(c), contains('desactivados'));
  });

  test('reporte: solo clientes con deuda, por tiempo de deuda, con responsable y totales', () {
    final zoila = Cliente(id: 'z', nombre: 'ZOILA', creadoEn: DateTime.utc(2026, 1, 1));
    final ana = Cliente(id: 'a', nombre: 'ÁNGEL', creadoEn: DateTime.utc(2026, 1, 1));
    final sinDeuda = Cliente(id: 's', nombre: 'BETO', creadoEn: DateTime.utc(2026, 1, 1));
    registrar(ana, [const Detalle.balones(deudaBalon, '45', 1)]);
    registrar(zoila, [const Detalle.dinero(deudaDinero, 5000), const Detalle.balones(deudaBalon, '10', 2)]);
    registrar(zoila, [const Detalle.dinero(pagoDinero, 1000)]);
    final beto = Cliente(id: 'b', nombre: 'BETO', creadoEn: DateTime.utc(2026, 1, 1));
    registrar(sinDeuda, [const Detalle.dinero(deudaDinero, 500)]);
    registrar(sinDeuda, [const Detalle.dinero(pagoDinero, 500)]);

    registrar(beto, [const Detalle.dinero(deudaDinero, 300)]);

    // El que lleva más tiempo desde su último movimiento va primero (en orden alfabético BETO iría segundo).
    final r = reporteDeudas([zoila, sinDeuda, beto, ana]);
    expect([for (final f in r.filas) f.cliente.nombre], ['ÁNGEL', 'ZOILA', 'BETO']);
    expect(r.clientes, 3);
    expect(r.total.dinero, 4300);
    expect(r.total.balones, {'5': 0, '10': 2, '45': 1});
    expect(r.filas[1].responsable, 'Ana');
    expect(r.filas[1].ultimoMovimientoEn, ultimoMovimiento(zoila)!.fecha);
  });

  test('filtros de la lista: balones, dinero y más de 3 días, combinables y no exclusivos', () {
    final ahora = DateTime.utc(2026, 1, 1).add(const Duration(days: 10));
    Situacion sit(int dinero, int balones, int diasAtras) =>
        Situacion(null, Saldo(dinero, {'10': balones}), diasAtras < 0 ? null : ahora.subtract(Duration(days: diasAtras, minutes: 1)), false);
    final soloBalones = sit(0, 2, 1), soloDinero = sit(500, 0, 5), ambos = sit(500, 1, 5), sinDeuda = sit(0, 0, -1);
    // Saldos negativos (a favor del cliente) también cuentan.
    expect(const FiltrosDeuda(soloDinero: true).acepta(sit(-500, 0, 1), ahora), isTrue);
    expect(const FiltrosDeuda(soloBalones: true).acepta(sit(0, -1, 1), ahora), isTrue);
    expect(const FiltrosDeuda(soloBalones: true).acepta(sit(-500, 0, 1), ahora), isFalse);

    expect(const FiltrosDeuda().acepta(sinDeuda, ahora), isTrue);
    const b = FiltrosDeuda(soloBalones: true);
    expect([soloBalones, soloDinero, ambos, sinDeuda].map((s) => b.acepta(s, ahora)), [true, false, true, false]);
    const d = FiltrosDeuda(soloDinero: true);
    expect([soloBalones, soloDinero, ambos, sinDeuda].map((s) => d.acepta(s, ahora)), [false, true, true, false]);
    const v = FiltrosDeuda(antiguos: true);
    expect([soloBalones, soloDinero, ambos, sinDeuda].map((s) => v.acepta(s, ahora)), [false, true, true, false]);
    // Los filtros activos se suman: basta con cumplir uno.
    expect([soloBalones, soloDinero, ambos].map((s) => b.copiar(soloDinero: true).acepta(s, ahora)), [true, true, true]);
    expect([soloBalones, soloDinero, ambos].map((s) => b.copiar(antiguos: true).acepta(s, ahora)), [true, true, true]);
    final recienteDinero = sit(500, 0, 1);
    expect(b.copiar(antiguos: true).acepta(recienteDinero, ahora), isFalse);
    expect(d.copiar(antiguos: true).acepta(soloBalones, ahora), isFalse);
    // Justo 3 días no es «más de 3 días».
    expect(v.acepta(Situacion(null, Saldo(500), ahora.subtract(const Duration(days: 3)), false), ahora), isFalse);
  });

  test('solo se eliminan deudas saldadas', () {
    final c = nuevoCliente();
    registrar(c, [const Detalle.dinero(deudaDinero, 1000)]);
    registrar(c, [const Detalle.dinero(pagoDinero, 1000)]);
    registrar(c, [const Detalle.dinero(deudaDinero, 500)]);
    final saldada = c.contratos.firstWhere((k) => !k.activo);
    final activa = c.contratos.firstWhere((k) => k.activo);
    expect(comprobarEliminacionContrato(c, saldada.id), isNull);
    expect(comprobarEliminacionContrato(c, activa.id), contains('saldadas'));
    expect(comprobarEliminacionContrato(c, 'otra'), contains('no existe'));
  });

  test('cualquier movimiento se modifica y puede reabrir o saldar la deuda', () {
    final c = nuevoCliente();
    final r1 = registrar(c, [const Detalle.dinero(deudaDinero, 1000)]);
    final r2 = registrar(c, [const Detalle.dinero(pagoDinero, 1000)]);
    expect(r2.deudaSaldada, isTrue);

    // Un movimiento que no es el último: la deuda saldada se reabre.
    final chk1 = comprobarEdicion(c, r1.movimiento.id, [const Detalle.dinero(deudaDinero, 2000)], '');
    expect(chk1.ok, isTrue, reason: chk1.error);
    final e1 = aplicarEdicion(chk1.ubicacion!, [const Detalle.dinero(deudaDinero, 2000)], '', usuario: 'Ana', fecha: DateTime.utc(2026, 2, 1));
    expect(e1.reabierta, isTrue);
    expect(saldoCliente(c).dinero, 1000);

    // Pagar de más al modificar deja el saldo negativo.
    final chk2 = comprobarEdicion(c, r2.movimiento.id, [const Detalle.dinero(pagoDinero, 2500)], '');
    expect(chk2.ok, isTrue, reason: chk2.error);
    final e2 = aplicarEdicion(chk2.ubicacion!, [const Detalle.dinero(pagoDinero, 2500)], '', usuario: 'Ana', fecha: DateTime.utc(2026, 2, 1));
    expect(e2.saldada, isFalse);
    expect(saldoCliente(c).dinero, -500);

    // Volver a cero salda la deuda.
    final chk3 = comprobarEdicion(c, r1.movimiento.id, [const Detalle.dinero(deudaDinero, 2500)], '');
    expect(aplicarEdicion(chk3.ubicacion!, [const Detalle.dinero(deudaDinero, 2500)], '', usuario: 'Ana', fecha: DateTime.utc(2026, 2, 1)).saldada, isTrue);

    // Reabrir una deuda saldada cuando ya hay otra activa no se puede.
    registrar(c, [const Detalle.dinero(deudaDinero, 300)]);
    expect(comprobarEdicion(c, r1.movimiento.id, [const Detalle.dinero(deudaDinero, 100)], '').error, contains('deuda activa'));
    expect(comprobarEdicion(c, 'otro', [const Detalle.dinero(deudaDinero, 100)], '').error, contains('no existe'));
  });

  test('cualquier movimiento se elimina: recalcula, reabre, salda o elimina la deuda vacía', () {
    final c = nuevoCliente();
    final r1 = registrar(c, [const Detalle.dinero(deudaDinero, 1000)]);
    final r2 = registrar(c, [const Detalle.dinero(pagoDinero, 400)]);
    final r3 = registrar(c, [const Detalle.dinero(pagoDinero, 600)]);
    expect(r3.deudaSaldada, isTrue);

    // Quitar un pago intermedio reabre la deuda saldada.
    var chk = comprobarEliminacionMovimiento(c, r2.movimiento.id);
    expect(chk.ok, isTrue, reason: chk.error);
    var e = aplicarEliminacionMovimiento(c, chk.ubicacion!, usuario: 'Ana', fecha: DateTime.utc(2026, 2, 1));
    expect((e.reabierta, e.saldada, e.deudaEliminada), (true, false, false));
    expect(e.descripcion, contains('Pago efectivo'));
    expect(saldoCliente(c).dinero, 400);

    // Quitar la deuda deja el saldo negativo (solo queda el pago).
    e = aplicarEliminacionMovimiento(c, comprobarEliminacionMovimiento(c, r1.movimiento.id).ubicacion!, usuario: 'Ana', fecha: DateTime.utc(2026, 2, 1));
    expect(e.saldada, isFalse);
    expect(saldoCliente(c).dinero, -600);

    // El último movimiento de la deuda: la deuda también se elimina.
    e = aplicarEliminacionMovimiento(c, comprobarEliminacionMovimiento(c, r3.movimiento.id).ubicacion!, usuario: 'Ana', fecha: DateTime.utc(2026, 2, 1));
    expect(e.deudaEliminada, isTrue);
    expect(c.contratos, isEmpty);

    // Quitar un movimiento hasta dejar los saldos en cero salda la deuda.
    final d = nuevoCliente();
    registrar(d, [const Detalle.dinero(deudaDinero, 1000)]);
    final extra = registrar(d, [const Detalle.dinero(deudaDinero, 500)]);
    registrar(d, [const Detalle.dinero(pagoDinero, 1000)]);
    e = aplicarEliminacionMovimiento(d, comprobarEliminacionMovimiento(d, extra.movimiento.id).ubicacion!, usuario: 'Ana', fecha: DateTime.utc(2026, 2, 1));
    expect(e.saldada, isTrue);
    expect(contratoActivo(d), isNull);

    // Sin enviar, cliente desactivado o con otra deuda activa: no se elimina.
    final pendiente = Movimiento(id: 'p', fecha: DateTime.utc(2026), responsable: 'Ana', detalles: [const Detalle.dinero(deudaDinero, 10)], pendiente: true);
    aplicarMovimiento(d, pendiente, nuevoContrato: contrato);
    expect(comprobarEliminacionMovimiento(d, 'p').error, contains('no se envió'));
    final saldada = d.contratos.firstWhere((k) => !k.activo);
    expect(comprobarEliminacionMovimiento(d, saldada.movimientos.last.id).error, contains('deuda activa'));
    d.estado = estadoInactivo;
    expect(comprobarEliminacionMovimiento(d, saldada.movimientos.first.id).error, contains('desactivado'));
  });

  test('los movimientos pendientes son posteriores a los confirmados', () {
    final c = nuevoCliente();
    registrar(c, [const Detalle.dinero(deudaDinero, 1000)]);
    final pendiente = Movimiento(id: 'p', fecha: DateTime.utc(2020), responsable: 'Ana', detalles: [const Detalle.dinero(pagoDinero, 10)], pendiente: true);
    aplicarMovimiento(c, pendiente, nuevoContrato: contrato);
    expect(ultimoMovimiento(c)!.id, 'p');
  });

  test('validación de clientes', () {
    final d = limpiarDatosCliente(const DatosCliente(nombre: '  josé   peña ', tipoDoc: 'dni', numDoc: '4578 1236', telefono: '987 654 321'));
    expect(d.nombre, 'JOSÉ PEÑA');
    expect(d.numDoc, '45781236');
    expect(validarCliente(d), isEmpty);
    expect(validarCliente(d, duplicado: (_, _) => 'OTRO')['num_doc'], contains('OTRO'));
    expect(validarCliente(const DatosCliente(nombre: 'AB', tipoDoc: 'RUC', numDoc: '123', telefono: 'x'))
        .keys, containsAll(['nombre', 'num_doc', 'telefono']));
  });

  test('leer filas del formulario', () {
    final r = leerFilas([
      FilaMovimiento(concepto: deudaDinero, importe: '12,5'),
      FilaMovimiento(concepto: deudaBalon, balon: '10', cantidad: '0'),
    ]);
    expect(r.ok, isFalse);
    expect(r.detalles.single.monto, 1250);
    expect(r.errores[1]['cantidad'], isNotNull);
  });

  test('json ida y vuelta', () {
    final c = nuevoCliente();
    registrar(c, [const Detalle.dinero(deudaDinero, 1000), const Detalle.balones(deudaBalon, '45', 3)]);
    final copia = c.copia();
    expect(copia.toJson(), c.toJson());
    expect(saldoCliente(copia).balones['45'], 3);
  });

  test('resumen', () {
    final c = nuevoCliente();
    registrar(c, [const Detalle.dinero(deudaDinero, 1000), const Detalle.balones(deudaBalon, '45', 3)]);
    final r = calcularResumen([c, Cliente(id: 'c2', nombre: 'LUIS', creadoEn: DateTime.utc(2026))]);
    expect(r.deudores, 1);
    expect(r.totales.dinero, 1000);
    expect(r.deudoresPorBalon['45'], 1);
    expect(r.semana, hasLength(7));
  });
}
