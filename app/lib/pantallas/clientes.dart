import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'detalle_cliente.dart';
import 'formulario_cliente.dart';

/// Pantalla principal, como `js/views/clients.js`.
/// Sin búsqueda: clientes con deuda primero y «Clientes sin deuda» en acordeón.
/// Con búsqueda: una sola lista de resultados, en orden alfabético.
/// Encima de la lista, filtros combinables (`FiltrosDeuda`): Balones (debe balones), Dinero (debe dinero) y Más de 3 días;
/// se suman: aparece quien cumpla cualquiera de los activos. Al empezar una búsqueda se quitan los filtros
/// elegidos antes (luego se pueden volver a elegir) y la «x» del buscador también los quita.
class PantallaClientes extends StatefulWidget {
  const PantallaClientes({super.key});
  @override
  State<PantallaClientes> createState() => _PantallaClientesState();
}

class _PantallaClientesState extends State<PantallaClientes> {
  final _buscar = TextEditingController();
  var _consulta = '';
  var _acordeonAbierto = false;
  var _filtros = const FiltrosDeuda();

  /// Antes de cambiar de pantalla se suelta el foco del buscador: así, al volver a la
  /// lista, el teclado no se abre solo.
  void _ir(Widget pantalla) {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.push(context, MaterialPageRoute(builder: (_) => pantalla));
  }

  void _abrir(Cliente c) => _ir(PantallaDetalleCliente(c.id));

  /// Búsqueda sin resultados: registra ese cliente con lo buscado ya escrito y limpia la búsqueda.
  void _agregarBuscado(String consulta) {
    _buscar.clear();
    setState(() => _consulta = '');
    _ir(PantallaFormularioCliente.desdeBusqueda(consulta));
  }

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final pendientes = {for (final p in e.enCola) p.clienteId};
    bool sinEnviar(ClienteListado x) => x.cliente.pendiente || pendientes.contains(x.cliente.id);

    // Encima de la lista: los tres filtros se reparten el ancho (se activan y desactivan por separado).
    final filtros = Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(children: [
        Expanded(
          child: Ficha('Balones',
              encoger: true,
              seleccionada: _filtros.soloBalones,
              alPulsar: () => setState(() => _filtros = _filtros.copiar(soloBalones: !_filtros.soloBalones))),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Ficha('Dinero',
              encoger: true,
              seleccionada: _filtros.soloDinero,
              alPulsar: () => setState(() => _filtros = _filtros.copiar(soloDinero: !_filtros.soloDinero))),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Ficha('Más de ${FiltrosDeuda.diasAntiguedad} días',
              encoger: true,
              seleccionada: _filtros.antiguos,
              alPulsar: () => setState(() => _filtros = _filtros.copiar(antiguos: !_filtros.antiguos))),
        ),
      ]),
    );

    final consulta = _consulta.trim();
    final ahora = DateTime.now();
    final List<Widget> cuerpo;
    if (consulta.isNotEmpty) {
      final r = _filtros.aplicar(buscarClientes(e.clientes, consulta), ahora);
      cuerpo = [
        filtros,
        Seccion('Resultados', extra: Contador(r.length)),
        if (r.isEmpty && _filtros.activos)
          EstadoVacio(icono: Ic.search, titulo: 'Sin resultados', mensaje: 'Ningún cliente con deuda coincide con “$consulta” y los filtros elegidos.')
        else if (r.isEmpty)
          EstadoVacio(
            icono: Ic.search,
            titulo: 'Sin resultados',
            mensaje: 'Ningún cliente coincide con “$consulta”.',
            accion: Boton('Agregar cliente', icono: Ic.plus, alPulsar: () => _agregarBuscado(consulta)),
          )
        else
          _Rejilla([for (final x in r) _TarjetaCliente(x, sinEnviar: sinEnviar(x), alPulsar: () => _abrir(x.cliente))]),
      ];
    } else if (_filtros.activos) {
      // Con filtros solo cuentan los clientes con deuda: el acordeón de «sin deuda» no se muestra.
      final r = _filtros.aplicar(agruparClientes(e.clientes).conDeuda, ahora);
      cuerpo = [
        filtros,
        Seccion('Filtrados', extra: Contador(r.length)),
        if (r.isEmpty)
          const EstadoVacio(icono: Ic.search, titulo: 'Sin resultados', mensaje: 'Ningún cliente con deuda cumple los filtros elegidos.')
        else
          _Rejilla([for (final x in r) _TarjetaCliente(x, sinEnviar: sinEnviar(x), alPulsar: () => _abrir(x.cliente))]),
      ];
    } else {
      final g = agruparClientes(e.clientes);
      cuerpo = [
        filtros,
        Seccion('Con deuda', extra: Contador(g.conDeuda.length)),
        if (g.conDeuda.isEmpty)
          const EstadoVacio(icono: Ic.check, titulo: 'Ningún cliente con deuda', mensaje: 'Las deudas registradas aparecerán aquí.')
        else
          _Rejilla([for (final x in g.conDeuda) _TarjetaCliente(x, sinEnviar: sinEnviar(x), alPulsar: () => _abrir(x.cliente))]),
        const SizedBox(height: 26),
        _Acordeon(
          titulo: 'Clientes sin deuda',
          cantidad: g.sinDeuda.length,
          abierto: _acordeonAbierto,
          alCambiar: () => setState(() => _acordeonAbierto = !_acordeonAbierto),
          child: g.sinDeuda.isEmpty
              ? const NotaApagada('Todos los clientes tienen deuda pendiente.')
              : _Rejilla(separacion: 8, [for (final x in g.sinDeuda) _FilaSinDeuda(x, sinEnviar: sinEnviar(x), alPulsar: () => _abrir(x.cliente))]),
        ),
        const SizedBox(height: 20),
      ];
    }

    return Pantalla(
      titulo: 'Clientes con deuda',
      espacioNav: true,
      alRefrescar: e.sincronizar,
      extra: Buscador(
        controller: _buscar,
        pista: 'Buscar por nombre o documento',
        alCambiar: (v) => setState(() {
          // Empieza una búsqueda: los filtros elegidos antes se quitan.
          if (_consulta.trim().isEmpty && v.trim().isNotEmpty) _filtros = const FiltrosDeuda();
          _consulta = v;
        }),
        alLimpiar: () => setState(() => _filtros = const FiltrosDeuda()),
      ),
      fab: BotonFlotante(
        tooltip: 'Registrar nuevo cliente',
        alPulsar: () => _ir(const PantallaFormularioCliente()),
      ),
      hijos: cuerpo,
    );
  }
}

