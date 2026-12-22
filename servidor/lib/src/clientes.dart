import 'dart:math';

import 'package:glp_dominio/glp_dominio.dart';
import 'package:postgres/postgres.dart';

import 'bd.dart';
import 'errores.dart';
import 'sesiones.dart';

/// Operación de negocio rechazada (no se aplica nada).
class Rechazo implements Exception {
  final String motivo;
  const Rechazo(this.motivo);
}

String nuevoUuid() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

/// Fecha enviada por el dispositivo: nunca en el futuro (tolera 5 minutos de desfase de reloj).
DateTime fechaOperacion(Object? v) {
  final ahora = DateTime.now().toUtc();
  final f = v is String ? DateTime.tryParse(v)?.toUtc() : null;
  if (f == null || f.isAfter(ahora.add(const Duration(minutes: 5)))) return ahora;
  return f.isAfter(ahora) ? ahora : f;
}

/// Clientes con sus deudas, movimientos y detalles; también aplica las operaciones.
class ServicioClientes {
  final BaseDatos bd;
  ServicioClientes(this.bd);

  /* ======================= Lectura ======================= */

  /// Carga clientes completos. Con [bloquear] toma el bloqueo de fila del cliente
  /// (serializa todas las escrituras de ese cliente hasta el fin de la transacción).
  Future<List<Cliente>> cargar(Session s, List<String> ids, {bool bloquear = false}) async {
    if (ids.isEmpty) return [];
    final filasC = await s.execute(
      Sql.named('select id, nombre, tipo_doc, num_doc, telefono, direccion, estado, creado_en, actualizado_en, version '
          'from clientes where id = any(@ids:_uuid) order by nombre${bloquear ? ' for update' : ''}'),
      parameters: {'ids': ids},
    );
    final clientes = <String, Cliente>{};
    for (final r in filasC) {
      final f = r.toColumnMap();
      clientes[f['id'] as String] = Cliente(
        id: f['id'] as String,
        nombre: f['nombre'] as String,
        tipoDoc: f['tipo_doc'] as String,
        numDoc: f['num_doc'] as String,
        telefono: f['telefono'] as String,
        direccion: f['direccion'] as String,
        estado: f['estado'] as String,
        creadoEn: f['creado_en'] as DateTime,
        actualizadoEn: f['actualizado_en'] as DateTime,
        version: f['version'] as int,
      );
    }
    if (clientes.isEmpty) return [];

    final contratos = <String, Contrato>{};
    final filasK = await s.execute(
      Sql.named('select id, cliente_id, codigo, estado, creado_en, creado_por, cancelado_en, cancelado_por, reabierto_en, reabierto_por '
          'from contratos where cliente_id = any(@ids:_uuid) order by numero'),
      parameters: {'ids': clientes.keys.toList()},
    );
    for (final r in filasK) {
      final f = r.toColumnMap();
      final k = Contrato(
        id: f['id'] as String,
        codigo: f['codigo'] as String,
        estado: f['estado'] as String,
        creadoEn: f['creado_en'] as DateTime,
        creadoPor: f['creado_por'] as String,
        canceladoEn: f['cancelado_en'] as DateTime?,
        canceladoPor: f['cancelado_por'] as String?,
        reabiertoEn: f['reabierto_en'] as DateTime?,
        reabiertoPor: f['reabierto_por'] as String?,
      );
      contratos[k.id] = k;
      clientes[f['cliente_id']]!.contratos.add(k);
    }
    if (contratos.isEmpty) return clientes.values.toList();

    final filasM = await s.execute(
      Sql.named('select m.id, m.contrato_id, m.orden, m.fecha, m.responsable_id, m.responsable_nombre, m.notas, '
          "coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('concepto', d.concepto, 'monto', d.monto, 'balon', d.balon, 'cantidad', d.cantidad)) "
          "order by d.posicion) filter (where d.concepto is not null), '[]') as detalles "
          'from movimientos m left join movimiento_detalles d on d.movimiento_id = m.id '
          'where m.cliente_id = any(@ids:_uuid) group by m.id order by m.orden'),
      parameters: {'ids': clientes.keys.toList()},
    );
    for (final r in filasM) {
      final f = r.toColumnMap();
      contratos[f['contrato_id']]!.movimientos.add(Movimiento(
            id: f['id'] as String,
            fecha: f['fecha'] as DateTime,
            responsable: f['responsable_nombre'] as String,
            responsableId: f['responsable_id'] as String,
            notas: f['notas'] as String,
            detalles: detallesDesdeJson(f['detalles'])!,
            orden: f['orden'] as int,
          ));
    }
    return clientes.values.toList();
  }

