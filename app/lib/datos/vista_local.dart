import 'package:glp_dominio/glp_dominio.dart';

import 'almacen.dart';

/// Lo que ve la app: la copia del servidor con las operaciones de la cola aplicadas encima.
typedef VistaLocal = ({Map<String, Cliente> clientes, Map<String, String> conflictos});

/// Aplica en orden las operaciones sin enviar sobre la copia del servidor, con las mismas
/// reglas del dominio que usa el servidor. Así se trabaja sin conexión y los saldos nunca
/// quedan negativos en el dispositivo.
///
/// Las operaciones que ya están en la copia se saltan (por su id). Las que ya no pasan las
/// reglas con los datos actuales quedan en `conflictos` (probablemente se rechazarán).
VistaLocal reconstruirVista(Map<String, Map<String, dynamic>> copia, List<Pendiente> pendientes) {
  final base = {for (final e in copia.entries) e.key: Cliente.fromJson(e.value)};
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
  return (clientes: base, conflictos: choques);
}
