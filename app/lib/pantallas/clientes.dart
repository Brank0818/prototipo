import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'detalle_cliente.dart';
import 'formulario_cliente.dart';

/// Clientes con deuda primero (los de último movimiento más antiguo arriba) y
/// acordeón «Clientes sin deuda». La búsqueda muestra una sola lista alfabética.
class PantallaClientes extends StatefulWidget {
  const PantallaClientes({super.key});
  @override
  State<PantallaClientes> createState() => _PantallaClientesState();
}

class _PantallaClientesState extends State<PantallaClientes> {
  final _buscar = TextEditingController();
  var _consulta = '';

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final hoy = fechaLarga(DateTime.now());
    final pendientes = {for (final p in e.enCola) p.clienteId};

    Widget tarjeta(ClienteListado x) => _TarjetaCliente(x, sinEnviar: x.cliente.pendiente || pendientes.contains(x.cliente.id));

    final List<Widget> lista;
    if (_consulta.trim().isNotEmpty) {
      final r = buscarClientes(e.clientes, _consulta);
      lista = r.isEmpty
          ? [const EstadoVacio(icono: Icons.search_off, titulo: 'Sin resultados', mensaje: 'Busca por nombre o número de documento.')]
          : [Seccion('Resultados', extra: Contador(r.length)), for (final x in r) tarjeta(x)];
    } else {
      final g = agruparClientes(e.clientes);
      lista = [
        Seccion('Con deuda', extra: Contador(g.conDeuda.length)),
        if (g.conDeuda.isEmpty) const EstadoVacio(icono: Icons.verified_outlined, titulo: 'Nadie debe nada', mensaje: 'Los clientes con deuda aparecerán aquí.'),
        for (final x in g.conDeuda) tarjeta(x),
        if (g.sinDeuda.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                shape: const Border(),
                title: Row(children: [const Flexible(child: Text('Clientes sin deuda', overflow: TextOverflow.ellipsis)), const SizedBox(width: 8), Contador(g.sinDeuda.length)]),
                childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                children: [for (final x in g.sinDeuda) tarjeta(x)],
              ),
            ),
          ),
      ];
    }

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Clientes'),
          Text(hoy, style: const TextStyle(fontSize: 12, color: Colores.texto2, fontWeight: FontWeight.w400)),
        ]),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: TextField(
              controller: _buscar,
              onChanged: (v) => setState(() => _consulta = v),
              decoration: InputDecoration(
                hintText: 'Buscar por nombre o documento',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                suffixIcon: _consulta.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() {
                          _buscar.clear();
                          _consulta = '';
                        }),
                      ),
              ),
            ),
          ),
        ),
      ),
      body: Column(children: [
        const BarraSincronizacion(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: e.sincronizar,
            child: ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 96), children: lista),
          ),
        ),
      ]),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Registrar cliente',
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PantallaFormularioCliente())),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _TarjetaCliente extends StatelessWidget {
  final ClienteListado x;
  final bool sinEnviar;
  const _TarjetaCliente(this.x, {required this.sinEnviar});

  @override
  Widget build(BuildContext context) {
    final s = x.situacion;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PantallaDetalleCliente(x.cliente.id))),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(x.cliente.nombre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w600, color: s.inactivo ? Colores.apagado : Colores.texto)),
                ),
                if (sinEnviar) const Etiqueta.pendiente(),
                if (s.inactivo) const Etiqueta('Inactivo'),
              ]),
              const SizedBox(height: 8),
              if (s.conDeuda) ...[
                Row(children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(formatoSoles(s.saldo.dinero),
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w300, color: s.saldo.dinero > 0 ? Colores.verde : Colores.texto2)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.schedule, size: 14, color: Colores.texto2),
                  const SizedBox(width: 4),
                  Antiguedad(s.ultimoMovimientoEn!, estilo: const TextStyle(fontSize: 12, color: Colores.texto2)),
                ]),
                if (s.saldo.totalBalones > 0) ...[const SizedBox(height: 8), FichasBalones(s.saldo)],
              ] else
                Text(x.cliente.documento.isEmpty ? 'Sin deuda' : 'Sin deuda · ${x.cliente.documento}',
                    style: const TextStyle(color: Colores.texto2, fontSize: 13)),
            ]),
          ),
        ),
      ),
    );
  }
}
