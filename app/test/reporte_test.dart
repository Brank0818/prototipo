import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:glp_control/datos/reporte.dart';
import 'package:glp_dominio/glp_dominio.dart';

FuentesReporte fuentes() {
  ByteData leer(String peso) => File('fonts/Outfit-$peso.ttf').readAsBytesSync().buffer.asByteData();
  return FuentesReporte.desdeBytes(leer('400'), leer('500'), leer('600'));
}

Cliente cliente(String id, String nombre, List<List<Detalle>> movimientos, {String responsable = 'Lucía Paredes', int dias = 3}) {
  final c = Cliente(id: id, nombre: nombre, creadoEn: DateTime.utc(2026, 1, 1), tipoDoc: 'DNI', numDoc: '4578123$id'.substring(0, 8));
  for (final (i, d) in movimientos.indexed) {
    aplicarMovimiento(
      c,
      Movimiento(id: '$id-$i', fecha: DateTime.now().toUtc().subtract(Duration(days: dias, hours: movimientos.length - i)), responsable: responsable, detalles: d, orden: i),
      nuevoContrato: () => Contrato(id: '$id-k$i', creadoEn: DateTime.utc(2026, 1, 1), creadoPor: responsable),
    );
  }
  return c;
}

void main() {
  test('el reporte PDF se genera con la tabla, los totales y sin glifos que falten', () async {
    final clientes = [
      cliente('1', 'ROSA QUISPE', [[const Detalle.dinero(deudaDinero, 12000), const Detalle.balones(deudaBalon, '10', 2)]]),
      cliente('2', 'BODEGA ÑAÑA', [[const Detalle.balones(deudaBalon, '45', 1)]], responsable: 'Carlos Ramírez', dias: 40),
      cliente('3', 'SIN DEUDA', [[const Detalle.dinero(deudaDinero, 500)], [const Detalle.dinero(pagoDinero, 500)]]),
      for (var i = 10; i < 60; i++) cliente('$i', 'CLIENTE NÚMERO $i', [[Detalle.dinero(deudaDinero, 1000 * i), Detalle.balones(deudaBalon, '5', i % 4 + 1)]], dias: i),
    ];
    final r = reporteDeudas(clientes);
    expect(r.clientes, 52);
    final avisos = <String>[];
    final bytes = await runZonedPrint(() => generarReportePdf(r,
        fuentes: fuentes(), fecha: DateTime.now(), generadoPor: 'Carlos Ramírez', sincronizado: DateTime.now(), sinEnviar: 1), avisos);
    expect(bytes.length, greaterThan(1000));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(avisos, isEmpty, reason: 'glifos que faltan en la fuente');
    final salida = Platform.environment['REPORTE_SALIDA'];
    if (salida != null) File(salida).writeAsBytesSync(bytes);
  });

  test('nombre del archivo con fecha y hora', () {
    expect(nombreReporte(DateTime(2026, 12, 12, 9, 5)), 'reporte-deudas-2026-12-12-0905.pdf');
  });
}

Future<T> runZonedPrint<T>(Future<T> Function() f, List<String> avisos) =>
    runZoned(f, zoneSpecification: ZoneSpecification(print: (_, _, _, linea) => avisos.add(linea)));
