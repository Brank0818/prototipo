import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/almacen.dart';
import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'detalle_cliente.dart';

IconData _icono(String tipo) => switch (tipo) {
      'rechazo' => Icons.error_outline,
      'aviso' => Icons.warning_amber_outlined,
      'deuda_antigua' => Icons.hourglass_bottom,
      'usuario' => Icons.shield_outlined,
      _ => Icons.notifications_outlined,
    };

Color _color(String tipo) => switch (tipo) {
      'rechazo' => Colores.rojo,
      'aviso' || 'deuda_antigua' => Colores.ambar,
      _ => Colores.acento,
    };

/// Notificaciones del servidor y operaciones rechazadas de este dispositivo.
class PantallaAvisos extends StatelessWidget {
  const PantallaAvisos({super.key});

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final rechazadas = e.rechazadas;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Avisos'),
        actions: [
          IconButton(
            tooltip: 'Operaciones por revisar',
            icon: const Icon(Icons.rule),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PantallaRevision())),
          ),
          if (e.noLeidas > 0)
            TextButton(onPressed: () => intentar(context, () => e.marcarLeidas()), child: const Text('Marcar leídas')),
        ],
      ),
      body: Column(children: [
        const BarraSincronizacion(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: e.sincronizar,
            child: ListView(padding: const EdgeInsets.fromLTRB(12, 4, 12, 32), children: [
              if (rechazadas.isNotEmpty) ...[
                Seccion('Rechazadas en este celular', extra: Contador(rechazadas.length)),
                for (final p in rechazadas) _Rechazada(p),
              ],
              if (e.conflictos.isNotEmpty) ...[
                Seccion('Por enviar con posibles problemas', extra: Contador(e.conflictos.length)),
                for (final p in e.enCola.where((p) => e.conflictos.containsKey(p.id)))
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: const Icon(Icons.warning_amber_outlined, color: Colores.ambar),
                      title: Text(e.cliente(p.clienteId)?.nombre ?? 'Cliente'),
                      subtitle: Text('${formatoFechaHora(p.fecha)} · ${e.conflictos[p.id]}', style: const TextStyle(color: Colores.texto2)),
                    ),
                  ),
              ],
              Seccion('Notificaciones', extra: e.noLeidas > 0 ? Contador(e.noLeidas) : null),
              if (e.notificaciones.isEmpty)
                const EstadoVacio(
                    icono: Icons.notifications_none,
                    titulo: 'Sin notificaciones',
                    mensaje: 'Aquí verás las operaciones rechazadas al sincronizar, las deudas sin movimientos y los avisos de tu cuenta.'),
              for (final n in e.notificaciones)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  color: n.leida ? Colores.superficie : Colores.superficie2,
                  child: ListTile(
                    leading: Icon(_icono(n.tipo), color: _color(n.tipo)),
                    title: Text(n.titulo, style: TextStyle(fontWeight: n.leida ? FontWeight.w400 : FontWeight.w600)),
                    subtitle: Text('${n.mensaje}\n${formatoFechaHora(n.creadaEn)}', style: const TextStyle(color: Colores.texto2)),
                    isThreeLine: true,
                    onTap: () async {
                      if (!n.leida) await intentar(context, () => e.marcarLeidas([n.id]));
                      final id = n.clienteId;
                      if (id != null && e.cliente(id) != null && context.mounted) {
                        await Navigator.push(context, MaterialPageRoute(builder: (_) => PantallaDetalleCliente(id)));
                      }
                    },
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Rechazada extends StatelessWidget {
  final Pendiente p;
  const _Rechazada(this.p);

  @override
  Widget build(BuildContext context) {
    final e = context.read<EstadoApp>();
    final nombre = e.cliente(p.clienteId)?.nombre ?? (p.datos['nombre'] as String? ?? 'Cliente').toUpperCase();
    final que = p.tipo == 'crear_cliente'
        ? 'Registro de cliente'
        : describirDetalles(detallesDesdeJson(p.datos['detalles']) ?? const []);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Icon(Icons.error_outline, color: Colores.rojo),
            const SizedBox(width: 8),
            Expanded(child: Text(nombre, style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
          const SizedBox(height: 6),
          Text('$que · ${formatoFechaHora(p.fecha)}', style: const TextStyle(color: Colores.texto2)),
          const SizedBox(height: 6),
          Text(p.motivo ?? '', style: const TextStyle(color: Colores.rojo)),
          const SizedBox(height: 4),
          const Text('No se aplicó en el servidor. Un administrador puede revisarlo en «Operaciones por revisar».',
              style: TextStyle(color: Colores.texto2, fontSize: 12)),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: () => e.descartarRechazada(p.id), child: const Text('Entendido, quitar')),
          ),
        ]),
      ),
    );
  }
}

