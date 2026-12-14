import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glp_control/datos/almacen.dart';
import 'package:glp_control/datos/api.dart';
import 'package:glp_control/datos/estado.dart';
import 'package:glp_control/datos/segundo_plano.dart';
import 'package:glp_control/datos/servicios.dart';
import 'package:glp_dominio/glp_dominio.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class PlanificadorContador implements Planificador {
  var veces = 0;
  @override
  Future<void> programarEnvio() async => veces++;
}

/// Servidor falso: mientras [conRed] es false las peticiones fallan como sin señal.
/// Aplica todas las operaciones que recibe y devuelve el cliente con el movimiento.
class ServidorFalso {
  var conRed = false;
  final recibidas = <String>[];
  Completer<void>? retener;
  Map<String, dynamic> cliente;
  ServidorFalso(this.cliente);

  Future<http.Response> responder(http.Request r) async {
    final espera = retener;
    if (espera != null) await espera.future;
    if (!conRed) throw const SocketException('sin red');
    Map<String, dynamic> j;
    switch (r.url.path) {
      case '/sync/operaciones':
        final ops = (jsonDecode(r.body)['operaciones'] as List).cast<Map>();
        recibidas.addAll([for (final o in ops) o['id'] as String]);
        j = {
          'resultados': [for (final o in ops) {'id': o['id'], 'estado': 'aplicada'}]
        };
      case '/sync':
        j = {'clientes': [cliente], 'cursor': 1, 'hay_mas': false};
      case '/notificaciones':
        j = {'notificaciones': []};
      case '/auditoria/nuevos':
        j = {'ultimo': 0, 'nuevos': 0};
      default:
        j = {};
    }
    return http.Response(jsonEncode(j), 200, headers: {'content-type': 'application/json'});
  }
}

Future<(EstadoApp, ServidorFalso, PlanificadorContador)> preparar({bool reintentar = false}) async {
  final almacen = AlmacenMemoria();
  await almacen.escribir('usuario', '{"id":"u1","usuario":"lucia","nombre":"Lucía","rol":"$rolTrabajador","activo":true}');
  final c = Cliente(id: 'c1', nombre: 'ROSA', creadoEn: DateTime.utc(2026, 1, 1));
  await almacen.guardarClientes([c.toJson()]);
  final servidor = ServidorFalso(c.toJson());
  final plan = PlanificadorContador();
  final e = EstadoApp(
    almacen: almacen,
    api: Api('http://servidor', cliente: MockClient(servidor.responder)),
    credenciales: CredencialesMemoria()..valor = 'token',
    notificador: NotificadorMemoria(),
    planificador: plan,
    reintentar: reintentar,
  );
  await e.cargar(servidorPorDefecto: 'http://servidor');
  return (e, servidor, plan);
}

const _deuda = [Detalle.dinero(deudaDinero, 5000)];

void main() {
  test('un movimiento sin conexión programa el envío en segundo plano', () async {
    final (e, servidor, plan) = await preparar();
    final r = await e.registrarMovimiento('c1', _deuda, '');
    expect(r.enCola, isTrue);
    expect(e.colaPropiaPendiente, isTrue);
    expect(plan.veces, greaterThan(0));

    // La tarea de segundo plano (aquí con el mismo estado) envía la cola cuando hay red.
    servidor.conRed = true;
    EstadoApp.principal = e;
    addTearDown(() => EstadoApp.principal = null);
    expect(await enviarColaEnSegundoPlano(), isTrue);
    expect(e.colaPropiaPendiente, isFalse);
    expect(servidor.recibidas, hasLength(1));
  });

  test('sin red la tarea de segundo plano pide reintentar', () async {
    final (e, _, _) = await preparar();
    await e.registrarMovimiento('c1', _deuda, '');
    EstadoApp.principal = e;
    addTearDown(() => EstadoApp.principal = null);
    expect(await enviarColaEnSegundoPlano(), isFalse);
  });

  test('sin conexión el movimiento se guarda sin esperar al servidor', () async {
    final (e, servidor, _) = await preparar();
    await e.sincronizar();
    expect(e.enLinea, isFalse);
    // La red tarda en fallar: antes el registro esperaba hasta 5 s.
    servidor.retener = Completer();
    final r = await e.registrarMovimiento('c1', _deuda, '').timeout(const Duration(seconds: 1));
    expect(r.enCola, isTrue);
    expect(e.colaPropiaPendiente, isTrue);
    servidor.retener!.complete();
    servidor.retener = null;
    await e.sincronizar();
  });

  test('con conexión espera la respuesta del servidor', () async {
    final (e, servidor, _) = await preparar();
    servidor.conRed = true;
    await e.sincronizar();
    expect(e.enLinea, isTrue);
    final r = await e.registrarMovimiento('c1', _deuda, '');
    expect(r.enCola, isFalse);
    expect(servidor.recibidas, hasLength(1));
  });

  test('pedir sincronizar durante un envío colgado lo repite al terminar', () async {
    final (e, servidor, _) = await preparar();
    await e.registrarMovimiento('c1', _deuda, '');
    // Envío en curso en una red que se cayó…
    servidor.retener = Completer();
    final primero = e.sincronizar();
    // …vuelve la señal mientras sigue colgado.
    servidor.conRed = true;
    final segundo = e.redRecuperada();
    servidor.retener!.complete();
    servidor.retener = null;
    await Future.wait([primero, segundo]);
    expect(e.colaPropiaPendiente, isFalse);
    expect(servidor.recibidas, hasLength(1));
  });

  testWidgets('con la app abierta se reintenta solo hasta que vuelve la conexión', (t) async {
    final (e, servidor, _) = await preparar(reintentar: true);
    await e.registrarMovimiento('c1', _deuda, '');
    await t.pump(const Duration(seconds: 6)); // 1.er reintento: sigue sin red
    expect(e.colaPropiaPendiente, isTrue);
    servidor.conRed = true;
    await t.pump(const Duration(seconds: 11)); // 2.º reintento (10 s después): enviado
    expect(e.colaPropiaPendiente, isFalse);
    expect(servidor.recibidas, hasLength(1));
    e.dispose();
  });
}