  /// Transacción de solo lectura con una instantánea fija.
  static final lectura = TransactionSettings(isolationLevel: IsolationLevel.repeatableRead, accessMode: AccessMode.readOnly);

  Future<Cliente> cargarUno(Session s, String id, {bool bloquear = false}) async {
    if (!esUuid(id)) throw const ErrorApi.noEncontrado('El cliente no existe.');
    final r = await cargar(s, [id], bloquear: bloquear);
    if (r.isEmpty) throw const ErrorApi.noEncontrado('El cliente no existe.');
    return r.first;
  }

  /// Un cliente completo, leído en una transacción de solo lectura.
  Future<Cliente> obtener(String id) => bd.pool.runTx(settings: lectura, (s) => cargarUno(s, id));

  /// Clientes que cambiaron después de la versión [desde] (sincronización incremental).
  Future<({List<Cliente> clientes, List<String> eliminados, int cursor, bool hayMas})> cambiosDesde(int desde, int limite) async {
    // Instantánea única: clientes, deudas y movimientos coherentes entre sí.
    return bd.pool.runTx(settings: lectura, (s) async {
      // Clientes cambiados y clientes eliminados comparten la misma secuencia de versiones.
      final filas = await s.execute(
        Sql.named('select id, version, false from clientes where version > @v:int8 '
            'union all select id, version, true from clientes_eliminados where version > @v:int8 '
            'order by 2 limit @l:int4'),
        parameters: {'v': desde, 'l': limite + 1},
      );
      final hayMas = filas.length > limite;
      final tomadas = filas.take(limite).toList();
      final clientes = await cargar(s, [for (final f in tomadas) if (f[2] != true) f[0] as String]);
      final eliminados = [for (final f in tomadas) if (f[2] == true) f[0] as String];
      final cursor = tomadas.isEmpty ? desde : tomadas.last[1] as int;
      return (clientes: clientes, eliminados: eliminados, cursor: cursor, hayMas: hayMas);
    });
  }

  /* ======================= Operaciones de los dispositivos (con o sin conexión) ======================= */

  /// Aplica una operación registrada en un dispositivo. Idempotente por su id.
  /// Nunca lanza errores de negocio: devuelve {id, estado: aplicada | rechazada, motivo?, aviso?}.
  Future<Map<String, Object?>> procesarOperacion(Actor actor, Map<String, Object?> op) async {
    final opId = op['id'];
    final opTipo = op['tipo'];
    final opCliente = op['cliente_id'];
    final opDatos = op['datos'];
    if (!esUuid(opId) || !esUuid(opCliente) || opDatos is! Map || (opTipo != 'crear_cliente' && opTipo != 'registrar_movimiento')) {
      return {'id': opId, 'estado': 'rechazada', 'motivo': 'Operación con formato no válido.'};
    }
    final id = opId as String;
    final tipo = opTipo as String;
    final clienteId = opCliente as String;
    final datos = opDatos.cast<String, Object?>();
    final fecha = fechaOperacion(op['fecha']);

    final previa = await bd.pool.execute(Sql.named('select estado, motivo, aviso, usuario_id from operaciones where id = @id:uuid'), parameters: {'id': id});
    if (previa.isNotEmpty) {
      final f = previa.first.toColumnMap();
      if (f['usuario_id'] != actor.id) return {'id': id, 'estado': 'rechazada', 'motivo': 'Operación duplicada.'};
      return {'id': id, 'estado': f['estado'], 'motivo': f['motivo'], 'aviso': f['aviso'], 'duplicada': true};
    }

    try {
      return await bd.pool.runTx((tx) async {
        // Un Rechazo sale de runTx y deshace la transacción.
        String? aviso;
        if (tipo == 'crear_cliente') {
          aviso = await _crearCliente(tx, actor, clienteId, DatosCliente.fromJson(datos), fecha);
        } else {
          await _registrarMovimiento(tx, actor, id, clienteId, datos, fecha);
        }
        await _guardarOperacion(tx, actor, id, tipo, clienteId, datos, fecha, 'aplicada', aviso: aviso);
        if (aviso != null) {
          await notificar(tx,
              usuarios: {actor.id, ...await administradores(tx)},
              tipo: 'aviso',
              titulo: 'Cliente registrado sin documento',
              mensaje: aviso,
              clienteId: clienteId);
        }
        return {'id': id, 'estado': 'aplicada', 'aviso': ?aviso};
      });
    } on Rechazo catch (r) {
      return _rechazar(actor, id, tipo, clienteId, datos, fecha, r.motivo);
    } on ServerException catch (e) {
      if (e.code == '23505') {
        // La misma operación llegó dos veces a la vez: se devuelve lo que guardó la primera.
        final otra = await bd.pool.execute(Sql.named('select estado, motivo, aviso from operaciones where id = @id:uuid'), parameters: {'id': id});
        if (otra.isNotEmpty) {
          final f = otra.first.toColumnMap();
          return {'id': id, 'estado': f['estado'], 'motivo': f['motivo'], 'aviso': f['aviso'], 'duplicada': true};
        }
      }
      // Respaldo: una regla de la base de datos frenó la operación.
      return _rechazar(actor, id, tipo, clienteId, datos, fecha, 'La base de datos rechazó la operación (${e.code}).');
    }
  }