/// Operaciones rechazadas o aplicadas con aviso al sincronizar. El trabajador ve
/// las suyas; el administrador ve todas y las marca como revisadas.
class PantallaRevision extends StatefulWidget {
  const PantallaRevision({super.key});
  @override
  State<PantallaRevision> createState() => _PantallaRevisionState();
}

class _PantallaRevisionState extends State<PantallaRevision> {
  List<Map<String, dynamic>>? _lista;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final r = await context.read<EstadoApp>().enLineaObligatorio((api) => api.get('/operaciones/revision'));
      setState(() {
        _lista = [for (final x in r['operaciones'] as List) (x as Map).cast<String, dynamic>()];
        _error = null;
      });
    } on Fallo catch (f) {
      setState(() => _error = f.mensaje);
    }
  }

  Future<void> _resolver(Map<String, dynamic> op) async {
    final nota = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Marcar como revisada'),
        content: TextField(controller: nota, maxLines: 3, decoration: const InputDecoration(labelText: 'Qué se hizo (opcional)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Guardar')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final e = context.read<EstadoApp>();
    final hecho = await intentar(context, () => e.enLineaObligatorio((api) => api.post('/operaciones/${op['id']}/resolver', {'nota': nota.text})));
    if (hecho != null) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<EstadoApp>().esAdmin;
    final lista = _lista;
    return Scaffold(
      appBar: AppBar(title: const Text('Operaciones por revisar')),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(padding: const EdgeInsets.all(12), children: [
          if (_error != null)
            EstadoVacio(icono: Icons.cloud_off_outlined, titulo: 'No se pudo cargar', mensaje: _error!, accion: OutlinedButton(onPressed: _cargar, child: const Text('Reintentar')))
          else if (lista == null)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else if (lista.isEmpty)
            const EstadoVacio(icono: Icons.task_alt, titulo: 'Nada por revisar', mensaje: 'Todas las operaciones registradas sin conexión se aplicaron sin problemas.')
          else
            for (final op in lista) _tarjeta(op, admin),
        ]),
      ),
    );
  }

  Widget _tarjeta(Map<String, dynamic> op, bool admin) {
    final rechazada = op['estado'] == 'rechazada';
    final resuelta = op['resuelta_en'] != null;
    final datos = (op['datos'] as Map).cast<String, dynamic>();
    final que = op['tipo'] == 'crear_cliente' ? 'Registro de cliente' : describirDetalles(detallesDesdeJson(datos['detalles']) ?? const []);
    final fecha = op['fecha_dispositivo'] == null ? null : DateTime.parse(op['fecha_dispositivo'] as String);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(op['cliente_nombre'] as String? ?? (datos['nombre'] as String? ?? 'Cliente').toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w600))),
            if (resuelta)
              const Etiqueta('Revisada')
            else
              Etiqueta(rechazada ? 'Rechazada' : 'Con aviso', color: rechazada ? Colores.rojo : Colores.ambar, fondo: rechazada ? Colores.rojoSuave : const Color(0x24F2B84B)),
          ]),
          const SizedBox(height: 6),
          Text(que, style: const TextStyle(color: Colores.texto2)),
          Text('${op['usuario_nombre']}${fecha == null ? '' : ' · ${formatoFechaHora(fecha)}'}', style: const TextStyle(color: Colores.texto2, fontSize: 12)),
          const SizedBox(height: 6),
          Text((rechazada ? op['motivo'] : op['aviso']) as String? ?? '', style: TextStyle(color: rechazada ? Colores.rojo : Colores.ambar)),
          if (resuelta)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Revisada por ${op['resuelta_por']}${(op['nota_resolucion'] as String? ?? '').isEmpty ? '' : ': ${op['nota_resolucion']}'}',
                  style: const TextStyle(color: Colores.texto2, fontSize: 12)),
            )
          else if (admin)
            Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => _resolver(op), child: const Text('Marcar como revisada'))),
        ]),
      ),
    );
  }
}
