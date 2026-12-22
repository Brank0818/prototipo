import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:glp_dominio/glp_dominio.dart';
import 'package:uuid/uuid.dart';

import 'almacen.dart';
import 'api.dart';
import 'contador_auditoria.dart';
import 'copia_auditoria.dart';
import 'intercambio.dart';
import 'notificaciones.dart';
import 'push.dart';
import 'registro_push.dart';
import 'segundo_plano.dart';
import 'servicios.dart';
import 'vista_local.dart';

const _uuid = Uuid();

/// Error de una acción, con mensaje para el usuario y errores por campo.
class Fallo implements Exception {
  final String mensaje;
  final Map<String, String> errores;
  const Fallo(this.mensaje, [this.errores = const {}]);
  @override
  String toString() => mensaje;
}

/// Las modificaciones solo se permiten con conexión.
const falloSinConexion = Fallo('Necesitas conexión a internet para modificar registros. Inténtalo cuando tengas señal.');

class ResultadoRegistro {
  /// Aún no llegó al servidor (se enviará cuando haya conexión).
  final bool enCola;

  /// Rechazado por el servidor al sincronizar (p. ej. otro trabajador ya cobró).
  final String? rechazo;
  final Comprobacion comprobacion;
  const ResultadoRegistro(this.comprobacion, {this.enCola = false, this.rechazo});
}

/// Estado de la app que ven las pantallas: sesión, clientes (copia del servidor + operaciones
/// sin enviar, ver [reconstruirVista]) y las acciones sobre ellos.
///
/// Coordina piezas con una sola tarea cada una: [Intercambio] (enviar la cola y descargar
/// cambios), [BuzonNotificaciones], [ContadorAuditoria] y [RegistroPush]. Aquí queda cuándo
/// sincronizar (repetir, reintentar) y qué hacer con los errores.
class EstadoApp extends ChangeNotifier {
  final Almacen almacen;
  final Api api;
  final Credenciales credenciales;
  final Notificador notificador;
  final Mensajeria mensajeria;
  final Planificador planificador;
  final Future<String> Function() dispositivo;

  /// Si falla el envío por falta de conexión y quedan operaciones propias, se reintenta
  /// solo, cada vez más espaciado (de [_primerReintento] a [_maxReintento]). Lo activa la app abierta.
  final bool reintentar;

  /// El estado de la app abierta (lo usa la tarea de segundo plano si corre en el mismo isolate).
  static EstadoApp? principal;

  EstadoApp(
      {required this.almacen,
      required this.api,
      required this.credenciales,
      required this.notificador,
      this.mensajeria = const MensajeriaNula(),
      this.planificador = const PlanificadorNulo(),
      this.reintentar = false,
      Future<String> Function()? dispositivo})
      : dispositivo = dispositivo ?? (() async => 'Android'),
        _intercambio = Intercambio(almacen),
        _buzon = BuzonNotificaciones(almacen, notificador),
        _push = RegistroPush(almacen, mensajeria),
        _copiaAuditoria = CopiaAuditoria(almacen) {
    _auditoria = ContadorAuditoria(almacen, alCambiar: notifyListeners);
  }

  final Intercambio _intercambio;
  final BuzonNotificaciones _buzon;
  final RegistroPush _push;
  final CopiaAuditoria _copiaAuditoria;
  late final ContadorAuditoria _auditoria;

  Usuario? usuario;
  bool sesionExpirada = false;
  String servidor = '';

  Map<String, Map<String, dynamic>> _copia = {};
  List<Pendiente> pendientes = [];
  Map<String, Cliente> _clientes = {};

  /// Operaciones de la cola que ya no pasan las reglas con los datos actuales (probablemente se rechazarán).
  Map<String, String> conflictos = {};

  bool enLinea = false;
  bool sincronizando = false;
  DateTime? ultimaSincronizacion;
  String? errorSincronizacion;

  /// Registros de auditoría de otros usuarios desde la última vez que se abrió la pestaña Auditoría.
  int get auditoriaNuevos => _auditoria.nuevos;

  Timer? _reloj;
  Future<void>? _enCurso;

  /// Se pidió sincronizar mientras ya había una en curso: al terminar se hace otra.
  var _repetir = false;
  Timer? _reintento;
  Duration? _espera;
  static const _primerReintento = Duration(seconds: 5);
  static const _maxReintento = Duration(minutes: 1);

  List<Cliente> get clientes => _clientes.values.toList();
  Cliente? cliente(String id) => _clientes[id];
  bool get esAdmin => usuario?.esAdmin ?? false;