/// `.client-grid` / `.row-list`: una columna en el celular, dos desde 720 px y tres desde 1240 px.
class _Rejilla extends StatelessWidget {
  final List<Widget> hijos;
  final double separacion;
  const _Rejilla(this.hijos, {this.separacion = 12});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, k) {
        final columnas = k.maxWidth >= 1200 ? 3 : (k.maxWidth >= 688 ? 2 : 1);
        if (columnas == 1) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, h) in hijos.indexed) ...[if (i > 0) SizedBox(height: separacion), h],
          ]);
        }
        final ancho = (k.maxWidth - separacion * (columnas - 1)) / columnas;
        return Wrap(spacing: separacion, runSpacing: separacion, children: [for (final h in hijos) SizedBox(width: ancho, child: h)]);
      });
}

/// `.client-card`
class _TarjetaCliente extends StatelessWidget {
  final ClienteListado x;
  final bool sinEnviar;
  final VoidCallback alPulsar;
  const _TarjetaCliente(this.x, {required this.sinEnviar, required this.alPulsar});

  @override
  Widget build(BuildContext context) {
    final s = x.situacion;
    final b = s.saldo;
    final conDeuda = s.conDeuda;
    final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radios.lg), side: BorderSide(color: Colores.linea));
    return DecoratedBox(
      decoration: BoxDecoration(gradient: Colores.tarjeta, borderRadius: BorderRadius.circular(Radios.lg)),
      child: Material(
        type: MaterialType.transparency,
        shape: forma,
        child: InkWell(
          customBorder: forma,
          onTap: alPulsar,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              LayoutBuilder(
                builder: (context, k) => Row(children: [
                  AvatarCliente(x.cliente.nombre, apagado: !conDeuda),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Row(children: [
                      Flexible(
                        child: Text(x.cliente.nombre,
                            style: TextStyle(fontSize: 15, height: 1.25, color: s.inactivo ? Colores.apagado : Colores.texto)),
                      ),
                      if (sinEnviar) ...[const SizedBox(width: 8), const PuntoPendiente()],
                    ]),
                  ),
                  SizedBox(width: 12),
                  if (conDeuda)
                    // El monto nunca se parte: si no cabe, se reduce.
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: k.maxWidth * 0.5),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(formatoSoles(b.dinero),
                            style: TextStyle(
                                fontSize: MediaQuery.sizeOf(context).width <= 360 ? 19 : 21,
                                fontWeight: FontWeight.w300,
                                height: 1.1,
                                letterSpacing: -0.21,
                                color: b.dinero == 0 ? Colores.apagado : Colores.texto)),
                      ),
                    )
                  else if (s.inactivo)
                    const Etiqueta.apagada('Inactivo')
                  else
                    const MarcaSaldado(),
                ]),
              ),
              if (conDeuda) ...[
                const SizedBox(height: 10),
                // `.cc-bottom`: balones a la izquierda y antigüedad a la derecha.
                Padding(
                  padding: EdgeInsets.only(top: 9),
                  child: LayoutBuilder(
                    builder: (context, k) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      // Balones siempre en una sola fila: si no caben, se reducen.
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: FichasBalones(b, unaFila: true),
                          ),
                        ),
                      ),
                      if (s.ultimoMovimientoEn != null) ...[
                        const SizedBox(width: 10),
                        // La antigüedad ocupa su ancho (como mucho el 45 %), pegada a la derecha.
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: k.maxWidth * 0.45),
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icono(Ic.clock, tamano: 14, color: Colores.acento),
                              const SizedBox(width: 5),
                              Flexible(child: Antiguedad(s.ultimoMovimientoEn!, estilo: TextStyle(fontSize: 12.5, color: Colores.texto2))),
                            ]),
                          ),
                        ),
                      ],
                    ]),
                  ),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

