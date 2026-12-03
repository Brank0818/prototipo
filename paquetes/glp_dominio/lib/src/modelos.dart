/// Modelo de datos de GLP Control.
///
///   Cliente   { contratos[] }        (en la UI un contrato se llama «deuda»)
///   Contrato  { movimientos[] }      estado: 'activo' | 'cancelado'
///   Movimiento { detalles[] }
///   Detalle   { concepto, monto }              -> conceptos de dinero (céntimos)
///             { concepto, balon, cantidad }    -> conceptos de balones
library;

import 'catalogos.dart';

DateTime _fecha(Object? v) => DateTime.parse(v as String).toUtc();
DateTime? _fechaONula(Object? v) => v == null ? null : _fecha(v);
String? _iso(DateTime? d) => d?.toUtc().toIso8601String();

class Detalle {
  final String concepto;
  final int? monto;
  final String? balon;
  final int? cantidad;

  const Detalle.dinero(this.concepto, int this.monto)
      : balon = null,
        cantidad = null;
  const Detalle.balones(this.concepto, String this.balon, int this.cantidad) : monto = null;

  Concepto get info => conceptos[concepto]!;

  factory Detalle.fromJson(Map<String, Object?> j) {
    final c = j['concepto'] as String;
    if (conceptos[c]?.esDinero ?? false) return Detalle.dinero(c, (j['monto'] as num).toInt());
    return Detalle.balones(c, j['balon'] as String, (j['cantidad'] as num).toInt());
  }

  Map<String, Object?> toJson() => {
        'concepto': concepto,
        if (monto != null) 'monto': monto,
        if (balon != null) 'balon': balon,
        if (cantidad != null) 'cantidad': cantidad,
      };

  @override
  bool operator ==(Object other) =>
      other is Detalle && other.concepto == concepto && other.monto == monto && other.balon == balon && other.cantidad == cantidad;

  @override
  int get hashCode => Object.hash(concepto, monto, balon, cantidad);
}

class Movimiento {
  final String id;

  /// Cuándo ocurrió (hora del dispositivo que lo registró).
  final DateTime fecha;
  final String responsable;
  final String? responsableId;
  String notas;
  List<Detalle> detalles;

  /// Orden de aplicación asignado por el servidor (null mientras está pendiente de sincronizar).
  final int? orden;

  /// Registrado en este dispositivo y aún no confirmado por el servidor.
  final bool pendiente;

  Movimiento({
    required this.id,
    required this.fecha,
    required this.responsable,
    this.responsableId,
    this.notas = '',
    required this.detalles,
    this.orden,
    this.pendiente = false,
  });

  factory Movimiento.fromJson(Map<String, Object?> j) => Movimiento(
        id: j['id'] as String,
        fecha: _fecha(j['fecha']),
        responsable: j['responsable'] as String? ?? '',
        responsableId: j['responsable_id'] as String?,
        notas: j['notas'] as String? ?? '',
        detalles: [for (final d in j['detalles'] as List) Detalle.fromJson((d as Map).cast())],
        orden: (j['orden'] as num?)?.toInt(),
        pendiente: j['pendiente'] as bool? ?? false,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'fecha': _iso(fecha),
        'responsable': responsable,
        'responsable_id': responsableId,
        'notas': notas,
        'detalles': [for (final d in detalles) d.toJson()],
        'orden': orden,
        if (pendiente) 'pendiente': true,
      };
}

const estadoActivo = 'activo';
const estadoCancelado = 'cancelado';
const estadoInactivo = 'inactivo';

class Contrato {
  final String id;

  /// Código «DE-0001». Lo asigna el servidor; es null si la deuda se abrió sin conexión.
  final String? codigo;
  String estado;
  final DateTime creadoEn;
  final String creadoPor;
  DateTime? canceladoEn;
  String? canceladoPor;
  DateTime? reabiertoEn;
  String? reabiertoPor;
  final List<Movimiento> movimientos;
  final bool pendiente;

  Contrato({
    required this.id,
    this.codigo,
    this.estado = estadoActivo,
    required this.creadoEn,
    required this.creadoPor,
    this.canceladoEn,
    this.canceladoPor,
    this.reabiertoEn,
    this.reabiertoPor,
    List<Movimiento>? movimientos,
    this.pendiente = false,
  }) : movimientos = movimientos ?? [];

  bool get activo => estado == estadoActivo;

  /// Código para mostrar ("DE-0001" o "Deuda nueva" si aún no se sincronizó).
  String get etiqueta => codigo ?? 'Deuda nueva';