  List<Pendiente> get enCola => pendientes.where((p) => !p.rechazada).toList();
  List<Pendiente> get rechazadas => pendientes.where((p) => p.rechazada).toList();
  List<Pendiente> enColaDe(String clienteId) => enCola.where((p) => p.clienteId == clienteId).toList();

  /// Hay operaciones del usuario con sesión que aún no llegaron al servidor.
  bool get colaPropiaPendiente => usuario != null && enCola.any((p) => p.usuarioId == usuario!.id);

  /// Operaciones sin enviar de otro usuario que usó este dispositivo.
  List<Pendiente> get enColaDeOtros => enCola.where((p) => p.usuarioId != usuario?.id).toList();

  /* ======================= Arranque ======================= */

  /// Tema claro (se elige en Ajustes y se guarda en el celular).
  var modoClaro = false;

  Future<void> cambiarModoClaro(bool claro) async {
    modoClaro = claro;
    notifyListeners();
    await almacen.escribir('tema', claro ? 'claro' : 'oscuro');
  }

  Future<void> cargar({required String servidorPorDefecto}) async {
    modoClaro = await almacen.leer('tema') == 'claro';
    servidor = await almacen.leer('servidor') ?? servidorPorDefecto;
    api.baseUrl = servidor;
    final u = await almacen.leer('usuario');
    final token = await credenciales.token();
    if (u != null && token != null) {
      usuario = Usuario.fromJson((jsonDecode(u) as Map).cast());
      api.token = token;
    }
    final ultima = await almacen.leer('ultima_sincronizacion');
    ultimaSincronizacion = ultima == null ? null : DateTime.tryParse(ultima);
    await _recargar();
    // Por si quedó algo de una sesión anterior (la tarea se conserva aunque ya esté programada).
    if (colaPropiaPendiente) unawaited(planificador.programarEnvio());
    notifyListeners();
  }

  /// Sincroniza cada minuto mientras la app está abierta.
  void iniciarReloj() {
    _reloj?.cancel();
    _reloj = Timer.periodic(const Duration(minutes: 1), (_) => sincronizar());
  }

  /// El celular volvió a tener red: se cortan las peticiones colgadas en la red anterior
  /// y se envía enseguida (si aún no hay salida a internet, siguen los reintentos).
  Future<void> redRecuperada() {
    api.reiniciarConexiones();
    _espera = null;
    return sincronizar();
  }

  @override
  void dispose() {
    _reloj?.cancel();
    _reintento?.cancel();
    super.dispose();
  }

  /* ======================= Sesión ======================= */

  Future<void> iniciarSesion(String url, String nombreUsuario, String clave) async {
    final nuevoServidor = url.trim();
    if (nuevoServidor.isEmpty) throw const Fallo('Indica la dirección del servidor.', {'servidor': 'Indica la dirección del servidor.'});
    if (nombreUsuario.trim().isEmpty || clave.isEmpty) throw const Fallo('Ingresa tu usuario y contraseña.');
    final cambiaServidor = nuevoServidor != servidor;
    if (cambiaServidor && enCola.isNotEmpty) {
      throw Fallo('Hay ${plural(enCola.length, 'operación', 'operaciones')} sin enviar al servidor actual ($servidor). '
          'Entra en ese servidor para enviarlas antes de cambiar.');
    }
    api.baseUrl = nuevoServidor;
    api.token = null;
    final Map<String, dynamic> r;
    try {
      r = await api.post('/auth/login', {'usuario': nombreUsuario.trim(), 'clave': clave, 'dispositivo': await dispositivo()});
    } on SinConexion {
      api.baseUrl = servidor;
      throw const Fallo('No se pudo conectar con el servidor. Para iniciar sesión necesitas conexión.');
    } on ErrorServidor catch (e) {
      api.baseUrl = servidor;
      throw Fallo(e.mensaje, e.errores);
    }
    if (cambiaServidor) {
      await almacen.vaciarCopia();
      await _buzon.olvidar();
      await _auditoria.olvidar();
    }
    servidor = nuevoServidor;
    await almacen.escribir('servidor', servidor);
    usuario = Usuario.fromJson((r['usuario'] as Map).cast());
    api.token = r['token'] as String;
    sesionExpirada = false;
    await credenciales.guardar(api.token);
    await almacen.escribir('usuario', jsonEncode(usuario!.toJson()));
    // Sesión nueva: hay que volver a enviarle el token FCM.
    await _push.olvidar();
    await _recargar();
    notifyListeners();
    await sincronizar();
  }

