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

  test('ningún saldo puede quedar negativo', () {
    final c = nuevoCliente();
    registrar(c, [const Detalle.dinero(deudaDinero, 1000), const Detalle.balones(deudaBalon, '5', 1)]);
    final pago = comprobarMovimiento(c, [const Detalle.dinero(pagoDinero, 1001)], '');
    expect(pago.error, contains('supera la deuda de dinero'));
    final entrega = comprobarMovimiento(c, [const Detalle.balones(entregaBalon, '10', 1)], '');
    expect(entrega.error, contains('10 kg'));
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

  test('reporte: solo clientes con deuda, en orden alfabético, con responsable y totales', () {
    final zoila = Cliente(id: 'z', nombre: 'ZOILA', creadoEn: DateTime.utc(2026, 1, 1));
    final ana = Cliente(id: 'a', nombre: 'ÁNGEL', creadoEn: DateTime.utc(2026, 1, 1));
    final sinDeuda = Cliente(id: 's', nombre: 'BETO', creadoEn: DateTime.utc(2026, 1, 1));
    registrar(zoila, [const Detalle.dinero(deudaDinero, 5000), const Detalle.balones(deudaBalon, '10', 2)]);
    registrar(zoila, [const Detalle.dinero(pagoDinero, 1000)]);
    registrar(ana, [const Detalle.balones(deudaBalon, '45', 1)]);
    registrar(sinDeuda, [const Detalle.dinero(deudaDinero, 500)]);
    registrar(sinDeuda, [const Detalle.dinero(pagoDinero, 500)]);

    final r = reporteDeudas([zoila, sinDeuda, ana]);
    expect([for (final f in r.filas) f.cliente.nombre], ['ÁNGEL', 'ZOILA']);
    expect(r.clientes, 2);
    expect(r.total.dinero, 4000);
    expect(r.total.balones, {'5': 0, '10': 2, '45': 1});
    expect(r.filas.last.responsable, 'Ana');
    expect(r.filas.last.ultimoMovimientoEn, ultimoMovimiento(zoila)!.fecha);
  });

  test('filtros de la lista: balones, dinero y más de 3 días, combinables y no exclusivos', () {
    final ahora = DateTime.utc(2026, 1, 1).add(const Duration(days: 10));
    Situacion sit(int dinero, int balones, int diasAtras) =>
        Situacion(null, Saldo(dinero, {'10': balones}), diasAtras < 0 ? null : ahora.subtract(Duration(days: diasAtras, minutes: 1)), false);
    final soloBalones = sit(0, 2, 1), soloDinero = sit(500, 0, 5), ambos = sit(500, 1, 5), sinDeuda = sit(0, 0, -1);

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

  test('solo se modifica el último movimiento y puede reabrir la deuda', () {
    final c = nuevoCliente();
    final r1 = registrar(c, [const Detalle.dinero(deudaDinero, 1000)]);
    final r2 = registrar(c, [const Detalle.dinero(pagoDinero, 1000)]);
    expect(r2.deudaSaldada, isTrue);

    expect(comprobarEdicion(c, r1.movimiento.id, [const Detalle.dinero(deudaDinero, 2000)], '').error, contains('último movimiento'));

    final chk = comprobarEdicion(c, r2.movimiento.id, [const Detalle.dinero(pagoDinero, 400)], '');
    expect(chk.ok, isTrue);
    final e = aplicarEdicion(chk.ubicacion!, [const Detalle.dinero(pagoDinero, 400)], '', usuario: 'Ana', fecha: DateTime.utc(2026, 2, 1));
    expect(e.reabierta, isTrue);
    expect(saldoCliente(c).dinero, 600);

    expect(comprobarEdicion(c, r2.movimiento.id, [const Detalle.dinero(pagoDinero, 1200)], '').ok, isFalse);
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
