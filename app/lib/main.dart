import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'datos/almacen.dart';
import 'datos/api.dart';
import 'datos/estado.dart';
import 'datos/push.dart';
import 'datos/segundo_plano.dart';
import 'datos/servicios.dart';
import 'pantallas/detalle_cliente.dart';
import 'pantallas/inicio.dart';
import 'pantallas/login.dart';
import 'tema.dart';

/// Servidor por defecto. Se cambia al compilar:
///   flutter build apk --dart-define=GLP_SERVIDOR=https://glp.tuempresa.pe
/// (10.0.2.2 es la computadora vista desde el emulador de Android).
const servidorPorDefecto = String.fromEnvironment(
  'GLP_SERVIDOR',
  defaultValue: 'http://10.0.2.2:8080',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final notificador = NotificadorAndroid();
  final mensajeria = MensajeriaFcm();
  // Sin google-services.json no hay push: las notificaciones llegan al sincronizar.
  await mensajeria.preparar();
  // Envío de la cola en segundo plano (WorkManager) cuando vuelve la conexión, aunque la app esté cerrada.
  final planificador = PlanificadorWorkManager();
  await planificador.preparar();
  final estado = EstadoApp(
    almacen: await AlmacenSqlite.abrir(),
    api: Api(servidorPorDefecto),
    credenciales: CredencialesSeguras(),
    notificador: notificador,
    mensajeria: mensajeria,
    planificador: planificador,
    reintentar: true,
    dispositivo: nombreDispositivo,
  );
  EstadoApp.principal = estado;
  await estado.cargar(servidorPorDefecto: servidorPorDefecto);

  // Paleta guardada (oscura por defecto, como el theme-color del prototipo) y barras del sistema a juego.
  Colores.usar(claro: estado.modoClaro);
  ajustarBarrasDelSistema();
  unawaited(notificador.preparar());
  runApp(ChangeNotifierProvider.value(value: estado, child: const GlpApp()));
}

class GlpApp extends StatefulWidget {
  const GlpApp({super.key});
  @override
  State<GlpApp> createState() => _GlpAppState();
}

/// Navegador raíz: tocar una notificación abre el detalle del cliente desde fuera del árbol.
final navegador = GlobalKey<NavigatorState>();

class _GlpAppState extends State<GlpApp> with WidgetsBindingObserver {
  StreamSubscription<List<ConnectivityResult>>? _red;
  StreamSubscription<String>? _toques;
  StreamSubscription<Map<String, String>>? _push;
  StreamSubscription<String>? _tokens;

  /// Abre el detalle del cliente de una notificación (sobre la lista de clientes).
  void _abrirCliente(String id) {
    final e = context.read<EstadoApp>();
    final nav = navegador.currentState;
    if (nav == null || e.usuario == null || e.cliente(id) == null) return;
    nav
      ..popUntil((r) => r.isFirst)
      ..push(MaterialPageRoute(builder: (_) => PantallaDetalleCliente(id)));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final estado = context.read<EstadoApp>();
    estado.iniciarReloj();
    // Tras el primer frame: sincronizar() avisa a los oyentes enseguida y
    // hacerlo mientras el provider se construye rompe el árbol ('!_dirty').
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      unawaited(estado.sincronizar());
      final id = await estado.notificador.clienteDeArranque();
      if (id != null && mounted) _abrirCliente(id);
    });
    _toques = estado.notificador.toques.listen(_abrirCliente);
    // Push con la app abierta: se sincroniza y la notificación sale por el camino de siempre (sin duplicados).
    _push = estado.mensajeria.mensajes.listen((_) => estado.sincronizar());
    _tokens = estado.mensajeria.tokensNuevos.listen(
      (_) => estado.tokenPushNuevo(),
    );
    // Al recuperar la señal se envía la cola enseguida (y se reintenta si la red aún no tiene salida).
    _red = Connectivity().onConnectivityChanged.listen((r) {
      if (!r.contains(ConnectivityResult.none)) estado.redRecuperada();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) context.read<EstadoApp>().sincronizar();
  }

  @override
  void dispose() {
    _red?.cancel();
    _toques?.cancel();
    _push?.cancel();
    _tokens?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final conSesion = context.select<EstadoApp, bool>((e) => e.usuario != null);
    return MaterialApp(
      title: 'GLP Control',
      debugShowCheckedModeBanner: false,
      navigatorKey: navegador,
      theme: temaGlp(),
      home: conSesion ? const PantallaInicio() : const PantallaLogin(),
    );
  }
}