  /// Cierra la sesión. Las operaciones sin enviar NO se borran: se enviarán
  /// cuando el mismo usuario vuelva a entrar.
  Future<void> cerrarSesion() async {
    try {
      await api.post('/auth/logout');
    } catch (_) {
      // Sin conexión: el token se descarta igual en el dispositivo.
    }
    api.token = null;
    usuario = null;
    await credenciales.guardar(null);
    await almacen.escribir('usuario', null);
    await _auditoria.olvidar();
    await _copiaAuditoria.olvidar();
    notifyListeners();
  }

  void _expirar() {
    sesionExpirada = true;
    usuario = null;
    api.token = null;
    unawaited(credenciales.guardar(null));
    unawaited(almacen.escribir('usuario', null));
  }

  /// Ejecuta una llamada que exige conexión y traduce los errores.
  Future<T> enLineaObligatorio<T>(Future<T> Function(Api api) llamada) async {
    try {
      final r = await llamada(api);
      enLinea = true;
      return r;
    } on SinConexion {
      enLinea = false;
      notifyListeners();
      throw falloSinConexion;
    } on ErrorServidor catch (e) {
      if (e.sesionInvalida) {
        _expirar();
        notifyListeners();
      }
      throw Fallo(e.mensaje, e.errores);
    }
  }

  /* ======================= Copia de la auditoría ======================= */

  /// La copia es de este usuario en este servidor (otro usuario no ve la de él).
  String get _duenioAuditoria => '$servidor|${usuario?.id}';

  /// Registros de auditoría ya descargados, del más nuevo al más viejo, para verlos sin conexión.
  Future<List<Map<String, dynamic>>> auditoriaGuardada() => _copiaAuditoria.leer(_duenioAuditoria);

  /// Añade [registros] (recién llegados del servidor) a la copia del celular.
  Future<void> guardarAuditoria(List<Map<String, dynamic>> registros) => _copiaAuditoria.guardar(_duenioAuditoria, registros);

  /* ======================= Datos locales ======================= */

  Future<void> _recargar() async {
    _copia = await almacen.clientes();
    pendientes = await almacen.pendientes();
    _reconstruir();
  }

  void _reconstruir() {
    final vista = reconstruirVista(_copia, pendientes);
    _clientes = vista.clientes;
    conflictos = vista.conflictos;
  }

  Future<void> _encolar(Pendiente p) async {
    await almacen.agregarPendiente(p);
    pendientes = await almacen.pendientes();
    _reconstruir();
    notifyListeners();
    // Si la app se cierra antes de enviarla, Android la envía al volver la conexión.
    unawaited(planificador.programarEnvio());
  }

  String? _duenoDocumento(String tipo, String numero, String? excepto) {
    for (final c in _clientes.values) {
      if (c.id != excepto && c.tipoDoc == tipo && c.numDoc == numero) return c.nombre;
    }
    return null;
  }

  /* ======================= Operaciones permitidas sin conexión ======================= */

  /// Registra un cliente nuevo (con o sin conexión). Devuelve su id.
  Future<String> registrarCliente(DatosCliente bruto) async {
    final u = usuario;
    if (u == null) throw const Fallo('Inicia sesión para continuar.');
    final datos = limpiarDatosCliente(bruto);
    final errores = validarCliente(datos, duplicado: (t, n) => _duenoDocumento(t, n, null));
    if (errores.isNotEmpty) throw Fallo(errores.values.first, errores);
    final id = _uuid.v4();
    await _encolar(Pendiente(
      id: _uuid.v4(),
      usuarioId: u.id,
      usuarioNombre: u.nombre,
      tipo: 'crear_cliente',
      clienteId: id,
      fecha: DateTime.now().toUtc(),
      datos: datos.toJson().cast(),
    ));
    unawaited(sincronizar());
    return id;
  }

  /// Comprueba un movimiento contra los saldos que ve el dispositivo (sin guardar nada).
  Comprobacion comprobar(String clienteId, List<Detalle> detalles, String notas) {
    final c = _clientes[clienteId];
    if (c == null) return const Comprobacion.error('El cliente no existe.');
    return comprobarMovimiento(c, detalles, notas.trim());
  }

