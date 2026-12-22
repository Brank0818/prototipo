/// Reglas de negocio (equivale a js/domain.js del prototipo).
///
/// - Los saldos nunca se guardan: se calculan con [saldoContrato].
/// - Los saldos pueden quedar negativos (el cliente pagó o devolvió de más).
/// - Como máximo una deuda activa por cliente; se salda sola cuando todos los
///   saldos llegan a cero y una deuda saldada no admite movimientos nuevos.
/// - Cualquier movimiento ya enviado al servidor puede modificarse o eliminarse.
library;

import 'catalogos.dart';
import 'formato.dart';
import 'modelos.dart';

/* ======================= Saldos ======================= */

class Saldo {
  int dinero;
  final Map<String, int> balones;

  Saldo([this.dinero = 0, Map<String, int>? balones]) : balones = {for (final id in idsBalones) id: balones?[id] ?? 0};

  Saldo copia() => Saldo(dinero, balones);

  bool get esCero => dinero == 0 && balones.values.every((v) => v == 0);
  int get totalBalones => balones.values.fold(0, (a, b) => a + b);

  /// Algún saldo de balones distinto de cero (debe balones o tiene balones a favor).
  bool get hayBalones => balones.values.any((v) => v != 0);

  void aplicar(Detalle d) {
    final c = d.info;
    if (c.esDinero) {
      dinero += c.signo * d.monto!;
    } else {
      balones[d.balon!] = balones[d.balon!]! + c.signo * d.cantidad!;
    }
  }

  void sumar(Iterable<Detalle> detalles) => detalles.forEach(aplicar);
}

Saldo saldoContrato(Contrato contrato, {Movimiento? excluir}) {
  final saldo = Saldo();
  for (final m in contrato.movimientos) {
    if (!identical(m, excluir)) saldo.sumar(m.detalles);
  }
  return saldo;
}

Contrato? contratoActivo(Cliente cliente) {
  for (final c in cliente.contratos) {
    if (c.activo) return c;
  }
  return null;
}

Saldo saldoCliente(Cliente cliente) {
  final activo = contratoActivo(cliente);
  return activo == null ? Saldo() : saldoContrato(activo);
}

/// Saldo de la deuda justo después del movimiento [movimientoId] (incluido), en el
/// orden en que se aplicaron. Es lo que debía el cliente en ese momento.
Saldo saldoHasta(Contrato contrato, String movimientoId) {
  final saldo = Saldo();
  for (final m in contrato.movimientos) {
    saldo.sumar(m.detalles);
    if (m.id == movimientoId) break;
  }
  return saldo;
}

/// Fecha del último movimiento de la deuda (o su creación si no tiene ninguno).
DateTime ultimaFechaMovimiento(Contrato contrato) {
  var ultima = contrato.creadoEn;
  for (final m in contrato.movimientos) {
    if (m.fecha.isAfter(ultima)) ultima = m.fecha;
  }
  return ultima;
}

/// Situación resumida de un cliente para listados.
class Situacion {
  final Contrato? activo;
  final Saldo saldo;

  /// Base de la antigüedad de la deuda: último movimiento del cliente.
  final DateTime? ultimoMovimientoEn;
  final bool inactivo;

  const Situacion(this.activo, this.saldo, this.ultimoMovimientoEn, this.inactivo);

  bool get conDeuda => !saldo.esCero;
}

Situacion situacion(Cliente cliente) {
  final activo = contratoActivo(cliente);
  return Situacion(
    activo,
    activo == null ? Saldo() : saldoContrato(activo),
    activo == null ? null : ultimaFechaMovimiento(activo),
    !cliente.activo,
  );
}

/* ======================= Saldos tras un movimiento ======================= */

/// Los saldos pueden quedar negativos: si el cliente paga o devuelve más de lo que debe,
/// la deuda sigue activa con saldo a favor del cliente. Devuelve si, con [detalles] sumados
/// a [actual], todos los saldos quedan en cero (la deuda se saldará).
bool saldaraCon(Saldo actual, List<Detalle> detalles) => (actual.copia()..sumar(detalles)).esCero;

