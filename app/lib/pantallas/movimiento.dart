import 'package:flutter/services.dart';
import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'detalle_cliente.dart';

/// Registro de un movimiento, como `js/views/movement.js`, con uno o dos conceptos:
/// columna de deudas («Debe efectivo», «Debe balon(es)») y columna de pagos
/// («Pago efectivo», «Entrega balon(es)»). Solo se combinan conceptos de la misma
/// columna; la regla está en el dominio (`validarDetalles`).
/// Con [movimientoId] modifica el último movimiento del cliente (solo con conexión);
/// la modificación no se señala en pantalla, solo queda en la auditoría.
class PantallaMovimiento extends StatefulWidget {
  final String clienteId;
  final String? movimientoId;
  const PantallaMovimiento({super.key, required this.clienteId, this.movimientoId});
  @override
  State<PantallaMovimiento> createState() => _PantallaMovimientoState();
}

const _balonPorDefecto = '10';

/// Columnas de conceptos: deudas a la izquierda, pagos y entregas a la derecha.
const _columnaDeudas = [deudaDinero, deudaBalon];
const _columnaPagos = [pagoDinero, entregaBalon];

class _PantallaMovimientoState extends State<PantallaMovimiento> {
  final _notas = TextEditingController();
  final _importe = TextEditingController();
  final _cantidad = TextEditingController();
  var _balon = _balonPorDefecto;

  /// Conceptos elegidos (uno o dos, de la misma columna).
  final _seleccion = <String>{};

  /// Errores por campo ('importe', 'balon', 'cantidad').
  var _errores = <String, String>{};
  var _guardando = false;
  Ubicacion? _objetivo;

  bool get _editando => widget.movimientoId != null;

  String? get _conceptoDinero => _seleccion.where((id) => conceptos[id]!.esDinero).firstOrNull;
  String? get _conceptoBalon => _seleccion.where((id) => !conceptos[id]!.esDinero).firstOrNull;

  @override
  void initState() {
    super.initState();
    final c = context.read<EstadoApp>().cliente(widget.clienteId);
    if (_editando && c != null) {
      final u = buscarMovimiento(c, widget.movimientoId!);
      if (u != null && identical(u.movimiento, ultimoMovimiento(c))) {
        _objetivo = u;
        for (final d in u.movimiento.detalles) {
          _seleccion.add(d.concepto);
          if (d.info.esDinero) {
            _importe.text = solesEditable(d.monto!);
          } else {
            _balon = d.balon!;
            _cantidad.text = '${d.cantidad}';
          }
        }
        _notas.text = u.movimiento.notas;
      }
    }
  }

  @override
  void dispose() {
    _notas.dispose();
    _importe.dispose();
    _cantidad.dispose();
    super.dispose();
  }

  /// Marca o desmarca un concepto. Elegir uno de la otra columna deja solo ese.
  void _alternar(Concepto c) => setState(() {
        if (!_seleccion.remove(c.id)) {
          if (_seleccion.any((id) => conceptos[id]!.esDeuda != c.esDeuda)) _seleccion.clear();
          _seleccion.add(c.id);
        }
        _errores = {};
      });