  Future<void> _guardarOperacion(Session tx, Actor actor, String id, String tipo, String clienteId, Map datos, DateTime fecha, String estado,
      {String? motivo, String? aviso}) async {
    await tx.execute(
      Sql.named('insert into operaciones (id, usuario_id, tipo, cliente_id, datos, fecha_dispositivo, estado, motivo, aviso) '
          'values (@id:uuid, @u:uuid, @tipo, @cliente:uuid, @datos:jsonb, @fecha:timestamptz, @estado, @motivo, @aviso)'),
      parameters: {
        'id': id, 'u': actor.id, 'tipo': tipo, 'cliente': clienteId, 'datos': datos, 'fecha': fecha, //
        'estado': estado, 'motivo': motivo, 'aviso': aviso,
      },
    );
  }

  Future<Map<String, Object?>> _rechazar(Actor actor, String id, String tipo, String clienteId, Map datos, DateTime fecha, String motivo) async {
    await bd.pool.runTx((tx) async {
      final existe = (await tx.execute(Sql.named('select 1 from clientes where id = @id:uuid'), parameters: {'id': clienteId})).isNotEmpty;
      final nombre = existe
          ? (await tx.execute(Sql.named('select nombre from clientes where id = @id:uuid'), parameters: {'id': clienteId})).first[0] as String
          : (datos['nombre'] as String? ?? 'cliente nuevo').toUpperCase();
      await _guardarOperacion(tx, actor, id, tipo, clienteId, datos, fecha, 'rechazada', motivo: motivo);
      final que = tipo == 'crear_cliente' ? 'Registro de cliente' : 'Movimiento';
      await auditar(tx,
          tipo: 'sincronizacion',
          accion: 'Operación rechazada',
          descripcion: '$que de $nombre registrado el ${formatoFechaHora(fecha)} · $motivo',
          usuario: actor,
          clienteId: existe ? clienteId : null);
      await notificar(tx,
          usuarios: {actor.id, ...await administradores(tx)},
          tipo: 'rechazo',
          titulo: '$que no aplicado · $nombre',
          mensaje: 'Registrado por ${actor.nombre} el ${formatoFechaHora(fecha)}. $motivo',
          clienteId: existe ? clienteId : null,
          clave: 'rechazo:$id');
    });
    return {'id': id, 'estado': 'rechazada', 'motivo': motivo};
  }

