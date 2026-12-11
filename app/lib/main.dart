import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'datos/almacen.dart';
import 'datos/api.dart';
import 'datos/estado.dart';
import 'datos/servicios.dart';
import 'pantallas/inicio.dart';
import 'pantallas/login.dart';
import 'tema.dart';

/// Servidor por defecto. Se cambia al compilar:
///   flutter build apk --dart-define=GLP_SERVIDOR=https://glp.tuempresa.pe
/// (10.0.2.2 es la computadora vista desde el emulador de Android).
const servidorPorDefecto = String.fromEnvironment('GLP_SERVIDOR', defaultValue: 'http://10.0.2.2:8080');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Barras del sistema oscuras, como el theme-color del prototipo.
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colores.fondo,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  final notificador = NotificadorAndroid();
  final estado = EstadoApp(
    almacen: await AlmacenSqlite.abrir(),
    api: Api(servidorPorDefecto),
    credenciales: CredencialesSeguras(),
    notificador: notificador,
    dispositivo: nombreDispositivo,
  );
  await estado.cargar(servidorPorDefecto: servidorPorDefecto);
  unawaited(notificador.preparar());
  runApp(ChangeNotifierProvider.value(value: estado, child: const GlpApp()));
}

class GlpApp extends StatefulWidget {
  const GlpApp({super.key});
  @override
  State<GlpApp> createState() => _GlpAppState();
}

class _GlpAppState extends State<GlpApp> with WidgetsBindingObserver {
  StreamSubscription<List<ConnectivityResult>>? _red;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final estado = context.read<EstadoApp>();
    estado.iniciarReloj();
    // Tras el primer frame: sincronizar() avisa a los oyentes enseguida y
    // hacerlo mientras el provider se construye rompe el árbol ('!_dirty').
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(estado.sincronizar()));
    // Al recuperar la señal se envía la cola enseguida.
    _red = Connectivity().onConnectivityChanged.listen((r) {
      if (!r.contains(ConnectivityResult.none)) estado.sincronizar();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) context.read<EstadoApp>().sincronizar();
  }

  @override
  void dispose() {
    _red?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final conSesion = context.select<EstadoApp, bool>((e) => e.usuario != null);
    return MaterialApp(
      title: 'GLP Control',
      debugShowCheckedModeBanner: false,
      theme: temaGlp(),
      home: conSesion ? const PantallaInicio() : const PantallaLogin(),
    );
  }
}