  /// Abre el detalle del cliente sin animación (reemplaza todo lo que haya sobre la lista).
  void _verDetalle() {
    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder<void>(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => PantallaDetalleCliente(widget.clienteId),
      ),
      (r) => r.isFirst,
    );
  }

  /// Los errores del formulario se muestran en una ventana emergente.
  Future<void> _mostrarError(String mensaje) async {
    if (mounted) await alerta(context, titulo: 'No se pudo guardar', mensaje: mensaje, icono: Ic.alert);
  }

  Future<void> _guardar() async {
    final e = context.read<EstadoApp>();
    if (_seleccion.isEmpty) {
      await _mostrarError('Selecciona al menos un concepto.');
      return;
    }
    final dinero = _conceptoDinero;
    final balon = _conceptoBalon;
    final leidas = leerFilas([
      if (dinero != null) FilaMovimiento(concepto: dinero, importe: _importe.text),
      if (balon != null) FilaMovimiento(concepto: balon, balon: _balon, cantidad: _cantidad.text),
    ]);
    // Los campos con errores quedan marcados en el formulario.
    setState(() => _errores = {for (final m in leidas.errores) ...m});
    if (!leidas.ok) return;

    if (_editando) {
      setState(() => _guardando = true);
      try {
        await e.editarMovimiento(widget.clienteId, widget.movimientoId!, leidas.detalles, _notas.text);
        if (mounted) Navigator.pop(context);
      } on Fallo catch (f) {
        await _mostrarError(f.mensaje);
      } finally {
        if (mounted) setState(() => _guardando = false);
      }
      return;
    }

    final chk = e.comprobar(widget.clienteId, leidas.detalles, _notas.text);
    if (!chk.ok) {
      await _mostrarError(chk.error!);
      return;
    }
    final cliente = e.cliente(widget.clienteId)!;
    final ok = await confirmar(context,
        titulo: '¿Registrar movimiento?',
        mensaje: (chk.abriraDeuda ? 'Se abrirá una nueva deuda para ${cliente.nombre}.' : 'Se registrará en la deuda ${chk.activo!.etiqueta} de ${cliente.nombre}.') +
            (chk.saldara ? ' Todos los saldos quedarán en cero y la deuda se marcará como saldada.' : ''),
        icono: Ic.note);
    if (!ok || !mounted) return;

    setState(() => _guardando = true);
    try {
      final r = await e.registrarMovimiento(widget.clienteId, leidas.detalles, _notas.text);
      if (!mounted) return;
      if (r.rechazo != null) {
        await alerta(context, titulo: 'El servidor rechazó el movimiento', mensaje: r.rechazo!);
        if (mounted) Navigator.pop(context);
        return;
      }
      var mensaje = r.enCola ? 'Movimiento guardado en el celular · se enviará al recuperar la conexión' : 'Movimiento registrado';
      if (!r.enCola && chk.saldara) mensaje += ' · deuda saldada';
      if (!r.enCola && chk.abriraDeuda) mensaje += ' · nueva deuda';
      avisar(context, mensaje);
      Navigator.pop(context);
    } on Fallo catch (f) {
      await _mostrarError(f.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final c = e.cliente(widget.clienteId);
    final titulo = _editando ? 'Modificar movimiento' : 'Nuevo movimiento';
    if (c == null) {
      return Pantalla(titulo: titulo, atras: true, hijos: const [EstadoVacio(icono: Ic.alert, titulo: 'Página no encontrada', mensaje: 'El cliente o la página que buscas no existe.')]);
    }

    final banner = _Banner(nombre: c.nombre, saldo: saldoCliente(c), alHistorial: _verDetalle);
    final verDetalle = Boton('Ver detalle', alPulsar: _verDetalle);

    final List<Widget> cuerpo;
    Widget? pie;
    if (_editando && c.activo && _objetivo == null) {
      cuerpo = [banner, EstadoVacio(icono: Ic.alert, titulo: 'No se puede modificar', mensaje: 'Solo se puede modificar el último movimiento del cliente.', accion: verDetalle)];
    } else if (!c.activo) {
      cuerpo = [
        banner,
        EstadoVacio(
            icono: Ic.power,
            titulo: 'Cliente desactivado',
            mensaje: 'No se pueden registrar movimientos para clientes desactivados. Puedes reactivarlo desde su detalle.',
            accion: verDetalle),
      ];
    } else {
      final angosto = MediaQuery.sizeOf(context).width <= 360;
      final cancelar = Boton.secundario('Cancelar', alPulsar: () => Navigator.pop(context));
      final guardar = Boton(_editando ? 'Guardar cambios' : 'Guardar movimiento', icono: Ic.check, cargando: _guardando, alPulsar: _guardar);
      cuerpo = [
        banner,
        Seccion(titulo),
        if (_editando) ...[const Pista(Ic.cloudUp, 'Modificar un movimiento requiere conexión.'), const SizedBox(height: 14)],
        _tarjetaMovimiento(),
        const SizedBox(height: 14),
        Campo(
          etiqueta: 'Observaciones',
          opcional: true,
          separacion: 6,
          margen: 12,
          child: Entrada(controller: _notas, maxLargo: maxNotas, maxLineas: 4, minLineas: 2, compacto: true),
        ),
      ];
      // Botones fijos al pie: siempre visibles aunque el formulario sea largo.
      pie = angosto
          ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [cancelar, const SizedBox(height: 10), guardar])
          : Row(children: [Expanded(flex: 10, child: cancelar), const SizedBox(width: 10), Expanded(flex: 14, child: guardar)]);
    }

    return Pantalla(titulo: titulo, atras: true, estrecho: true, hijos: cuerpo, pie: pie);
  }

  /// Conceptos en dos columnas y, debajo, los campos de los conceptos elegidos.
  Widget _tarjetaMovimiento() {
    Widget columna(List<String> ids) => Column(children: [
          for (final (i, id) in ids.indexed) ...[
            if (i > 0) const SizedBox(height: 8),
            _Mosaico(conceptos[id]!, seleccionado: _seleccion.contains(id), alPulsar: () => _alternar(conceptos[id]!)),
          ],
        ]);

    final dinero = _conceptoDinero;
    final balon = _conceptoBalon;
    final campos = <Widget>[
      if (dinero != null)
        Campo(
          etiqueta: 'Importe',
          separacion: 6,
          margen: 12,
          error: _errores['importe'],
          child: Entrada(
            controller: _importe,
            prefijo: 'S/',
            pista: '0.00',
            compacto: true,
            error: _errores['importe'] != null,
            teclado: const TextInputType.numberWithOptions(decimal: true),
            formateadores: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            alCambiar: (_) => setState(() => _errores = {}),
          ),
        ),
      if (balon != null)
        LayoutBuilder(builder: (context, k) {
          final tipo = Campo(
            etiqueta: 'Tipo de balón',
            separacion: 6,
            margen: 12,
            error: _errores['balon'],
            child: Row(children: [
              for (final (j, b) in balones.indexed) ...[
                if (j > 0) const SizedBox(width: 8),
                Expanded(child: _FichaBalon(b.id, seleccionada: _balon == b.id, alPulsar: () => setState(() => _balon = b.id))),
              ],
            ]),
          );
          final cantidad = Campo(
            etiqueta: 'Cantidad',
            separacion: 6,
            margen: 12,
            error: _errores['cantidad'],
            child: _Contador(controller: _cantidad, error: _errores['cantidad'] != null, alCambiar: () => setState(() => _errores = {})),
          );
          return k.maxWidth >= 540
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: tipo), const SizedBox(width: 14), SizedBox(width: 170, child: cantidad)])
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [tipo, cantidad]);
        }),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 2),
      decoration: BoxDecoration(color: Colores.superficie, borderRadius: BorderRadius.circular(Radios.lg), border: Border.all(color: Colores.linea)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Deudas | separador | pagos y entregas.
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: columna(_columnaDeudas)),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4), child: LineaPunteada(vertical: true)),
            Expanded(child: columna(_columnaPagos)),
          ]),
        ),
        const SizedBox(height: 14),
        if (campos.isEmpty)
          const Padding(padding: EdgeInsets.only(bottom: 12), child: Pista(Ic.info, 'Selecciona al menos un concepto.'))
        else
          ...campos,
      ]),
    );
  }
}