  /// Devuelve un aviso si el cliente se registró con cambios (documento duplicado).
  Future<String?> _crearCliente(Session tx, Actor actor, String id, DatosCliente bruto, DateTime fecha) async {
    final existe = await tx.execute(Sql.named('select 1 from clientes where id = @id:uuid'), parameters: {'id': id});
    if (existe.isNotEmpty) throw const Rechazo('El cliente ya estaba registrado.');
    var datos = limpiarDatosCliente(bruto);
    final errores = validarCliente(datos);
    if (errores.isNotEmpty) throw Rechazo(errores.values.first);

    String? aviso;
    final otro = await _duenoDocumento(tx, datos.tipoDoc, datos.numDoc, null);
    if (otro != null) {
      // Dos trabajadores registraron al mismo cliente sin conexión: se guarda sin
      // documento para no perder los movimientos que dependen de él.
      aviso = '${datos.nombre} se registró sin documento: ${tipoDocumento(datos.tipoDoc)?.etiqueta ?? datos.tipoDoc} ${datos.numDoc} ya pertenece a $otro.';
      datos = DatosCliente(nombre: datos.nombre, telefono: datos.telefono, direccion: datos.direccion);
    }
    await tx.execute(
      Sql.named('insert into clientes (id, nombre, tipo_doc, num_doc, telefono, direccion, creado_en, actualizado_en, creado_por) '
          'values (@id:uuid, @nombre, @tipo, @num, @tel, @dir, @fecha:timestamptz, @fecha:timestamptz, @u:uuid)'),
      parameters: {
        'id': id, 'nombre': datos.nombre, 'tipo': datos.tipoDoc, 'num': datos.numDoc, //
        'tel': datos.telefono, 'dir': datos.direccion, 'fecha': fecha, 'u': actor.id,
      },
    );
    await auditar(tx, tipo: 'cliente', accion: 'Cliente registrado', descripcion: datos.nombre, usuario: actor, clienteId: id, fecha: fecha);
    await marcarCambio(tx, id);
    return aviso;
  }

  Future<String?> _duenoDocumento(Session tx, String tipo, String numero, String? excepto) async {
    if (tipo.isEmpty || numero.isEmpty) return null;
    final r = await tx.execute(
      Sql.named('select nombre from clientes where tipo_doc = @t and num_doc = @n and (@e:uuid is null or id <> @e:uuid)'),
      parameters: {'t': tipo, 'n': numero, 'e': excepto},
    );
    return r.isEmpty ? null : r.first[0] as String;
  }

  Future<void> _registrarMovimiento(Session tx, Actor actor, String id, String clienteId, Map<String, Object?> datos, DateTime fecha) async {
    final existe = await tx.execute(Sql.named('select 1 from clientes where id = @id:uuid'), parameters: {'id': clienteId});
    if (existe.isEmpty) throw const Rechazo('El cliente no existe (su registro no se aplicó).');
    final cliente = await cargarUno(tx, clienteId, bloquear: true);
    final detalles = detallesDesdeJson(datos['detalles']);
    if (detalles == null) throw const Rechazo('Conceptos con formato no válido.');
    final notas = (datos['notas'] as String? ?? '').trim();

    final chk = comprobarMovimiento(cliente, detalles, notas);
    if (!chk.ok) throw Rechazo(chk.error!);

    var contratoId = datos['contrato_id'];
    if (!esUuid(contratoId) ||
        (await tx.execute(Sql.named('select 1 from contratos where id = @id:uuid'), parameters: {'id': contratoId})).isNotEmpty) {
      contratoId = nuevoUuid();
    }
    final movimiento = Movimiento(id: id, fecha: fecha, responsable: actor.nombre, responsableId: actor.id, notas: notas, detalles: detalles);
    final r = aplicarMovimiento(cliente, movimiento,
        nuevoContrato: () => Contrato(id: contratoId as String, creadoEn: fecha, creadoPor: actor.nombre));

    var codigo = r.contrato.codigo;
    if (r.deudaAbierta) {
      final f = await tx.execute(
        Sql.named('insert into contratos (id, cliente_id, creado_en, creado_por) values (@id:uuid, @c:uuid, @f:timestamptz, @por) returning codigo'),
        parameters: {'id': r.contrato.id, 'c': clienteId, 'f': fecha, 'por': actor.nombre},
      );
      codigo = f.first[0] as String;
      await auditar(tx, tipo: 'contrato', accion: 'Deuda abierta', descripcion: '$codigo · ${cliente.nombre}', usuario: actor, clienteId: clienteId, fecha: fecha);
    }
    await tx.execute(
      Sql.named('insert into movimientos (id, contrato_id, cliente_id, fecha, responsable_id, responsable_nombre, notas) '
          'values (@id:uuid, @k:uuid, @c:uuid, @f:timestamptz, @u:uuid, @nombre, @notas)'),
      parameters: {'id': id, 'k': r.contrato.id, 'c': clienteId, 'f': fecha, 'u': actor.id, 'nombre': actor.nombre, 'notas': notas},
    );
    await _insertarDetalles(tx, id, detalles);
    final conceptosJson = [for (final d in detalles) d.toJson()];
    await auditar(tx,
        tipo: 'movimiento',
        accion: 'Movimiento registrado',
        descripcion: '$codigo · ${cliente.nombre}',
        usuario: actor,
        clienteId: clienteId,
        fecha: fecha,
        datos: {'detalles': conceptosJson});
    // Aviso a los demás usuarios (sin ids ni códigos). La app arma el texto con su hora local.
    final otros = [
      for (final f in await tx.execute(Sql.named('select id from usuarios where activo and id <> @u:uuid'), parameters: {'u': actor.id})) f[0] as String,
    ];
    await notificar(tx,
        usuarios: otros,
        tipo: 'movimiento',
        titulo: 'Movimiento registrado',
        mensaje: '${cliente.nombre} · ${describirDetalles(detalles)} · ${actor.nombre}',
        clienteId: clienteId,
        clave: 'movimiento:$id',
        datos: {'cliente': cliente.nombre, 'detalles': conceptosJson, 'responsable': actor.nombre, 'fecha': fecha.toIso8601String()});
    if (r.deudaSaldada) {
      await _guardarEstadoContrato(tx, r.contrato);
      await auditar(tx,
          tipo: 'contrato',
          accion: 'Deuda saldada',
          descripcion: '$codigo · ${cliente.nombre} · saldos en cero',
          usuario: actor,
          clienteId: clienteId,
          fecha: fecha);
    }
    await marcarCambio(tx, clienteId);
  }