  /// Registra un movimiento (con o sin conexión). Si hay conexión espera la respuesta
  /// del servidor para avisar enseguida si lo rechazó; si la última sincronización
  /// falló por falta de conexión, se envía en segundo plano y no se hace esperar.
  Future<ResultadoRegistro> registrarMovimiento(String clienteId, List<Detalle> detalles, String notas) async {
    final u = usuario;
    if (u == null) throw const Fallo('Inicia sesión para continuar.');
    final chk = comprobar(clienteId, detalles, notas);
    if (!chk.ok) throw Fallo(chk.error!);
    final id = _uuid.v4();
    await _encolar(Pendiente(
      id: id,
      usuarioId: u.id,
      usuarioNombre: u.nombre,
      tipo: 'registrar_movimiento',
      clienteId: clienteId,
      fecha: DateTime.now().toUtc(),
      datos: {'contrato_id': _uuid.v4(), 'detalles': [for (final d in detalles) d.toJson()], 'notas': notas.trim()},
    ));
    if (enLinea) {
      // Con conexión, la respuesta llega en segundos; con mala señal no se hace esperar más de 5.
      await sincronizar().timeout(const Duration(seconds: 5), onTimeout: () {});
    } else {
      // Sin conexión, el intento de envío solo tardaría en fallar (1-2 s buscando el servidor).
      unawaited(sincronizar());
    }
    final p = pendientes.where((x) => x.id == id).firstOrNull;
    return ResultadoRegistro(chk, enCola: p != null && !p.rechazada, rechazo: p != null && p.rechazada ? p.motivo : null);
  }

  /* ======================= Solo con conexión ======================= */

  Future<void> _guardarDelServidor(Map<String, dynamic> cliente) async {
    await almacen.guardarClientes([cliente]);
    _copia[cliente['id'] as String] = cliente;
    _reconstruir();
    notifyListeners();
  }

  /// Envía la cola del cliente antes de modificarlo; si no se puede, no se modifica.
  Future<void> _exigirSinCola(String clienteId) async {
    if (enColaDe(clienteId).isEmpty) return;
    await sincronizar();
    if (enColaDe(clienteId).isNotEmpty) {
      throw enLinea
          ? const Fallo('Este cliente tiene operaciones de otro usuario sin enviar en este dispositivo. Pide que inicie sesión para enviarlas.')
          : falloSinConexion;
    }
  }

  Future<void> editarCliente(String id, DatosCliente bruto) async {
    final datos = limpiarDatosCliente(bruto);
    final errores = validarCliente(datos, duplicado: (t, n) => _duenoDocumento(t, n, id));
    if (errores.isNotEmpty) throw Fallo(errores.values.first, errores);
    await _exigirSinCola(id);
    final r = await enLineaObligatorio((api) => api.put('/clientes/$id', datos.toJson()));
    await _guardarDelServidor((r['cliente'] as Map).cast());
  }

  Future<void> cambiarEstadoCliente(String id, String estado) async {
    await _exigirSinCola(id);
    final r = await enLineaObligatorio((api) => api.post('/clientes/$id/estado', {'estado': estado}));
    await _guardarDelServidor((r['cliente'] as Map).cast());
  }

  /// Elimina un cliente desactivado (solo administradores). [nombre] es la confirmación escrita.
  Future<void> eliminarCliente(String id, String nombre) async {
    final c = _clientes[id];
    if (c == null) throw const Fallo('El cliente no existe.');
    if (!esAdmin) throw const Fallo('Solo un administrador puede eliminar clientes.');
    final error = comprobarEliminacion(c);
    if (error != null) throw Fallo(error);
    if (!nombreConfirmado(c, nombre)) throw const Fallo('El nombre escrito no coincide con el del cliente.');
    await _exigirSinCola(id);
    await enLineaObligatorio((api) => api.delete('/clientes/$id', {'nombre': nombre}));
    await almacen.eliminarClientes([id]);
    _copia.remove(id);
    _reconstruir();
    notifyListeners();
  }

  /// Elimina una deuda saldada con sus movimientos (solo administradores).
  Future<void> eliminarContrato(String clienteId, String contratoId) async {
    final c = _clientes[clienteId];
    if (c == null) throw const Fallo('El cliente no existe.');
    if (!esAdmin) throw const Fallo('Solo un administrador puede eliminar deudas.');
    final error = comprobarEliminacionContrato(c, contratoId);
    if (error != null) throw Fallo(error);
    await _exigirSinCola(clienteId);
    final r = await enLineaObligatorio((api) => api.delete('/clientes/$clienteId/contratos/$contratoId'));
    await _guardarDelServidor((r['cliente'] as Map).cast());
  }

  /// Modifica un movimiento del cliente (cualquiera ya enviado). Devuelve (reabierta, saldada).
  Future<(bool, bool)> editarMovimiento(String clienteId, String movimientoId, List<Detalle> detalles, String notas) async {
    final c = _clientes[clienteId];
    if (c == null) throw const Fallo('El cliente no existe.');
    final chk = comprobarEdicion(c, movimientoId, detalles, notas.trim());
    if (!chk.ok) throw Fallo(chk.error!);
    await _exigirSinCola(clienteId);
    final r = await enLineaObligatorio((api) => api.put('/clientes/$clienteId/movimientos/$movimientoId', {
          'detalles': [for (final d in detalles) d.toJson()],
          'notas': notas.trim(),
        }));
    await _guardarDelServidor((r['cliente'] as Map).cast());
    return (r['reabierta'] == true, r['saldada'] == true);
  }

