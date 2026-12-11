import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/almacen.dart';
import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'detalle_cliente.dart';

List<Forma> _icono(String tipo) => switch (tipo) {
      'rechazo' => Ic.alert,
      'aviso' => Ic.warning,
      'deuda_antigua' => Ic.hourglass,
      'usuario' => Ic.shield,
      _ => Ic.bell,
    };

Color _color(String tipo) => switch (tipo) {
      'rechazo' => Colores.rojo,
      'aviso' || 'deuda_antigua' => Colores.ambar,
      _ => Colores.acento,
    };

/// Notificaciones del servidor y operaciones rechazadas de este dispositivo (solo en la app).
class PantallaAvisos extends StatelessWidget {
  const PantallaAvisos({super.key});

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final rechazadas = e.rechazadas;
    return Pantalla(
      titulo: 'Avisos',
      espacioNav: true,
      estrecho: true,
      alRefrescar: e.sincronizar,
      menuTitulo: 'Avisos',
      menu: [
        OpcionMenu('Operaciones por revisar', Ic.listCheck, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PantallaRevision()))),
        if (e.noLeidas > 0) OpcionMenu('Marcar todas como leídas', Ic.check, () => intentar(context, () => e.marcarLeidas())),
      ],
      hijos: [
        if (rechazadas.isNotEmpty) ...[
          Seccion('Rechazadas en este celular', extra: Contador(rechazadas.length)),
          for (final p in rechazadas) _Rechazada(p),
          const SizedBox(height: 10),
        ],
        if (e.conflictos.isNotEmpty) ...[
          Seccion('Por enviar con posibles problemas', extra: Contador(e.conflictos.length)),
          for (final p in e.enCola.where((p) => e.conflictos.containsKey(p.id)))
            _Aviso(
              icono: Ic.warning,
              color: Colores.ambar,
              titulo: e.cliente(p.clienteId)?.nombre ?? 'Cliente',
              mensaje: e.conflictos[p.id]!,
              fecha: formatoFechaHora(p.fecha),
            ),
          const SizedBox(height: 10),
        ],
        Seccion('Notificaciones', extra: e.noLeidas > 0 ? Contador(e.noLeidas) : null),
        if (e.notificaciones.isEmpty)
          const EstadoVacio(
              icono: Ic.bell,
              titulo: 'Sin notificaciones',
              mensaje: 'Aquí verás las operaciones rechazadas al sincronizar, las deudas sin movimientos y los avisos de tu cuenta.'),
        for (final n in e.notificaciones)
          _Aviso(
            icono: _icono(n.tipo),
            color: _color(n.tipo),
            titulo: n.titulo,
            mensaje: n.mensaje,
            fecha: formatoFechaHora(n.creadaEn),
            sinLeer: !n.leida,
            alPulsar: () async {
              if (!n.leida) await intentar(context, () => e.marcarLeidas([n.id]));
              final id = n.clienteId;
              if (id != null && e.cliente(id) != null && context.mounted) {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => PantallaDetalleCliente(id)));
              }
            },
          ),
      ],
    );
  }
}

/// Aviso con icono en recuadro (como `.audit-item`) dentro de una tarjeta compacta.
class _Aviso extends StatelessWidget {
  final List<Forma> icono;
  final Color color;
  final String titulo;
  final String mensaje;
  final String fecha;
  final bool sinLeer;
  final VoidCallback? alPulsar;
  const _Aviso({required this.icono, required this.color, required this.titulo, required this.mensaje, required this.fecha, this.sinLeer = false, this.alPulsar});