  Future<void> _insertarDetalles(Session tx, String movimientoId, List<Detalle> detalles) async {
    for (var i = 0; i < detalles.length; i++) {
      final d = detalles[i];
      await tx.execute(
        Sql.named('insert into movimiento_detalles (movimiento_id, posicion, concepto, monto, balon, cantidad) '
            'values (@m:uuid, @p:int2, @c, @monto:int8, @balon, @cant:int4)'),
        parameters: {'m': movimientoId, 'p': i + 1, 'c': d.concepto, 'monto': d.monto, 'balon': d.balon, 'cant': d.cantidad},
      );
    }
  }

  Future<void> _guardarEstadoContrato(Session tx, Contrato k) async {
    await tx.execute(
      Sql.named('update contratos set estado = @e, cancelado_en = @ce:timestamptz, cancelado_por = @cp, '
          'reabierto_en = @re:timestamptz, reabierto_por = @rp where id = @id:uuid'),
      parameters: {'e': k.estado, 'ce': k.canceladoEn, 'cp': k.canceladoPor, 're': k.reabiertoEn, 'rp': k.reabiertoPor, 'id': k.id},
    );
  }

  /* ======================= Solo con conexión ======================= */

  Future<Cliente> editarCliente(Actor actor, String id, DatosCliente bruto) async {
    return bd.pool.runTx((tx) async {
      final cliente = await cargarUno(tx, id, bloquear: true);
      final datos = limpiarDatosCliente(bruto);
      final otro = await _duenoDocumento(tx, datos.tipoDoc, datos.numDoc, id);
      final errores = validarCliente(datos, duplicado: (_, _) => otro);
      if (errores.isNotEmpty) throw ErrorApi.solicitud(errores.values.first, errores: errores);
      await tx.execute(
        Sql.named('update clientes set nombre = @nombre, tipo_doc = @tipo, num_doc = @num, telefono = @tel, direccion = @dir, '
            'actualizado_en = now() where id = @id:uuid'),
        parameters: {'id': id, 'nombre': datos.nombre, 'tipo': datos.tipoDoc, 'num': datos.numDoc, 'tel': datos.telefono, 'dir': datos.direccion},
      );
      await auditar(tx, tipo: 'cliente', accion: 'Cliente editado', descripcion: datos.nombre, usuario: actor, clienteId: cliente.id);
      await marcarCambio(tx, id);
      return (await cargar(tx, [id])).first;
    });
  }