/* ======================= Clientes ======================= */

DatosCliente limpiarDatosCliente(DatosCliente d) {
  final tipo = d.tipoDoc.trim().toUpperCase();
  return DatosCliente(
    nombre: mayusculas(d.nombre.trim().replaceAll(RegExp(r'\s+'), ' ')),
    tipoDoc: tipo,
    numDoc: tipo.isEmpty ? '' : d.numDoc.replaceAll(RegExp(r'\s+'), '').toUpperCase(),
    telefono: d.telefono.trim(),
    direccion: d.direccion.trim(),
  );
}

/// Errores por campo ('nombre', 'tipo_doc', 'num_doc', 'telefono', 'direccion').
/// [duplicado]: devuelve el nombre del cliente que ya tiene ese documento, si lo hay.
Map<String, String> validarCliente(DatosCliente d, {String? Function(String tipo, String numero)? duplicado}) {
  final errores = <String, String>{};
  if (d.nombre.isEmpty) {
    errores['nombre'] = 'Ingresa el nombre del cliente.';
  } else if (d.nombre.length < 3) {
    errores['nombre'] = 'El nombre debe tener al menos 3 caracteres.';
  } else if (d.nombre.length > 120) {
    errores['nombre'] = 'El nombre es demasiado largo.';
  }

  if (d.numDoc.isNotEmpty && d.tipoDoc.isEmpty) errores['tipo_doc'] = 'Selecciona el tipo de documento.';
  if (d.tipoDoc.isNotEmpty) {
    final tipo = tipoDocumento(d.tipoDoc);
    if (tipo == null) {
      errores['tipo_doc'] = 'Tipo de documento no válido.';
    } else if (d.numDoc.isNotEmpty && !tipo.patron.hasMatch(d.numDoc)) {
      errores['num_doc'] = 'Número no válido para ${tipo.etiqueta} (${tipo.pista}).';
    } else if (d.numDoc.isNotEmpty && duplicado != null) {
      final otro = duplicado(d.tipoDoc, d.numDoc);
      if (otro != null) errores['num_doc'] = 'Este documento ya pertenece a $otro.';
    }
  }

  if (d.telefono.isNotEmpty) {
    final digitos = d.telefono.replaceAll(RegExp(r'\D'), '');
    if (!RegExp(r'^[+\d][\d\s-]*$').hasMatch(d.telefono) || digitos.length < 6 || digitos.length > 15) {
      errores['telefono'] = 'Ingresa un teléfono válido (6 a 15 dígitos).';
    }
  }
  if (d.direccion.length > maxDireccion) errores['direccion'] = 'La dirección es demasiado larga.';
  return errores;
}

/* ======================= Movimientos ======================= */

/// Fila del formulario de movimientos (tal como la escribe el usuario).
class FilaMovimiento {
  String concepto;
  String importe;
  String balon;
  String cantidad;
  FilaMovimiento({this.concepto = deudaDinero, this.importe = '', this.balon = '', this.cantidad = ''});

  factory FilaMovimiento.desde(Detalle d) => d.info.esDinero
      ? FilaMovimiento(concepto: d.concepto, importe: solesEditable(d.monto!))
      : FilaMovimiento(concepto: d.concepto, balon: d.balon!, cantidad: '${d.cantidad}');
}

class FilasLeidas {
  final List<Detalle> detalles;

  /// Un mapa de errores por fila ('importe', 'balon', 'cantidad').
  final List<Map<String, String>> errores;
  const FilasLeidas(this.detalles, this.errores);
  bool get ok => detalles.isNotEmpty && errores.every((e) => e.isEmpty);
}