  /// Elimina un movimiento del cliente (cualquiera ya enviado); si era el único de su deuda,
  /// también se elimina la deuda. Devuelve (reabierta, saldada, deuda eliminada).
  Future<(bool, bool, bool)> eliminarMovimiento(String clienteId, String movimientoId) async {
    final c = _clientes[clienteId];
    if (c == null) throw const Fallo('El cliente no existe.');
    final chk = comprobarEliminacionMovimiento(c, movimientoId);
    if (!chk.ok) throw Fallo(chk.error!);
    await _exigirSinCola(clienteId);
    final r = await enLineaObligatorio((api) => api.delete('/clientes/$clienteId/movimientos/$movimientoId'));
    await _guardarDelServidor((r['cliente'] as Map).cast());
    return (r['reabierta'] == true, r['saldada'] == true, r['deuda_eliminada'] == true);
  }

  /* ======================= Sincronización ======================= */

  /// Envía la cola, descarga los cambios y las notificaciones. Nunca lanza errores.
  /// Si ya hay una en curso (quizá colgada en una red que se cayó), al terminar se repite.
  Future<void> sincronizar() {
    final enCurso = _enCurso;
    if (enCurso != null) {
      _repetir = true;
      return enCurso;
    }
    return _enCurso = _repetirMientrasSePida().whenComplete(() => _enCurso = null);
  }

  Future<void> _repetirMientrasSePida() async {
    do {
      _repetir = false;
      _reintento?.cancel();
      await _sincronizar();
    } while (_repetir && usuario != null);
    _programarReintento();
  }

  /// Sin conexión con el servidor y con operaciones propias en cola: otro intento en unos segundos
  /// (y, por si la app se cierra, la tarea de segundo plano).
  void _programarReintento() {
    if (!colaPropiaPendiente || enLinea) {
      _espera = null;
      return;
    }
    unawaited(planificador.programarEnvio());
    if (!reintentar) return;
    final espera = _espera == null ? _primerReintento : _espera! * 2;
    _espera = espera > _maxReintento ? _maxReintento : espera;
    _reintento = Timer(_espera!, sincronizar);
  }

  Future<void> _sincronizar() async {
    final u = usuario;
    if (u == null || api.token == null) return;
    sincronizando = true;
    notifyListeners();
    try {
      // 0. Las rechazadas ya se avisaron (respuesta inmediata o notificación del servidor): se descartan.
      await almacen.eliminarPendientes([for (final p in pendientes) if (p.rechazada) p.id]);

      // 1. Enviar las operaciones de este usuario, en el orden en que se registraron.
      final enviadas = await _intercambio.enviarCola(api, [for (final p in pendientes) if (!p.rechazada && p.usuarioId == u.id) p]);

      // 2. Descargar los clientes que cambiaron.
      await _intercambio.descargarCambios(api);

      // 3. Lo enviado ya está en la copia del servidor: se quita de la cola.
      await almacen.eliminarPendientes(enviadas);

      // 4. Notificaciones, contador de auditoría y token para el push.
      await _buzon.descargar(api);
      await _auditoria.contar(api);
      await _push.registrar(api);

      enLinea = true;
      errorSincronizacion = null;
      ultimaSincronizacion = DateTime.now();
      await almacen.escribir('ultima_sincronizacion', ultimaSincronizacion!.toIso8601String());
    } on SinConexion {
      enLinea = false;
      errorSincronizacion = 'Sin conexión con el servidor';
    } on ErrorServidor catch (e) {
      if (e.sesionInvalida) _expirar();
      errorSincronizacion = e.mensaje;
    } catch (e) {
      errorSincronizacion = 'Error al sincronizar: $e';
    } finally {
      await _recargar();
      sincronizando = false;
      notifyListeners();
    }
  }

  /// Firebase renovó el token: se envía en la próxima sincronización.
  Future<void> tokenPushNuevo() async {
    await _push.olvidar();
    await sincronizar();
  }

  /// Se abrió (o se cerró) la pestaña Auditoría: el contador vuelve a cero.
  Future<void> abrirAuditoria(bool abierta) => _auditoria.abrir(abierta);

  Future<void> verAuditoria() => _auditoria.ver();
}