  Future<Cliente> cambiarEstado(Actor actor, String id, String estado) async {
    if (estado != estadoActivo && estado != estadoInactivo) throw const ErrorApi.solicitud('Estado no válido.');
    // Desactivar es solo de administradores; reactivar, de cualquiera.
    if (estado == estadoInactivo) actor.exigirAdmin();
    return bd.pool.runTx((tx) async {
      final cliente = await cargarUno(tx, id, bloquear: true);
      if (cliente.estado == estado) return cliente;
      if (estado == estadoInactivo && situacion(cliente).conDeuda) {
        throw const ErrorApi.conflicto('No se puede desactivar un cliente con deuda pendiente. Registra los pagos y entregas primero.');
      }
      await tx.execute(Sql.named('update clientes set estado = @e, actualizado_en = now() where id = @id:uuid'), parameters: {'e': estado, 'id': id});
      await auditar(tx,
          tipo: 'cliente',
          accion: estado == estadoActivo ? 'Cliente reactivado' : 'Cliente desactivado',
          descripcion: cliente.nombre,
          usuario: actor,
          clienteId: id);
      await marcarCambio(tx, id);
      return (await cargar(tx, [id])).first;
    });
  }

  /// Elimina un cliente desactivado con sus deudas y movimientos (solo administradores).
  /// [confirmacion] es el nombre del cliente tal como lo escribió el administrador.
  Future<void> eliminarCliente(Actor actor, String id, String confirmacion) async {
    actor.exigirAdmin();
    await bd.pool.runTx((tx) async {
      final cliente = await cargarUno(tx, id, bloquear: true);
      final error = comprobarEliminacion(cliente);
      if (error != null) throw ErrorApi.conflicto(error);
      if (!nombreConfirmado(cliente, confirmacion)) throw const ErrorApi.solicitud('El nombre escrito no coincide con el del cliente.');
      final movimientos = cliente.contratos.fold(0, (n, k) => n + k.movimientos.length);

      final p = {'id': id};
      await tx.execute(
          Sql.named('delete from movimiento_detalles where movimiento_id in (select id from movimientos where cliente_id = @id:uuid)'),
          parameters: p);
      await tx.execute(Sql.named('delete from movimientos where cliente_id = @id:uuid'), parameters: p);
      await tx.execute(Sql.named('delete from contratos where cliente_id = @id:uuid'), parameters: p);
      await tx.execute(Sql.named('delete from clientes where id = @id:uuid'), parameters: p);
      await auditar(tx,
          tipo: 'cliente',
          accion: 'Cliente eliminado',
          descripcion: '${cliente.nombre} · ${plural(cliente.contratos.length, 'deuda', 'deudas')} · '
              '${plural(movimientos, 'movimiento', 'movimientos')}',
          usuario: actor);
      // Igual que marcarCambio: la versión se toma con el bloqueo, al final de la transacción.
      await tx.execute('select pg_advisory_xact_lock(7281)');
      await tx.execute(Sql.named('insert into clientes_eliminados (id, eliminado_por) values (@id:uuid, @u:uuid) on conflict (id) do nothing'),
          parameters: {'id': id, 'u': actor.id});
    });
  }

  /// Elimina una deuda saldada con sus movimientos (solo administradores). Queda en la auditoría.
  Future<Cliente> eliminarContrato(Actor actor, String clienteId, String contratoId) async {
    actor.exigirAdmin();
    return bd.pool.runTx((tx) async {
      final cliente = await cargarUno(tx, clienteId, bloquear: true);
      final error = comprobarEliminacionContrato(cliente, contratoId);
      if (error != null) throw ErrorApi.conflicto(error);
      final k = cliente.contratos.firstWhere((k) => k.id == contratoId);
      final p = {'k': contratoId};
      await tx.execute(
          Sql.named('delete from movimiento_detalles where movimiento_id in (select id from movimientos where contrato_id = @k:uuid)'),
          parameters: p);
      await tx.execute(Sql.named('delete from movimientos where contrato_id = @k:uuid'), parameters: p);
      await tx.execute(Sql.named('delete from contratos where id = @k:uuid'), parameters: p);
      await auditar(tx,
          tipo: 'contrato',
          accion: 'Deuda eliminada',
          descripcion: '${k.etiqueta} · ${cliente.nombre} · ${plural(k.movimientos.length, 'movimiento', 'movimientos')}',
          usuario: actor,
          clienteId: clienteId);
      await marcarCambio(tx, clienteId);
      return (await cargar(tx, [clienteId])).first;
    });
  }

