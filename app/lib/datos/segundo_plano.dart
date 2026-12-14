import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';

import 'almacen.dart';
import 'api.dart';
import 'estado.dart';
import 'servicios.dart';

/// Envío de la cola en segundo plano: cuando quedan operaciones sin enviar se programa
/// una tarea de WorkManager que Android ejecuta en cuanto el celular tiene conexión,
/// aunque la app esté cerrada (y también después de reiniciar el teléfono).
abstract interface class Planificador {
  /// Pide enviar la cola cuando haya conexión (si ya está pedido, no hace nada).
  Future<void> programarEnvio();
}

class PlanificadorNulo implements Planificador {
  const PlanificadorNulo();
  @override
  Future<void> programarEnvio() async {}
}

class PlanificadorWorkManager implements Planificador {
  static const tarea = 'glp_enviar_cola';
  var _listo = false;

  Future<void> preparar() async {
    try {
      await Workmanager().initialize(despacharTareas);
      _listo = true;
    } catch (e) {
      debugPrint('WorkManager no arrancó: la cola solo se envía con la app abierta. $e');
    }
  }

  @override
  Future<void> programarEnvio() async {
    if (!_listo) return;
    try {
      await Workmanager().registerOneOffTask(
        tarea,
        tarea,
        constraints: Constraints(networkType: NetworkType.connected),
        // Si ya hay una pendiente se conserva: enviará también lo registrado después.
        existingWorkPolicy: ExistingWorkPolicy.keep,
        // Con red pero sin servidor (Wi-Fi sin internet, servidor caído): reintentos cada vez más espaciados.
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(seconds: 30),
      );
    } catch (e) {
      debugPrint('No se pudo programar el envío en segundo plano: $e');
    }
  }
}

/// Punto de entrada de WorkManager (corre en un isolate aparte si la app está cerrada).
@pragma('vm:entry-point')
void despacharTareas() {
  Workmanager().executeTask((tarea, _) async {
    if (tarea != PlanificadorWorkManager.tarea) return true;
    try {
      return await enviarColaEnSegundoPlano();
    } catch (e, pila) {
      debugPrint('Falló el envío en segundo plano: $e\n$pila');
      return false;
    }
  });
}

/// Sincroniza con la sesión guardada. Devuelve false (WorkManager lo reintenta) si
/// quedaron operaciones propias sin enviar por falta de conexión con el servidor.
Future<bool> enviarColaEnSegundoPlano() async {
  // Con la app abierta la tarea corre en el mismo isolate: se usa su estado.
  final abierta = EstadoApp.principal;
  if (abierta != null) {
    await abierta.sincronizar();
    return !abierta.colaPropiaPendiente;
  }
  final estado = EstadoApp(
    almacen: await AlmacenSqlite.abrir(),
    api: Api(''),
    credenciales: CredencialesSeguras(),
    // Sin pantalla no se puede pedir el permiso (ya se pidió al abrir la app).
    notificador: NotificadorAndroid(pedirPermiso: false),
  );
  // El servidor es el guardado al iniciar sesión; sin sesión no hay nada que enviar.
  await estado.cargar(servidorPorDefecto: '');
  if (estado.usuario == null || !estado.colaPropiaPendiente) return true;
  await estado.sincronizar();
  return !estado.colaPropiaPendiente;
}