/// Valida las filas del formulario y las convierte en detalles.
FilasLeidas leerFilas(List<FilaMovimiento> filas) {
  final errores = [for (final _ in filas) <String, String>{}];
  final detalles = <Detalle>[];
  for (var i = 0; i < filas.length; i++) {
    final f = filas[i];
    final c = conceptos[f.concepto];
    if (c == null) {
      errores[i]['concepto'] = 'Selecciona un concepto.';
      continue;
    }
    if (c.esDinero) {
      final monto = leerSoles(f.importe);
      if (f.importe.trim().isEmpty) {
        errores[i]['importe'] = 'Ingresa el importe.';
      } else if (monto == null) {
        errores[i]['importe'] = 'Importe no válido (máximo 2 decimales).';
      } else if (monto <= 0) {
        errores[i]['importe'] = 'El importe debe ser mayor que cero.';
      } else if (monto > maxImporte) {
        errores[i]['importe'] = 'El importe es demasiado alto.';
      } else {
        detalles.add(Detalle.dinero(c.id, monto));
      }
    } else {
      final cantidad = int.tryParse(f.cantidad.trim());
      if (!idsBalones.contains(f.balon)) errores[i]['balon'] = 'Selecciona el tipo de balón.';
      if (cantidad == null || cantidad < 1) {
        errores[i]['cantidad'] = 'La cantidad debe ser un número entero mayor que cero.';
      } else if (cantidad > maxCantidadBalones) {
        errores[i]['cantidad'] = 'La cantidad es demasiado alta.';
      }
      if (errores[i].isEmpty) detalles.add(Detalle.balones(c.id, f.balon, cantidad!));
    }
  }
  return FilasLeidas(detalles, errores);
}

/// Valida detalles ya estructurados (los que llegan al servidor). Devuelve el error o null.
String? validarDetalles(List<Detalle> detalles) {
  if (detalles.isEmpty) return 'Agrega al menos un concepto al movimiento.';
  if (detalles.length > maxConceptos) return 'Un movimiento admite como máximo $maxConceptos conceptos.';
  final usados = <String>{};
  for (final d in detalles) {
    final c = conceptos[d.concepto];
    if (c == null) return 'Concepto no válido.';
    if (!usados.add(c.id)) return 'Cada concepto puede ir una sola vez en el movimiento.';
    if (c.esDinero) {
      if (d.monto == null || d.monto! <= 0) return 'El importe debe ser mayor que cero.';
      if (d.monto! > maxImporte) return 'El importe es demasiado alto.';
    } else {
      if (!idsBalones.contains(d.balon)) return 'Selecciona el tipo de balón.';
      if (d.cantidad == null || d.cantidad! < 1 || d.cantidad! > maxCantidadBalones) {
        return 'La cantidad de balones debe ser un número entero entre 1 y $maxCantidadBalones.';
      }
    }
  }
  if (detalles.any((d) => d.info.esDeuda) && detalles.any((d) => !d.info.esDeuda)) {
    return combinacionNoValida;
  }
  return null;
}

/// Solo se combinan conceptos del mismo lado (deudas con deudas, pagos con entregas).
const combinacionNoValida = 'Solo se puede combinar «Debe efectivo» con «Debe balon(es)», o «Pago efectivo» con «Entrega balon(es)».';

/// Lee detalles en JSON (lista de mapas). Devuelve null si el formato no es válido.
List<Detalle>? detallesDesdeJson(Object? json) {
  if (json is! List) return null;
  try {
    return [for (final d in json) Detalle.fromJson((d as Map).cast())];
  } catch (_) {
    return null;
  }
}

class Comprobacion {
  final String? error;
  final Contrato? activo;

  /// Se abrirá una deuda nueva.
  final bool abriraDeuda;

  /// Todos los saldos quedarán en cero.
  final bool saldara;
  const Comprobacion.ok({this.activo, this.abriraDeuda = false, this.saldara = false}) : error = null;
  const Comprobacion.error(String this.error)
      : activo = null,
        abriraDeuda = false,
        saldara = false;
  bool get ok => error == null;
}