/// `.row-pill`: fila compacta de un cliente sin deuda.
class _FilaSinDeuda extends StatelessWidget {
  final ClienteListado x;
  final bool sinEnviar;
  final VoidCallback alPulsar;
  const _FilaSinDeuda(this.x, {required this.sinEnviar, required this.alPulsar});

  @override
  Widget build(BuildContext context) {
    final inactivo = x.situacion.inactivo;
    final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radios.md), side: BorderSide(color: Colores.linea));
    return Material(
      color: Colores.superficie,
      shape: forma,
      child: InkWell(
        customBorder: forma,
        onTap: alPulsar,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.fromLTRB(9, 8, 12, 8),
          child: Row(children: [
            AvatarCliente(x.cliente.nombre, apagado: true),
            const SizedBox(width: 12),
            // Nombre y punto ocupan todo el ancho libre: la marca queda pegada a la derecha.
            Expanded(
              child: Row(children: [
                Flexible(
                  child: Text(x.cliente.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: inactivo ? Colores.apagado : Colores.texto)),
                ),
                if (sinEnviar) ...[const SizedBox(width: 8), const PuntoPendiente()],
              ]),
            ),
            SizedBox(width: 8),
            if (inactivo) const Etiqueta.apagada('Inactivo') else const MarcaSaldado(),
          ]),
        ),
      ),
    );
  }
}

/// `.accordion`: cabecera con contador y flecha que gira.
class _Acordeon extends StatelessWidget {
  final String titulo;
  final int cantidad;
  final bool abierto;
  final VoidCallback alCambiar;
  final Widget child;
  const _Acordeon({required this.titulo, required this.cantidad, required this.abierto, required this.alCambiar, required this.child});

  @override
  Widget build(BuildContext context) {
    final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radios.md), side: BorderSide(color: Colores.linea));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(
        button: true,
        expanded: abierto,
        child: Material(
          color: Colores.superficie,
          shape: forma,
          child: InkWell(
            customBorder: forma,
            onTap: alCambiar,
            child: SizedBox(
              height: 52,
              child: Padding(
                padding: const EdgeInsets.only(left: 18, right: 10),
                child: Row(children: [
                  Expanded(child: Text(titulo, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15))),
                  const SizedBox(width: 10),
                  Contador(cantidad),
                  const SizedBox(width: 10),
                  AnimatedRotation(
                    turns: abierto ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: SizedBox(width: 32, height: 32, child: Center(child: Icono(Ic.chevronDown, tamano: 18, color: Colores.texto2))),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
      if (abierto) Padding(padding: const EdgeInsets.only(top: 10), child: child),
    ]);
  }
}
