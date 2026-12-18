import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:glp_dominio/glp_dominio.dart';
import 'package:uuid/uuid.dart';

import 'almacen.dart';
import 'api.dart';
import 'push.dart';
import 'segundo_plano.dart';
import 'servicios.dart';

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

/// Título de una notificación del sistema: en las de movimientos, el nombre del cliente.
String tituloNotificacion(String tipo, String titulo, Map<String, dynamic>? datos) {
  final cliente = datos?['cliente'] as String? ?? '';
  return tipo == 'movimiento' && cliente.isNotEmpty ? cliente : titulo;
}

/// Cuerpo de una notificación. En las de movimientos: un concepto por fila y el responsable (sin ids, códigos ni fecha).
String cuerpoNotificacion(String tipo, String mensaje, Map<String, dynamic>? datos) {
  if (tipo != 'movimiento' || datos == null) return mensaje;
  final detalles = detallesDesdeJson(datos['detalles']) ?? const <Detalle>[];
  return [
    for (final d in detalles) describirDetalles([d]),
    datos['responsable'] as String? ?? '',
  ].where((x) => x.isNotEmpty).join('\n');
}

/// Estado de la app: sesión, datos (copia del servidor + operaciones sin enviar),
/// sincronización, notificaciones y contador de auditoría.
///
/// Los clientes que ve la app son la copia del servidor más las operaciones de
/// la cola aplicadas encima con las mismas reglas del dominio. Así se puede
/// trabajar sin conexión y los saldos nunca quedan negativos en el dispositivo;
/// el servidor vuelve a validar todo al recibirlo.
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
      : dispositivo = dispositivo ?? (() async => 'Android');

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
  int auditoriaNuevos = 0;
  int? _auditoriaUltimo;

  /// La pestaña Auditoría está a la vista: lo que llegue se da por visto.
  bool _auditoriaAbierta = false;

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
      await almacen.escribir('ultima_notificada', null);
      await almacen.escribir('auditoria_vista', null);
    }
    // La copia de auditoría depende de lo que el servidor deja ver a cada usuario.
    await almacen.escribir(_claveCopiaAuditoria, null);
    servidor = nuevoServidor;
    await almacen.escribir('servidor', servidor);
    usuario = Usuario.fromJson((r['usuario'] as Map).cast());
    api.token = r['token'] as String;
    sesionExpirada = false;
    await credenciales.guardar(api.token);
    await almacen.escribir('usuario', jsonEncode(usuario!.toJson()));
    // Sesión nueva: hay que volver a enviarle el token FCM.
    await almacen.escribir('push_registrado', null);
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
    await almacen.escribir('auditoria_vista', null);
    await almacen.escribir(_claveCopiaAuditoria, null);
    auditoriaNuevos = 0;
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

  static const _claveCopiaAuditoria = 'auditoria_copia';

  /// Cuántos registros de auditoría (los más recientes) se guardan en el celular.
  static const maxCopiaAuditoria = 500;

  /// Registros de auditoría ya descargados en esta sesión, del más nuevo al más viejo,
  /// para poder consultarlos sin conexión. Se borran al cerrar o iniciar sesión.
  Future<List<Map<String, dynamic>>> auditoriaGuardada() async {
    final texto = await almacen.leer(_claveCopiaAuditoria);
    if (texto == null) return [];
    try {
      return [for (final x in jsonDecode(texto) as List) (x as Map).cast<String, dynamic>()];
    } on FormatException {
      return [];
    }
  }

  /// Añade [registros] (recién llegados del servidor) a la copia local.
  Future<void> guardarAuditoria(List<Map<String, dynamic>> registros) async {
    if (registros.isEmpty) return;
    final porId = {for (final r in await auditoriaGuardada()) r['id']: r};
    for (final r in registros) {
      porId[r['id']] = r;
    }
    final lista = porId.values.toList()..sort((a, b) => (b['id'] as num).compareTo(a['id'] as num));
    await almacen.escribir(_claveCopiaAuditoria, jsonEncode(lista.take(maxCopiaAuditoria).toList()));
  }

  /* ======================= Datos locales ======================= */

  Future<void> _recargar() async {
    _copia = await almacen.clientes();
    pendientes = await almacen.pendientes();
    _reconstruir();
  }

  /// Copia del servidor + operaciones de la cola, aplicadas en orden con las reglas del dominio.
  void _reconstruir() {
    final base = {for (final e in _copia.entries) e.key: Cliente.fromJson(e.value)};
    final choques = <String, String>{};
    for (final p in pendientes) {
      if (p.rechazada) continue;
      if (p.tipo == 'crear_cliente') {
        if (base.containsKey(p.clienteId)) continue; // ya llegó al servidor
        final d = limpiarDatosCliente(DatosCliente.fromJson(p.datos));
        base[p.clienteId] = Cliente(
          id: p.clienteId,
          nombre: d.nombre,
          tipoDoc: d.tipoDoc,
          numDoc: d.numDoc,
          telefono: d.telefono,
          direccion: d.direccion,
          creadoEn: p.fecha,
          pendiente: true,
        );
        continue;
      }
      final c = base[p.clienteId];
      if (c == null || buscarMovimiento(c, p.id) != null) continue;
      final detalles = detallesDesdeJson(p.datos['detalles']) ?? const <Detalle>[];
      final notas = p.datos['notas'] as String? ?? '';
      final chk = comprobarMovimiento(c, detalles, notas);
      if (!chk.ok) {
        choques[p.id] = chk.error!;
        continue;
      }
      aplicarMovimiento(
        c,
        Movimiento(id: p.id, fecha: p.fecha, responsable: p.usuarioNombre, responsableId: p.usuarioId, notas: notas, detalles: detalles, pendiente: true),
        nuevoContrato: () => Contrato(id: p.datos['contrato_id'] as String, creadoEn: p.fecha, creadoPor: p.usuarioNombre, pendiente: true),
      );
    }
    _clientes = base;
    conflictos = choques;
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

  /// Modifica el último movimiento del cliente. Devuelve (reabierta, saldada).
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
      final mias = pendientes.where((p) => !p.rechazada && p.usuarioId == u.id).toList();
      final enviadas = <String>[];
      for (var i = 0; i < mias.length; i += 50) {
        final lote = mias.sublist(i, (i + 50).clamp(0, mias.length));
        final r = await api.post('/sync/operaciones', {'operaciones': [for (final p in lote) p.paraServidor()]});
        for (final res in (r['resultados'] as List).cast<Map>()) {
          final id = res['id'] as String?;
          if (id == null) continue;
          if (res['estado'] == 'aplicada') {
            enviadas.add(id);
          } else {
            await almacen.rechazarPendiente(id, res['motivo'] as String? ?? 'Rechazada por el servidor.');
          }
        }
      }

      // 2. Descargar los clientes que cambiaron.
      var cursor = int.tryParse(await almacen.leer('cursor') ?? '') ?? 0;
      while (true) {
        final r = await api.get('/sync', {'desde': '$cursor'});
        await almacen.guardarClientes([for (final c in r['clientes'] as List) (c as Map).cast<String, dynamic>()]);
        await almacen.eliminarClientes([for (final id in r['eliminados'] as List? ?? const []) id as String]);
        cursor = r['cursor'] as int;
        await almacen.escribir('cursor', '$cursor');
        if (r['hay_mas'] != true) break;
      }

      // 3. Lo enviado ya está en la copia del servidor: se quita de la cola.
      await almacen.eliminarPendientes(enviadas);

      // 4. Notificaciones, contador de auditoría y token para el push.
      await _descargarNotificaciones();
      await _contarAuditoria();
      await _registrarPush();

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

  Future<void> _descargarNotificaciones() async {
    final r = await api.get('/notificaciones');
    final lista = [for (final n in r['notificaciones'] as List) (n as Map).cast<String, dynamic>()];
    final ultimaTexto = await almacen.leer('ultima_notificada');
    final maxId = lista.fold<int>(0, (m, n) => (n['id'] as int) > m ? n['id'] as int : m);
    if (ultimaTexto != null) {
      final ultima = int.parse(ultimaTexto);
      // Las más antiguas primero, para que la más reciente quede arriba en la barra.
      for (final n in lista.reversed) {
        if ((n['id'] as int) > ultima && n['leida_en'] == null) {
          final datos = (n['datos'] as Map?)?.cast<String, dynamic>();
          final tipo = n['tipo'] as String? ?? '';
          try {
            await notificador.mostrar(
                n['id'] as int, tituloNotificacion(tipo, n['titulo'] as String, datos), cuerpoNotificacion(tipo, n['mensaje'] as String? ?? '', datos),
                clienteId: n['cliente_id'] as String?, movimiento: tipo == 'movimiento');
          } catch (error) {
            debugPrint('No se pudo mostrar la notificación ${n['id']}: $error');
          }
        }
      }
    }
    // En el primer ingreso no se muestran las antiguas: solo las que lleguen después.
    if (ultimaTexto == null || maxId > int.parse(ultimaTexto)) await almacen.escribir('ultima_notificada', '$maxId');
  }

  /// Envía al servidor el token FCM de este celular si cambió (o si la sesión es nueva).
  Future<void> _registrarPush() async {
    final token = await mensajeria.token();
    if (token == null || token == await almacen.leer('push_registrado')) return;
    await api.post('/auth/push', {'token': token});
    await almacen.escribir('push_registrado', token);
  }

  /// Firebase renovó el token: se envía en la próxima sincronización.
  Future<void> tokenPushNuevo() async {
    await almacen.escribir('push_registrado', null);
    await sincronizar();
  }

  Future<void> _contarAuditoria() async {
    final vista = int.tryParse(await almacen.leer('auditoria_vista') ?? '');
    final r = await api.get('/auditoria/nuevos', {if (vista != null) 'desde': '$vista'});
    _auditoriaUltimo = r['ultimo'] as int;
    // En el primer ingreso (o con la pestaña abierta) todo cuenta como visto.
    if (vista == null || _auditoriaAbierta) {
      await verAuditoria();
    } else {
      auditoriaNuevos = r['nuevos'] as int;
    }
  }

  /// Se abrió (o se cerró) la pestaña Auditoría: el contador vuelve a cero.
  Future<void> abrirAuditoria(bool abierta) async {
    _auditoriaAbierta = abierta;
    if (abierta) await verAuditoria();
  }

  Future<void> verAuditoria() async {
    final ultimo = _auditoriaUltimo;
    if (auditoriaNuevos != 0) {
      auditoriaNuevos = 0;
      notifyListeners();
    }
    if (ultimo != null) await almacen.escribir('auditoria_vista', '$ultimo');
  }
}