/// Comprueba si el movimiento puede registrarse (sin guardar nada).
Comprobacion comprobarMovimiento(Cliente cliente, List<Detalle> detalles, String notas) {
  if (!cliente.activo) return const Comprobacion.error('El cliente está desactivado. Reactívalo para registrar movimientos.');
  final invalido = validarDetalles(detalles);
  if (invalido != null) return Comprobacion.error(invalido);
  if (notas.length > maxNotas) return const Comprobacion.error('Las observaciones no pueden superar $maxNotas caracteres.');

  final activo = contratoActivo(cliente);
  final incluyeDeuda = detalles.any((d) => d.info.esDeuda);
  if (activo == null && !incluyeDeuda) {
    return const Comprobacion.error('El cliente no tiene una deuda activa. Solo puedes registrar pagos o entregas cuando existe una deuda.');
  }
  final saldara = saldaraCon(activo == null ? Saldo() : saldoContrato(activo), detalles);
  return Comprobacion.ok(activo: activo, abriraDeuda: activo == null, saldara: saldara);
}

class ResultadoMovimiento {
  final Contrato contrato;
  final Movimiento movimiento;
  final bool deudaAbierta;
  final bool deudaSaldada;
  const ResultadoMovimiento(this.contrato, this.movimiento, this.deudaAbierta, this.deudaSaldada);
}

/// Registra el movimiento en la deuda activa; si no existe, abre una nueva con
/// [nuevoContrato]. Si los saldos quedan en cero, la deuda se salda.
/// Debe llamarse después de [comprobarMovimiento].
ResultadoMovimiento aplicarMovimiento(Cliente cliente, Movimiento movimiento, {required Contrato Function() nuevoContrato}) {
  var contrato = contratoActivo(cliente);
  var abierta = false;
  if (contrato == null) {
    contrato = nuevoContrato();
    cliente.contratos.add(contrato);
    abierta = true;
  }
  contrato.movimientos.add(movimiento);
  final saldada = saldoContrato(contrato).esCero;
  if (saldada) {
    contrato.estado = estadoCancelado;
    contrato.canceladoEn = movimiento.fecha;
    contrato.canceladoPor = movimiento.responsable;
  }
  return ResultadoMovimiento(contrato, movimiento, abierta, saldada);
}

/* ======================= Modificación y eliminación de movimientos ======================= */

/// Último movimiento del cliente (el aplicado más tarde), en cualquiera de sus deudas.
Movimiento? ultimoMovimiento(Cliente cliente) {
  Movimiento? ultimo;
  for (final c in cliente.contratos) {
    for (final m in c.movimientos) {
      if (ultimo == null || _posterior(m, ultimo)) ultimo = m;
    }
  }
  return ultimo;
}

/// Los pendientes de sincronizar (sin orden) van después de los confirmados.
bool _posterior(Movimiento a, Movimiento b) {
  if (a.orden == null) return true;
  if (b.orden == null) return false;
  return a.orden! >= b.orden!;
}

class Ubicacion {
  final Contrato contrato;
  final Movimiento movimiento;
  const Ubicacion(this.contrato, this.movimiento);
}

Ubicacion? buscarMovimiento(Cliente cliente, String movimientoId) {
  for (final c in cliente.contratos) {
    for (final m in c.movimientos) {
      if (m.id == movimientoId) return Ubicacion(c, m);
    }
  }
  return null;
}

class ComprobacionEdicion {
  final String? error;
  final Ubicacion? ubicacion;
  const ComprobacionEdicion.ok(Ubicacion this.ubicacion) : error = null;
  const ComprobacionEdicion.error(String this.error) : ubicacion = null;
  bool get ok => error == null;
}

/// Comprueba si el cliente puede eliminarse (solo un administrador, lo controla el servidor).
/// Solo se eliminan clientes desactivados (que por eso ya no tienen deuda).
String? comprobarEliminacion(Cliente cliente) {
  if (cliente.activo) return 'Solo se pueden eliminar clientes desactivados. Desactívalo primero.';
  if (situacion(cliente).conDeuda) return 'No se puede eliminar un cliente con deuda pendiente.';
  return null;
}