  factory Contrato.fromJson(Map<String, Object?> j) => Contrato(
        id: j['id'] as String,
        codigo: j['codigo'] as String?,
        estado: j['estado'] as String,
        creadoEn: _fecha(j['creado_en']),
        creadoPor: j['creado_por'] as String? ?? '',
        canceladoEn: _fechaONula(j['cancelado_en']),
        canceladoPor: j['cancelado_por'] as String?,
        reabiertoEn: _fechaONula(j['reabierto_en']),
        reabiertoPor: j['reabierto_por'] as String?,
        movimientos: [for (final m in j['movimientos'] as List? ?? const []) Movimiento.fromJson((m as Map).cast())],
        pendiente: j['pendiente'] as bool? ?? false,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'codigo': codigo,
        'estado': estado,
        'creado_en': _iso(creadoEn),
        'creado_por': creadoPor,
        'cancelado_en': _iso(canceladoEn),
        'cancelado_por': canceladoPor,
        'reabierto_en': _iso(reabiertoEn),
        'reabierto_por': reabiertoPor,
        'movimientos': [for (final m in movimientos) m.toJson()],
        if (pendiente) 'pendiente': true,
      };
}

/// Datos editables de un cliente.
class DatosCliente {
  final String nombre;
  final String tipoDoc;
  final String numDoc;
  final String telefono;
  final String direccion;

  const DatosCliente({required this.nombre, this.tipoDoc = '', this.numDoc = '', this.telefono = '', this.direccion = ''});

  factory DatosCliente.fromJson(Map<String, Object?> j) => DatosCliente(
        nombre: j['nombre'] as String? ?? '',
        tipoDoc: j['tipo_doc'] as String? ?? '',
        numDoc: j['num_doc'] as String? ?? '',
        telefono: j['telefono'] as String? ?? '',
        direccion: j['direccion'] as String? ?? '',
      );

  Map<String, Object?> toJson() => {
        'nombre': nombre,
        'tipo_doc': tipoDoc,
        'num_doc': numDoc,
        'telefono': telefono,
        'direccion': direccion,
      };
}

class Cliente {
  final String id;
  String nombre;
  String tipoDoc;
  String numDoc;
  String telefono;
  String direccion;
  String estado;
  final DateTime creadoEn;
  DateTime actualizadoEn;

  /// Versión de sincronización (sube cada vez que cambia algo del cliente en el servidor).
  final int version;
  final List<Contrato> contratos;

  /// Registrado en este dispositivo y aún no confirmado por el servidor.
  final bool pendiente;

  Cliente({
    required this.id,
    required this.nombre,
    this.tipoDoc = '',
    this.numDoc = '',
    this.telefono = '',
    this.direccion = '',
    this.estado = estadoActivo,
    required this.creadoEn,
    DateTime? actualizadoEn,
    this.version = 0,
    List<Contrato>? contratos,
    this.pendiente = false,
  })  : actualizadoEn = actualizadoEn ?? creadoEn,
        contratos = contratos ?? [];

  bool get activo => estado == estadoActivo;

  DatosCliente get datos => DatosCliente(nombre: nombre, tipoDoc: tipoDoc, numDoc: numDoc, telefono: telefono, direccion: direccion);

  /// "DNI 45781236" o '' si no tiene documento.
  String get documento {
    if (tipoDoc.isEmpty || numDoc.isEmpty) return '';
    return '${tipoDocumento(tipoDoc)?.etiqueta ?? tipoDoc} $numDoc';
  }

  factory Cliente.fromJson(Map<String, Object?> j) => Cliente(
        id: j['id'] as String,
        nombre: j['nombre'] as String,
        tipoDoc: j['tipo_doc'] as String? ?? '',
        numDoc: j['num_doc'] as String? ?? '',
        telefono: j['telefono'] as String? ?? '',
        direccion: j['direccion'] as String? ?? '',
        estado: j['estado'] as String? ?? estadoActivo,
        creadoEn: _fecha(j['creado_en']),
        actualizadoEn: _fechaONula(j['actualizado_en']),
        version: (j['version'] as num?)?.toInt() ?? 0,
        contratos: [for (final c in j['contratos'] as List? ?? const []) Contrato.fromJson((c as Map).cast())],
        pendiente: j['pendiente'] as bool? ?? false,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'nombre': nombre,
        'tipo_doc': tipoDoc,
        'num_doc': numDoc,
        'telefono': telefono,
        'direccion': direccion,
        'estado': estado,
        'creado_en': _iso(creadoEn),
        'actualizado_en': _iso(actualizadoEn),
        'version': version,
        'contratos': [for (final c in contratos) c.toJson()],
        if (pendiente) 'pendiente': true,
      };

  /// Copia profunda (para aplicar operaciones pendientes sin tocar la copia del servidor).
  Cliente copia() => Cliente.fromJson(toJson());
}

class Usuario {
  final String id;
  final String usuario;
  final String nombre;
  final String rol;
  final bool activo;

  const Usuario({required this.id, required this.usuario, required this.nombre, required this.rol, this.activo = true});

  bool get esAdmin => rol == rolAdmin;
  String get etiquetaRol => esAdmin ? 'Administrador' : 'Trabajador';

  factory Usuario.fromJson(Map<String, Object?> j) => Usuario(
        id: j['id'] as String,
        usuario: j['usuario'] as String,
        nombre: j['nombre'] as String,
        rol: j['rol'] as String,
        activo: j['activo'] as bool? ?? true,
      );

  Map<String, Object?> toJson() => {'id': id, 'usuario': usuario, 'nombre': nombre, 'rol': rol, 'activo': activo};
}
