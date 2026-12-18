import 'package:flutter_test/flutter_test.dart';
import 'package:glp_control/datos/almacen.dart';
import 'package:glp_control/datos/copia_auditoria.dart';

Map<String, dynamic> registro(int id, {String tipo = 'movimiento', String accion = 'Pago registrado'}) =>
    {'id': id, 'tipo': tipo, 'accion': accion, 'descripcion': 'DE-0001 · ROSA QUISPE', 'usuario_nombre': 'Lucía'};

void main() {
  test('junta lo descargado sin repetir, del más nuevo al más viejo, hasta el máximo', () async {
    final copia = CopiaAuditoria(AlmacenMemoria());
    await copia.guardar('s|u1', [registro(3), registro(1)]);
    await copia.guardar('s|u1', [registro(2), registro(3, accion: 'Cambiado')]);
    final r = await copia.leer('s|u1');
    expect(r.map((x) => x['id']), [3, 2, 1]);
    expect(r.first['accion'], 'Cambiado');

    await copia.guardar('s|u1', [for (var i = 10; i < 10 + CopiaAuditoria.maximo; i++) registro(i)]);
    final todo = await copia.leer('s|u1');
    expect(todo, hasLength(CopiaAuditoria.maximo));
    expect(todo.last['id'], 10);
  });

  test('la copia es de su dueño: otro usuario no la ve y al guardar la reemplaza', () async {
    final almacen = AlmacenMemoria();
    final copia = CopiaAuditoria(almacen);
    await copia.guardar('s|u1', [registro(1)]);
    expect(await copia.leer('s|u2'), isEmpty);
    expect(await copia.leer('otro|u1'), isEmpty);
    await copia.guardar('s|u2', [registro(5)]);
    expect(await copia.leer('s|u1'), isEmpty);
    expect((await copia.leer('s|u2')).single['id'], 5);
    await copia.olvidar();
    expect(await copia.leer('s|u2'), isEmpty);
  });

  test('filtra por tipo y búsqueda como el servidor', () {
    final r = [registro(1), registro(2, tipo: 'cliente', accion: 'Cliente creado')];
    expect(CopiaAuditoria.filtrar(r, tipo: 'cliente').single['id'], 2);
    expect(CopiaAuditoria.filtrar(r, busqueda: ' PAGO ').single['id'], 1);
    expect(CopiaAuditoria.filtrar(r, busqueda: 'lucía'), hasLength(2));
  });
}