/// Para eliminar un cliente hay que escribir su nombre (sin importar mayúsculas ni espacios de más).
bool nombreConfirmado(Cliente cliente, String escrito) => limpiarDatosCliente(DatosCliente(nombre: escrito)).nombre == cliente.nombre;

/// Solo se eliminan deudas saldadas (con sus movimientos); la deuda activa nunca.
String? comprobarEliminacionContrato(Cliente cliente, String contratoId) {
  final k = cliente.contratos.where((k) => k.id == contratoId).firstOrNull;
  if (k == null) return 'La deuda no existe.';
  if (k.activo) return 'Solo se pueden eliminar deudas saldadas.';
  if (k.pendiente || k.movimientos.any((m) => m.pendiente)) return 'La deuda tiene movimientos sin enviar al servidor.';
  return null;
}

/// Busca un movimiento que pueda modificarse o eliminarse: cliente activo y movimiento ya en el servidor.
ComprobacionEdicion _movimientoModificable(Cliente cliente, String movimientoId, String accion) {
  if (!cliente.activo) return ComprobacionEdicion.error('El cliente está desactivado. Reactívalo para $accion movimientos.');
  final u = buscarMovimiento(cliente, movimientoId);
  if (u == null) return const ComprobacionEdicion.error('El movimiento no existe.');
  if (u.movimiento.pendiente) return const ComprobacionEdicion.error('El movimiento aún no se envió al servidor.');
  return ComprobacionEdicion.ok(u);
}

/// Una deuda saldada que vuelve a tener saldo se reabre, pero solo si el cliente no tiene otra activa.
String? _choqueAlReabrir(Cliente cliente, Contrato contrato, {required bool quedaEnCero}) {
  if (contrato.activo || quedaEnCero) return null;
  final activo = contratoActivo(cliente);
  if (activo == null || identical(activo, contrato)) return null;
  return 'El cliente ya tiene la deuda activa ${activo.etiqueta}; solo puede haber una deuda activa a la vez.';
}

/// Comprueba si el movimiento puede modificarse con los nuevos conceptos (sin guardar nada).
/// Cualquier movimiento del cliente puede modificarse; los saldos pueden quedar negativos.
ComprobacionEdicion comprobarEdicion(Cliente cliente, String movimientoId, List<Detalle> detalles, String notas) {
  final chk = _movimientoModificable(cliente, movimientoId, 'modificar');
  if (!chk.ok) return chk;
  final u = chk.ubicacion!;
  final invalido = validarDetalles(detalles);
  if (invalido != null) return ComprobacionEdicion.error(invalido);
  if (notas.length > maxNotas) return const ComprobacionEdicion.error('Las observaciones no pueden superar $maxNotas caracteres.');

  final cero = saldaraCon(saldoContrato(u.contrato, excluir: u.movimiento), detalles);
  final choque = _choqueAlReabrir(cliente, u.contrato, quedaEnCero: cero);
  return choque == null ? chk : ComprobacionEdicion.error(choque);
}

/// Comprueba si el movimiento puede eliminarse (sin guardar nada). Si era el único de su
/// deuda, la deuda también se elimina.
ComprobacionEdicion comprobarEliminacionMovimiento(Cliente cliente, String movimientoId) {
  final chk = _movimientoModificable(cliente, movimientoId, 'eliminar');
  if (!chk.ok) return chk;
  final u = chk.ubicacion!;
  final quedaVacia = u.contrato.movimientos.length == 1;
  final cero = quedaVacia || saldoContrato(u.contrato, excluir: u.movimiento).esCero;
  final choque = _choqueAlReabrir(cliente, u.contrato, quedaEnCero: cero);
  return choque == null ? chk : ComprobacionEdicion.error(choque);
}

