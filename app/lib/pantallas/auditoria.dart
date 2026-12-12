import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'detalle_cliente.dart';

const _tipos = [
  ('', 'Todos', Icons.list),
  ('movimiento', 'Movimientos', Icons.payments_outlined),
  ('contrato', 'Deudas', Icons.description_outlined),
  ('cliente', 'Clientes', Icons.people_outline),
  ('sincronizacion', 'Sincronización', Icons.sync_problem_outlined),
  ('sesion', 'Sesión', Icons.login),
  ('usuario', 'Usuarios', Icons.manage_accounts_outlined),
];

/// Historial de auditoría (solo administradores, solo con conexión).
class PantallaAuditoria extends StatefulWidget {
  const PantallaAuditoria({super.key});
  @override
  State<PantallaAuditoria> createState() => _PantallaAuditoriaState();
}

class _PantallaAuditoriaState extends State<PantallaAuditoria> {
  final _buscar = TextEditingController();
  var _tipo = '';
  var _registros = <Map<String, dynamic>>[];
  var _hayMas = false;
  var _cargando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar({bool mas = false}) async {
    final e = context.read<EstadoApp>();
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final r = await e.enLineaObligatorio((api) => api.get('/auditoria', {
            'tipo': _tipo,
            'q': _buscar.text.trim(),
            if (mas && _registros.isNotEmpty) 'antes': '${_registros.last['id']}',
          }));
      final nuevos = [for (final x in r['registros'] as List) (x as Map).cast<String, dynamic>()];
      setState(() {
        _registros = mas ? [..._registros, ...nuevos] : nuevos;
        _hayMas = r['hay_mas'] == true;
      });
    } on Fallo catch (f) {
      setState(() => _error = f.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final hijos = <Widget>[];
    var dia = '';
    for (final a in _registros) {
      final fecha = DateTime.parse(a['fecha'] as String);
      final d = formatoFecha(fecha);
      if (d != dia) {
        hijos.add(Padding(padding: const EdgeInsets.fromLTRB(4, 14, 4, 6), child: Text(d, style: const TextStyle(color: Colores.texto2, fontWeight: FontWeight.w600))));
        dia = d;
      }
      final tipo = _tipos.firstWhere((t) => t.$1 == a['tipo'], orElse: () => _tipos.first);
      final clienteId = a['cliente_id'] as String?;
      hijos.add(Card(
        margin: const EdgeInsets.only(bottom: 6),
        child: ListTile(
          leading: CircleAvatar(backgroundColor: Colores.superficie2, child: Icon(tipo.$3, size: 20, color: Colores.acento)),
          title: Text(a['accion'] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text('${a['descripcion']}\n${formatoHora(fecha)} · ${a['usuario_nombre']} · #${a['id']}', style: const TextStyle(color: Colores.texto2)),
          isThreeLine: true,
          onTap: clienteId != null && e.cliente(clienteId) != null
              ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => PantallaDetalleCliente(clienteId)))
              : null,
        ),
      ));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Auditoría'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(108),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _buscar,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _cargar(),
                decoration: const InputDecoration(hintText: 'Buscar acción, cliente o usuario', prefixIcon: Icon(Icons.search), isDense: true),
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                for (final t in _tipos)
                  Padding(
                    padding: const EdgeInsets.only(right: 6, bottom: 6),
                    child: ChoiceChip(
                      label: Text(t.$2),
                      selected: _tipo == t.$1,
                      selectedColor: Colores.acentoSuave,
                      showCheckmark: false,
                      onSelected: (_) {
                        setState(() => _tipo = t.$1);
                        _cargar();
                      },
                    ),
                  ),
              ]),
            ),
          ]),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 32), children: [
          if (_error != null)
            EstadoVacio(
              icono: _error == falloSinConexion.mensaje ? Icons.cloud_off_outlined : Icons.error_outline,
              titulo: _error == falloSinConexion.mensaje ? 'La auditoría necesita conexión' : 'No se pudo cargar',
              mensaje: _error!,
              accion: OutlinedButton(onPressed: _cargar, child: const Text('Reintentar')),
            )
          else if (_registros.isEmpty && !_cargando)
            const EstadoVacio(icono: Icons.fact_check_outlined, titulo: 'Sin registros', mensaje: 'No hay acciones que coincidan con la búsqueda.')
          else ...[
            ...hijos,
            if (_hayMas) OutlinedButton(onPressed: _cargando ? null : () => _cargar(mas: true), child: const Text('Ver más')),
          ],
          if (_cargando) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        ]),
      ),
    );
  }
}