/// `.client-banner`: nombre del cliente sobre el degradado violeta, lo que debe en una
/// sola fila (saldo y balones) y acceso al historial.
class _Banner extends StatelessWidget {
  final String nombre;
  final Saldo saldo;
  final VoidCallback alHistorial;
  const _Banner({required this.nombre, required this.saldo, required this.alHistorial});

  @override
  Widget build(BuildContext context) {
    final angosto = MediaQuery.sizeOf(context).width < 420;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: FondoHeroe(
        child: Stack(children: [
          const Positioned(right: -90, top: -110, child: AnilloDeco(claro: true)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text(nombre, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w400, height: 1.25))),
                const SizedBox(width: 10),
                Boton('Historial', icono: Ic.history, tipo: TipoBoton.fantasma, pequeno: true, soloIcono: angosto, alto: angosto ? 40 : null, alPulsar: alHistorial),
              ]),
              const SizedBox(height: 8),
              // Mini resumen en una fila: balones a la izquierda, saldo a la derecha (si no caben, se reducen).
              Row(children: [
                Expanded(
                  child: saldo.totalBalones > 0
                      ? FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: FichasBalones(saldo, unaFila: true, sobreHeroe: true))
                      : const SizedBox.shrink(),
                ),
                const SizedBox(width: 10),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(formatoSoles(saldo.dinero),
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500, color: saldo.dinero == 0 ? Colores.texto2 : Colores.texto)),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// `.tile`: concepto seleccionable con su icono y signo.
class _Mosaico extends StatelessWidget {
  final Concepto concepto;
  final bool seleccionado;
  final VoidCallback alPulsar;
  const _Mosaico(this.concepto, {required this.seleccionado, required this.alPulsar});

  @override
  Widget build(BuildContext context) {
    final forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radios.md),
      side: BorderSide(color: seleccionado ? Colores.acento : Colores.linea2),
    );
    return Semantics(
      selected: seleccionado,
      button: true,
      child: Material(
        color: seleccionado ? Color.alphaBlend(Colores.acentoSuave, Colores.superficie) : Colores.superficie2,
        shape: forma,
        child: InkWell(
          customBorder: forma,
          onTap: alPulsar,
          child: Container(
            constraints: const BoxConstraints(minHeight: 54),
            padding: const EdgeInsets.fromLTRB(7, 7, 10, 7),
            child: Row(children: [
              IconoConcepto(concepto, tamano: 38, seleccionado: seleccionado, fondoInsignia: Colores.superficie2),
              const SizedBox(width: 10),
              Expanded(
                child: Text(concepto.etiqueta, style: TextStyle(fontSize: 13, height: 1.2, color: seleccionado ? Colores.texto : Colores.texto2)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// `.day-chip`: tipo de balón («Balón 10 kg»).
class _FichaBalon extends StatelessWidget {
  final String kg;
  final bool seleccionada;
  final VoidCallback alPulsar;
  const _FichaBalon(this.kg, {required this.seleccionada, required this.alPulsar});

  @override
  Widget build(BuildContext context) {
    final forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radios.md),
      side: BorderSide(color: seleccionada ? Colores.acento : Colores.linea2),
    );
    final secundario = seleccionada ? Colores.acento2 : Colores.apagado;
    return Semantics(
      selected: seleccionada,
      button: true,
      child: Material(
        color: seleccionada ? Color.alphaBlend(Colores.acentoSuave, Colores.superficie) : Colores.superficie2,
        shape: forma,
        child: InkWell(
          customBorder: forma,
          onTap: alPulsar,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Balón', style: TextStyle(fontSize: 11, height: 1.15, color: secundario)),
              const SizedBox(height: 2),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: kg),
                  TextSpan(text: ' kg', style: TextStyle(fontSize: 11, color: seleccionada ? Colores.acento2 : Colores.texto2)),
                ]),
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w300, height: 1.15),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// `.stepper`: cantidad con botones − y +.
class _Contador extends StatelessWidget {
  final TextEditingController controller;
  final bool error;
  final VoidCallback alCambiar;
  const _Contador({required this.controller, required this.error, required this.alCambiar});

  void _paso(int d) {
    final actual = int.tryParse(controller.text) ?? 0;
    controller.text = '${(actual + d).clamp(0, maxCantidadBalones)}';
    alCambiar();
  }

  @override
  Widget build(BuildContext context) {
    Widget boton(List<Forma> icono, String tooltip, int d) => Tooltip(
          message: tooltip,
          child: Material(
            color: Colores.superficie3,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _paso(d),
              child: SizedBox(width: 44, height: 44, child: Center(child: Icono(icono, tamano: 20, grosor: 2.2))),
            ),
          ),
        );
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: Colores.superficie2,
        borderRadius: BorderRadius.circular(Radios.sm),
        border: Border.all(color: error ? Colores.rojo : Colores.linea2),
        boxShadow: error ? [BoxShadow(color: Colores.rojoSuave, spreadRadius: 3)] : null,
      ),
      child: Row(children: [
        boton(Ic.minus, 'Restar uno', -1),
        Expanded(
          child: TextField(
            controller: controller,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
            onChanged: (_) => alCambiar(),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w300, height: 1.2),
            decoration: InputDecoration(
              hintText: '0',
              hintStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w300, color: Colores.apagado),
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(vertical: 8),
            ),
          ),
        ),
        boton(Ic.plus, 'Sumar uno', 1),
      ]),
    );
  }
}