  @override
  Widget build(BuildContext context) {
    final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radios.lg), side: BorderSide(color: sinLeer ? Colores.linea2 : Colores.linea));
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: sinLeer ? Colores.superficie2 : Colores.superficie,
        shape: forma,
        child: InkWell(
          customBorder: forma,
          onTap: alPulsar,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: Colores.superficie2, borderRadius: BorderRadius.circular(11), border: Border.all(color: Colores.linea2)),
                child: Center(child: Icono(icono, tamano: 17, color: color)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(titulo, style: TextStyle(fontSize: 14.5, fontWeight: sinLeer ? FontWeight.w500 : FontWeight.w400))),
                    if (sinLeer) Container(width: 8, height: 8, decoration: const BoxDecoration(color: Colores.acento, shape: BoxShape.circle)),
                  ]),
                  Text(mensaje, style: const TextStyle(fontSize: 13, color: Colores.texto2)),
                  const SizedBox(height: 2),
                  Text(fecha, style: const TextStyle(fontSize: 11.5, color: Colores.apagado)),
                ]),
              ),
            ]),
          ),
        ),
      ),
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
    final que = p.tipo == 'crear_cliente' ? 'Registro de cliente' : describirDetalles(detallesDesdeJson(p.datos['detalles']) ?? const []);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colores.superficie, borderRadius: BorderRadius.circular(Radios.lg), border: Border.all(color: const Color(0x66F0464D))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(nombre, style: const TextStyle(fontSize: 15))),
          const SizedBox(width: 8),
          const Etiqueta.roja('Rechazada'),
        ]),
        const SizedBox(height: 4),
        Text('$que · ${formatoFechaHora(p.fecha)}', style: const TextStyle(fontSize: 12.5, color: Colores.texto2)),
        AlertaFormulario(p.motivo ?? ''),
        const Text('No se aplicó en el servidor. Un administrador puede revisarlo en «Operaciones por revisar».',
            style: TextStyle(color: Colores.apagado, fontSize: 12)),
        const SizedBox(height: 12),
        Align(alignment: Alignment.centerRight, child: Boton.secundario('Entendido, quitar', pequeno: true, alPulsar: () => e.descartarRechazada(p.id))),
      ]),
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
      if (!mounted) return;
      setState(() {
        _lista = [for (final x in r['operaciones'] as List) (x as Map).cast<String, dynamic>()];
        _error = null;
      });
    } on Fallo catch (f) {
      if (mounted) setState(() => _error = f.mensaje);
    }
  }

  Future<void> _resolver(Map<String, dynamic> op) async {
    final nota = TextEditingController();
    final ok = await mostrarDialogo<bool>(
      context,
      (c) => Modal(
        icono: Ic.listCheck,
        titulo: 'Marcar como revisada',
        cuerpo: Campo(etiqueta: 'Qué se hizo', opcional: true, margen: 0, child: Entrada(controller: nota, maxLineas: 4, minLineas: 3)),
        acciones: [
          Boton.secundario('Cancelar', alPulsar: () => Navigator.pop(c, false)),
          Boton('Guardar', alPulsar: () => Navigator.pop(c, true)),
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
    return Pantalla(
      titulo: 'Operaciones por revisar',
      atras: true,
      estrecho: true,
      alRefrescar: _cargar,
      hijos: [
        if (_error != null)
          EstadoVacio(icono: Ic.cloudOff, titulo: 'No se pudo cargar', mensaje: _error!, accion: Boton.secundario('Reintentar', icono: Ic.refresh, alPulsar: _cargar))
        else if (lista == null)
          const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
        else if (lista.isEmpty)
          const EstadoVacio(icono: Ic.check, titulo: 'Nada por revisar', mensaje: 'Todas las operaciones registradas sin conexión se aplicaron sin problemas.')
        else
          for (final op in lista) _tarjeta(op, admin),
      ],
    );
  }

  Widget _tarjeta(Map<String, dynamic> op, bool admin) {
    final rechazada = op['estado'] == 'rechazada';
    final resuelta = op['resuelta_en'] != null;
    final datos = (op['datos'] as Map).cast<String, dynamic>();
    final que = op['tipo'] == 'crear_cliente' ? 'Registro de cliente' : describirDetalles(detallesDesdeJson(datos['detalles']) ?? const []);
    final fecha = op['fecha_dispositivo'] == null ? null : DateTime.parse(op['fecha_dispositivo'] as String);
    final motivo = (rechazada ? op['motivo'] : op['aviso']) as String? ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colores.superficie, borderRadius: BorderRadius.circular(Radios.lg), border: Border.all(color: Colores.linea)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(op['cliente_nombre'] as String? ?? (datos['nombre'] as String? ?? 'Cliente').toUpperCase(), style: const TextStyle(fontSize: 15))),
          const SizedBox(width: 8),
          if (resuelta)
            const Etiqueta.apagada('Revisada')
          else if (rechazada)
            const Etiqueta.roja('Rechazada')
          else
            const Etiqueta('Con aviso', color: Colores.ambar, fondo: Colores.ambarSuave),
        ]),
        const SizedBox(height: 4),
        Text(que, style: const TextStyle(fontSize: 13, color: Colores.texto2)),
        Text('${op['usuario_nombre']}${fecha == null ? '' : ' · ${formatoFechaHora(fecha)}'}', style: const TextStyle(color: Colores.apagado, fontSize: 12)),
        if (motivo.isNotEmpty)
          AlertaFormulario(motivo,
              color: rechazada ? Colores.rojo : Colores.ambar, fondo: rechazada ? Colores.rojoSuave : Colores.ambarSuave, icono: rechazada ? Ic.alert : Ic.warning),
        if (resuelta)
          Text('Revisada por ${op['resuelta_por']}${(op['nota_resolucion'] as String? ?? '').isEmpty ? '' : ': ${op['nota_resolucion']}'}',
              style: const TextStyle(color: Colores.texto2, fontSize: 12))
        else if (admin)
          Align(alignment: Alignment.centerRight, child: Boton.secundario('Marcar como revisada', pequeno: true, icono: Ic.check, alPulsar: () => _resolver(op))),
      ]),
    );
  }
}
