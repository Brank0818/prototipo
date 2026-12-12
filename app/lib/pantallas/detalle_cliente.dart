import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'formulario_cliente.dart';
import 'movimiento.dart';

/// Detalle: resumen de la deuda actual y deudas en acordeones con su historial.
/// Solo el último movimiento del cliente tiene el botón Editar (requiere conexión).
class PantallaDetalleCliente extends StatelessWidget {
  final String clienteId;
  const PantallaDetalleCliente(this.clienteId, {super.key});

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final c = e.cliente(clienteId);
    if (c == null) {
      return Scaffold(appBar: AppBar(), body: const EstadoVacio(icono: Icons.person_off_outlined, titulo: 'Cliente no encontrado'));
    }
    final contratos = [...c.contratos]..sort((a, b) => b.creadoEn.compareTo(a.creadoEn));
    final ultimo = c.activo ? ultimoMovimiento(c) : null;
    final abierto = (contratoActivo(c) ?? (contratos.isEmpty ? null : contratos.first))?.id;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalle del cliente'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) => _accion(context, e, c, v),
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'datos', child: ListTile(leading: Icon(Icons.badge_outlined), title: Text('Ver datos'))),
              const PopupMenuItem(value: 'editar', child: ListTile(leading: Icon(Icons.edit_outlined), title: Text('Editar'))),
              PopupMenuItem(value: 'estado', child: ListTile(leading: const Icon(Icons.power_settings_new), title: Text(c.activo ? 'Desactivar' : 'Reactivar'))),
            ],
          ),
        ],
      ),
      body: Column(children: [
        const BarraSincronizacion(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: e.sincronizar,
            child: ListView(padding: const EdgeInsets.fromLTRB(12, 4, 12, 32), children: [
              _Resumen(c, sinEnviar: c.pendiente || e.enColaDe(c.id).isNotEmpty),
              Seccion('Deudas', extra: contratos.isEmpty ? null : Contador(contratos.length)),
              if (contratos.isEmpty) const EstadoVacio(icono: Icons.description_outlined, titulo: 'Sin deudas'),
              for (final k in contratos)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _Deuda(k, abierta: k.id == abierto, ultimoId: ultimo?.id, clienteId: c.id),
                ),
            ]),
          ),
        ),
      ]),
    );
  }

  Future<void> _accion(BuildContext context, EstadoApp e, Cliente c, String accion) async {
    switch (accion) {
      case 'datos':
        await showDialog<void>(context: context, builder: (_) => _DialogoDatos(c));
      case 'editar':
        await Navigator.push(context, MaterialPageRoute(builder: (_) => PantallaFormularioCliente(cliente: c)));
      case 'estado':
        final desactivar = c.activo;
        final ok = await confirmar(context,
            titulo: desactivar ? '¿Desactivar cliente?' : '¿Reactivar cliente?',
            mensaje: desactivar
                ? 'El cliente no se elimina: se conservan sus deudas y movimientos, pero no podrá registrar nuevas operaciones. Requiere conexión.'
                : 'El cliente podrá volver a registrar movimientos. Requiere conexión.',
            aceptar: desactivar ? 'Desactivar' : 'Reactivar',
            icono: Icons.power_settings_new);
        if (!ok || !context.mounted) return;
        final hecho = await intentar(context, () async {
          await e.cambiarEstadoCliente(c.id, desactivar ? estadoInactivo : estadoActivo);
          return true;
        }, tituloError: desactivar ? 'No se pudo desactivar' : 'No se pudo reactivar');
        if (hecho == true && context.mounted) avisar(context, desactivar ? 'Cliente desactivado' : 'Cliente reactivado');
    }
  }
}

class _Resumen extends StatelessWidget {
  final Cliente c;
  final bool sinEnviar;
  const _Resumen(this.c, {required this.sinEnviar});

  @override
  Widget build(BuildContext context) {
    final s = situacion(c);
    final meta = [c.documento, c.telefono].where((x) => x.isNotEmpty).join(' · ');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(gradient: Colores.heroeSuave, borderRadius: BorderRadius.circular(22), border: Border.all(color: Colores.linea)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.nombre, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              if (meta.isNotEmpty) ...[const SizedBox(height: 4), Text(meta, style: const TextStyle(color: Colores.texto2, fontSize: 13))],
            ]),
          ),
          const SizedBox(width: 8),
          Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.end, children: [
            if (sinEnviar) const Etiqueta.pendiente(),
            if (!c.activo)
              const Etiqueta('Inactivo')
            else if (s.conDeuda)
              const Etiqueta.acento('Con deuda')
            else
              const Etiqueta('Sin deuda'),
          ]),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            flex: 3,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(formatoSoles(s.saldo.dinero),
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w300, color: s.saldo.dinero > 0 ? Colores.verde : Colores.texto2)),
            ),
          ),
          for (final b in balones)
            Expanded(
              flex: 2,
              child: Column(children: [
                Text(b.etiqueta, style: const TextStyle(fontSize: 11, color: Colores.texto2)),
                Text('${s.saldo.balones[b.id]}',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: s.saldo.balones[b.id]! > 0 ? Colores.verde : Colores.apagado)),
              ]),
            ),
        ]),
        const SizedBox(height: 16),
        if (!c.activo)
          const Row(children: [
            Icon(Icons.power_settings_new, size: 16, color: Colores.texto2),
            SizedBox(width: 6),
            Expanded(child: Text('Cliente desactivado: reactívalo desde el menú para registrar movimientos.', style: TextStyle(color: Colores.texto2, fontSize: 13))),
          ])
        else
          FilledButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PantallaMovimiento(clienteId: c.id))),
            icon: const Icon(Icons.add),
            label: const Text('Nuevo movimiento'),
          ),
      ]),
    );
  }
}

