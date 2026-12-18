import 'package:flutter_test/flutter_test.dart';
import 'package:glp_control/datos/almacen.dart';
import 'package:glp_control/datos/vista_local.dart';
import 'package:glp_dominio/glp_dominio.dart';

final _fecha = DateTime.utc(2026, 3, 1);

Pendiente _movimiento(String id, List<Detalle> detalles, {String estado = 'pendiente'}) => Pendiente(
      id: id,
      usuarioId: 'u1',
      usuarioNombre: 'Lucía',
      tipo: 'registrar_movimiento',
      clienteId: 'c1',
      fecha: _fecha,
      datos: {'contrato_id': 'k-$id', 'detalles': [for (final d in detalles) d.toJson()], 'notas': ''},
      estado: estado,
    );

Map<String, Map<String, dynamic>> _copiaConRosa() => {'c1': Cliente(id: 'c1', nombre: 'ROSA', creadoEn: DateTime.utc(2026, 1, 1)).toJson()};

void main() {
  test('aplica la cola sobre la copia del servidor', () {
    final v = reconstruirVista(_copiaConRosa(), [_movimiento('m1', const [Detalle.dinero(deudaDinero, 5000)])]);
    final rosa = v.clientes['c1']!;
    expect(saldoCliente(rosa).dinero, 5000);
    expect(contratoActivo(rosa)!.pendiente, isTrue);
    expect(v.conflictos, isEmpty);
  });

  test('un cliente creado sin conexión aparece como pendiente', () {
    final alta = Pendiente(
      id: 'op1',
      usuarioId: 'u1',
      usuarioNombre: 'Lucía',
      tipo: 'crear_cliente',
      clienteId: 'c2',
      fecha: _fecha,
      datos: const DatosCliente(nombre: 'Juan Pérez').toJson().cast(),
    );
    final v = reconstruirVista({}, [alta]);
    expect(v.clientes['c2']!.nombre, 'JUAN PÉREZ');
    expect(v.clientes['c2']!.pendiente, isTrue);
  });

  test('lo que ya no pasa las reglas queda como conflicto y no cambia el saldo', () {
    // Pago sin deuda: el saldo quedaría negativo.
    final v = reconstruirVista(_copiaConRosa(), [_movimiento('m1', const [Detalle.dinero(pagoDinero, 100)])]);
    expect(v.conflictos.keys, ['m1']);
    expect(saldoCliente(v.clientes['c1']!).esCero, isTrue);
  });

  test('salta las rechazadas y las que ya llegaron al servidor', () {
    final enServidor = reconstruirVista(_copiaConRosa(), [_movimiento('m1', const [Detalle.dinero(deudaDinero, 5000)])]).clientes['c1']!;
    final v = reconstruirVista(
      {'c1': enServidor.toJson()},
      [
        _movimiento('m1', const [Detalle.dinero(deudaDinero, 5000)]), // ya está en la copia: no se suma dos veces
        _movimiento('m2', const [Detalle.dinero(deudaDinero, 700)], estado: 'rechazada'),
      ],
    );
    expect(saldoCliente(v.clientes['c1']!).dinero, 5000);
  });
}