class ResultadoEdicion {
  final bool reabierta;
  final bool saldada;
  final String antes;
  final String ahora;
  const ResultadoEdicion(this.reabierta, this.saldada, this.antes, this.ahora);
}

/// Sustituye los conceptos y observaciones (conserva fecha y responsable) y
/// recalcula: una deuda saldada que deja de estar en cero se reabre; una
/// activa que queda en cero se salda. Debe llamarse después de [comprobarEdicion].
ResultadoEdicion aplicarEdicion(Ubicacion u, List<Detalle> detalles, String notas, {required String usuario, required DateTime fecha}) {
  final antes = describirMovimiento(u.movimiento);
  u.movimiento.detalles = List.of(detalles);
  u.movimiento.notas = notas;
  final ahora = describirMovimiento(u.movimiento);
  final (reabierta, saldada) = _recalcularEstado(u.contrato, usuario, fecha);
  return ResultadoEdicion(reabierta, saldada, antes, ahora);
}

class ResultadoEliminacion {
  final bool reabierta;
  final bool saldada;

  /// Era el único movimiento de su deuda: la deuda también se eliminó.
  final bool deudaEliminada;

  /// Conceptos y observaciones del movimiento eliminado (para la auditoría).
  final String descripcion;
  const ResultadoEliminacion(this.reabierta, this.saldada, this.deudaEliminada, this.descripcion);
}

/// Quita el movimiento de su deuda y recalcula como [aplicarEdicion]; si la deuda queda
/// sin movimientos, se quita del cliente. Debe llamarse después de [comprobarEliminacionMovimiento].
ResultadoEliminacion aplicarEliminacionMovimiento(Cliente cliente, Ubicacion u, {required String usuario, required DateTime fecha}) {
  final descripcion = describirMovimiento(u.movimiento);
  u.contrato.movimientos.remove(u.movimiento);
  if (u.contrato.movimientos.isEmpty) {
    cliente.contratos.remove(u.contrato);
    return ResultadoEliminacion(false, false, true, descripcion);
  }
  final (reabierta, saldada) = _recalcularEstado(u.contrato, usuario, fecha);
  return ResultadoEliminacion(reabierta, saldada, false, descripcion);
}

/// Una deuda saldada que deja de estar en cero se reabre; una activa que queda en cero se salda.
(bool reabierta, bool saldada) _recalcularEstado(Contrato k, String usuario, DateTime fecha) {
  final cero = saldoContrato(k).esCero;
  final reabierta = !k.activo && !cero;
  final saldada = k.activo && cero;
  if (reabierta) {
    k.estado = estadoActivo;
    k.canceladoEn = null;
    k.canceladoPor = null;
    k.reabiertoEn = fecha;
    k.reabiertoPor = usuario;
  }
  if (saldada) {
    k.estado = estadoCancelado;
    k.canceladoEn = fecha;
    k.canceladoPor = usuario;
  }
  return (reabierta, saldada);
}

/// Conceptos y observaciones de un movimiento (para la auditoría).
String describirMovimiento(Movimiento m) => describirDetalles(m.detalles) + (m.notas.isNotEmpty ? ' («${m.notas}»)' : '');

/// Texto legible de unos conceptos (para la auditoría).
String describirDetalles(List<Detalle> detalles) => detalles.map((d) {
      final c = d.info;
      return '${c.etiqueta} ${c.esDinero ? formatoSoles(d.monto!) : '${d.cantidad} × ${d.balon} kg'}';
    }).join(', ');

/// Texto de un concepto con signo: "+ S/ 12.00" o "− 2 × 10 kg".
String valorDetalle(Detalle d) {
  final c = d.info;
  final signo = c.esDeuda ? '+' : '−';
  return c.esDinero ? '$signo ${formatoSoles(d.monto!)}' : '$signo ${d.cantidad} × ${d.balon} kg';
}

/* ======================= Listados ======================= */