  /// Modifica cualquier movimiento del cliente. Solo queda constancia en la auditoría.
  Future<({Cliente cliente, bool reabierta, bool saldada})> editarMovimiento(
      Actor actor, String clienteId, String movimientoId, List<Detalle> detalles, String notas) async {
    return bd.pool.runTx((tx) async {
      final cliente = await cargarUno(tx, clienteId, bloquear: true);
      final chk = comprobarEdicion(cliente, movimientoId, detalles, notas.trim());
      if (!chk.ok) throw ErrorApi.conflicto(chk.error!);
      final u = chk.ubicacion!;
      final ahora = DateTime.now().toUtc();
      final r = aplicarEdicion(u, detalles, notas.trim(), usuario: actor.nombre, fecha: ahora);

      await tx.execute(Sql.named('delete from movimiento_detalles where movimiento_id = @m:uuid'), parameters: {'m': movimientoId});
      await _insertarDetalles(tx, movimientoId, detalles);
      await tx.execute(Sql.named('update movimientos set notas = @n, modificado_en = now() where id = @m:uuid'),
          parameters: {'n': notas.trim(), 'm': movimientoId});
      await auditar(tx,
          tipo: 'movimiento',
          accion: 'Movimiento modificado',
          descripcion: '${u.contrato.etiqueta} · ${cliente.nombre} · antes: ${r.antes} · ahora: ${r.ahora}',
          usuario: actor,
          clienteId: clienteId);
      if (r.reabierta || r.saldada) {
        await _guardarEstadoContrato(tx, u.contrato);
        await auditar(tx,
            tipo: 'contrato',
            accion: r.reabierta ? 'Deuda reabierta' : 'Deuda saldada',
            descripcion: '${u.contrato.etiqueta} · ${cliente.nombre} · ${r.reabierta ? 'por modificación de un movimiento' : 'saldos en cero'}',
            usuario: actor,
            clienteId: clienteId);
      }
      await marcarCambio(tx, clienteId);
      return (cliente: (await cargar(tx, [clienteId])).first, reabierta: r.reabierta, saldada: r.saldada);
    });
  }

  /// Elimina cualquier movimiento del cliente; si era el único de su deuda, también la deuda.
  /// Queda en la auditoría.
  Future<({Cliente cliente, bool reabierta, bool saldada, bool deudaEliminada})> eliminarMovimiento(
      Actor actor, String clienteId, String movimientoId) async {
    return bd.pool.runTx((tx) async {
      final cliente = await cargarUno(tx, clienteId, bloquear: true);
      final chk = comprobarEliminacionMovimiento(cliente, movimientoId);
      if (!chk.ok) throw ErrorApi.conflicto(chk.error!);
      final u = chk.ubicacion!;
      final detalles = [for (final d in u.movimiento.detalles) d.toJson()];
      final r = aplicarEliminacionMovimiento(cliente, u, usuario: actor.nombre, fecha: DateTime.now().toUtc());

      await tx.execute(Sql.named('delete from movimiento_detalles where movimiento_id = @m:uuid'), parameters: {'m': movimientoId});
      await tx.execute(Sql.named('delete from movimientos where id = @m:uuid'), parameters: {'m': movimientoId});
      await auditar(tx,
          tipo: 'movimiento',
          accion: 'Movimiento eliminado',
          descripcion: '${u.contrato.etiqueta} · ${cliente.nombre} · ${formatoFechaHora(u.movimiento.fecha)} · ${r.descripcion}',
          usuario: actor,
          clienteId: clienteId,
          datos: {'detalles': detalles});
      if (r.deudaEliminada) {
        await tx.execute(Sql.named('delete from contratos where id = @k:uuid'), parameters: {'k': u.contrato.id});
        await auditar(tx,
            tipo: 'contrato',
            accion: 'Deuda eliminada',
            descripcion: '${u.contrato.etiqueta} · ${cliente.nombre} · sin movimientos',
            usuario: actor,
            clienteId: clienteId);
      } else if (r.reabierta || r.saldada) {
        await _guardarEstadoContrato(tx, u.contrato);
        await auditar(tx,
            tipo: 'contrato',
            accion: r.reabierta ? 'Deuda reabierta' : 'Deuda saldada',
            descripcion: '${u.contrato.etiqueta} · ${cliente.nombre} · ${r.reabierta ? 'por eliminación de un movimiento' : 'saldos en cero'}',
            usuario: actor,
            clienteId: clienteId);
      }
      await marcarCambio(tx, clienteId);
      return (cliente: (await cargar(tx, [clienteId])).first, reabierta: r.reabierta, saldada: r.saldada, deudaEliminada: r.deudaEliminada);
    });
  }
}