class _Deuda extends StatelessWidget {
  final Contrato k;
  final bool abierta;
  final String? ultimoId;
  final String clienteId;
  const _Deuda(this.k, {required this.abierta, required this.ultimoId, required this.clienteId});

  @override
  Widget build(BuildContext context) {
    final movimientos = [...k.movimientos]..sort((a, b) => b.fecha.compareTo(a.fecha));
    final fechas = ['Inicio ${formatoFechaHora(k.creadoEn)}', if (!k.activo && k.canceladoEn != null) 'Saldada ${formatoFechaHora(k.canceladoEn!)}'];
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: abierta,
        shape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
        title: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(k.etiqueta, style: const TextStyle(fontWeight: FontWeight.w600)),
          k.activo ? const Etiqueta.acento('Activa') : const Etiqueta('Saldada'),
          if (k.pendiente) const Etiqueta.pendiente(),
        ]),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(children: [
            const Icon(Icons.schedule, size: 14, color: Colores.texto2),
            const SizedBox(width: 4),
            Flexible(
              child: k.activo
                  ? Antiguedad(ultimaFechaMovimiento(k), estilo: const TextStyle(fontSize: 12, color: Colores.texto2))
                  : Text(duracion(k.creadoEn, k.canceladoEn ?? k.creadoEn), style: const TextStyle(fontSize: 12, color: Colores.texto2), overflow: TextOverflow.ellipsis),
            ),
          ]),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(fechas.join(' · '), style: const TextStyle(fontSize: 12, color: Colores.texto2)),
          const SizedBox(height: 8),
          for (final m in movimientos) _Movimiento(m, editable: m.id == ultimoId, clienteId: clienteId),
        ],
      ),
    );
  }
}

class _Movimiento extends StatelessWidget {
  final Movimiento m;
  final bool editable;
  final String clienteId;
  const _Movimiento(this.m, {required this.editable, required this.clienteId});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colores.superficie2, borderRadius: BorderRadius.circular(13)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: formatoFechaHora(m.fecha)),
                const TextSpan(text: '  ·  '),
                const WidgetSpan(alignment: PlaceholderAlignment.middle, child: Icon(Icons.person_outline, size: 14, color: Colores.texto2)),
                TextSpan(text: ' ${m.responsable}'),
              ]),
              style: const TextStyle(fontSize: 12, color: Colores.texto2),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (m.pendiente) const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.cloud_upload_outlined, size: 16, color: Colores.ambar)),
          if (editable && !m.pendiente)
            InkWell(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PantallaMovimiento(clienteId: clienteId, movimientoId: m.id))),
              child: const Padding(
                padding: EdgeInsets.only(left: 10),
                child: Row(children: [
                  Icon(Icons.edit_outlined, size: 15, color: Colores.acento),
                  SizedBox(width: 3),
                  Text('Editar', style: TextStyle(fontSize: 12, color: Colores.acento, fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
        ]),
        const SizedBox(height: 6),
        for (final d in m.detalles)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Icon(d.info.esDinero ? Icons.payments_outlined : Icons.propane_tank_outlined, size: 18, color: d.info.esDeuda ? Colores.verde : Colores.rojo),
              const SizedBox(width: 8),
              Expanded(child: Text(d.info.etiqueta)),
              Text(valorDetalle(d), style: TextStyle(fontWeight: FontWeight.w600, color: d.info.esDeuda ? Colores.verde : Colores.rojo)),
            ]),
          ),
        if (m.notas.isNotEmpty) ...[
          const SizedBox(height: 6),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.sticky_note_2_outlined, size: 15, color: Colores.texto2),
            const SizedBox(width: 6),
            Expanded(child: Text(m.notas, style: const TextStyle(fontSize: 13, color: Colores.texto2))),
          ]),
        ],
      ]),
    );
  }
}

class _DialogoDatos extends StatelessWidget {
  final Cliente c;
  const _DialogoDatos(this.c);

  @override
  Widget build(BuildContext context) {
    final filas = [
      (Icons.badge_outlined, 'Documento', c.documento.isEmpty ? 'Sin documento' : c.documento),
      (Icons.phone_outlined, 'Teléfono', c.telefono.isEmpty ? 'Sin teléfono' : c.telefono),
      (Icons.place_outlined, 'Dirección', c.direccion.isEmpty ? 'Sin dirección' : c.direccion),
      (Icons.schedule, 'Cliente desde', formatoFecha(c.creadoEn)),
      (Icons.power_settings_new, 'Estado', c.activo ? 'Activo' : 'Inactivo'),
    ];
    return AlertDialog(
      title: Text(c.nombre),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final (icono, etiqueta, valor) in filas)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: Icon(icono),
            title: Text(etiqueta, style: const TextStyle(color: Colores.texto2, fontSize: 12)),
            subtitle: Text(valor, style: const TextStyle(color: Colores.texto, fontSize: 14)),
          ),
      ]),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar'))],
    );
  }
}