class ClienteListado {
  final Cliente cliente;
  final Situacion situacion;
  const ClienteListado(this.cliente, this.situacion);
}

bool coincide(Cliente c, String consulta) {
  final q = normalizar(consulta);
  if (q.isEmpty) return true;
  return normalizar(c.nombre).contains(q) || (c.numDoc.isNotEmpty && normalizar(c.numDoc).contains(q.replaceAll(RegExp(r'\s+'), '')));
}

int compararNombres(String a, String b) => normalizar(a).compareTo(normalizar(b));

class Agrupados {
  final List<ClienteListado> conDeuda;
  final List<ClienteListado> sinDeuda;
  const Agrupados(this.conDeuda, this.sinDeuda);
}

/// Con deuda (último movimiento más antiguo primero) y sin deuda (alfabético, inactivos al final).
Agrupados agruparClientes(Iterable<Cliente> clientes) {
  final con = <ClienteListado>[];
  final sin = <ClienteListado>[];
  for (final c in clientes) {
    final s = situacion(c);
    (s.conDeuda ? con : sin).add(ClienteListado(c, s));
  }
  con.sort((a, b) => a.situacion.ultimoMovimientoEn!.compareTo(b.situacion.ultimoMovimientoEn!));
  sin.sort((a, b) {
    final porEstado = (a.situacion.inactivo ? 1 : 0) - (b.situacion.inactivo ? 1 : 0);
    return porEstado != 0 ? porEstado : compararNombres(a.cliente.nombre, b.cliente.nombre);
  });
  return Agrupados(con, sin);
}

/// Filtros de la lista de clientes (se pueden combinar). No son exclusivos: «Balones» muestra a quien
/// debe balones aunque también deba dinero, y «Dinero» a quien debe dinero aunque también deba balones.
/// Un saldo negativo (a favor del cliente) también cuenta: es una deuda negativa.
/// Los filtros activos se suman: aparece quien cumpla cualquiera de ellos (p. ej. «Balones» + «Más de 3 días»
/// muestra a quien debe balones y también a quien lleva más de 3 días con deuda). Sin deuda no pasa ninguno.
class FiltrosDeuda {
  /// Saldo de balones (de cualquier tipo) distinto de cero, deba o no dinero.
  final bool soloBalones;

  /// Saldo de dinero distinto de cero, deba o no balones.
  final bool soloDinero;

  /// Su último movimiento tiene más de [diasAntiguedad] días.
  final bool antiguos;

  static const diasAntiguedad = 3;

  const FiltrosDeuda({this.soloBalones = false, this.soloDinero = false, this.antiguos = false});

  bool get activos => soloBalones || soloDinero || antiguos;

  FiltrosDeuda copiar({bool? soloBalones, bool? soloDinero, bool? antiguos}) => FiltrosDeuda(
      soloBalones: soloBalones ?? this.soloBalones, soloDinero: soloDinero ?? this.soloDinero, antiguos: antiguos ?? this.antiguos);

  bool acepta(Situacion s, DateTime ahora) {
    if (!activos) return true;
    if (!s.conDeuda) return false;
    final b = s.saldo;
    final desde = s.ultimoMovimientoEn;
    return (soloBalones && b.hayBalones) ||
        (soloDinero && b.dinero != 0) ||
        (antiguos && desde != null && ahora.difference(desde) > const Duration(days: diasAntiguedad));
  }

  List<ClienteListado> aplicar(Iterable<ClienteListado> lista, DateTime ahora) => [for (final x in lista) if (acepta(x.situacion, ahora)) x];
}

/// Búsqueda: una sola lista alfabética.
List<ClienteListado> buscarClientes(Iterable<Cliente> clientes, String consulta) {
  final r = [for (final c in clientes) if (coincide(c, consulta)) ClienteListado(c, situacion(c))];
  r.sort((a, b) => compararNombres(a.cliente.nombre, b.cliente.nombre));
  return r;
}
