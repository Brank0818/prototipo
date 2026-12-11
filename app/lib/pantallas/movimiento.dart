import 'package:flutter/services.dart';
import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'detalle_cliente.dart';

/// Registro de movimientos con varios conceptos (dinero y balones), como `js/views/movement.js`.
/// Con [movimientoId] modifica el último movimiento del cliente (solo con conexión);
/// la modificación no se señala en pantalla, solo queda en la auditoría.
class PantallaMovimiento extends StatefulWidget {
  final String clienteId;
  final String? movimientoId;
  const PantallaMovimiento({super.key, required this.clienteId, this.movimientoId});
  @override
  State<PantallaMovimiento> createState() => _PantallaMovimientoState();
}

class _Fila {
  final FilaMovimiento datos;
  final TextEditingController importe;
  final TextEditingController cantidad;
  final key = UniqueKey();
  _Fila(this.datos)
      : importe = TextEditingController(text: datos.importe),
        cantidad = TextEditingController(text: datos.cantidad);

  FilaMovimiento leer() => FilaMovimiento(concepto: datos.concepto, importe: importe.text, balon: datos.balon, cantidad: cantidad.text);
}

const _balonPorDefecto = '10';

class _PantallaMovimientoState extends State<PantallaMovimiento> {
  final _notas = TextEditingController();
  var _filas = <_Fila>[];
  var _errores = <Map<String, String>>[];
  var _guardando = false;
  Ubicacion? _objetivo;

  bool get _editando => widget.movimientoId != null;

  @override
  void initState() {
    super.initState();
    final c = context.read<EstadoApp>().cliente(widget.clienteId);
    if (_editando && c != null) {
      final u = buscarMovimiento(c, widget.movimientoId!);
      if (u != null && identical(u.movimiento, ultimoMovimiento(c))) {
        _objetivo = u;
        _filas = [for (final d in u.movimiento.detalles) _Fila(FilaMovimiento.desde(d))];
        _notas.text = u.movimiento.notas;
      }
    }
    if (_filas.isEmpty) _filas = [_Fila(FilaMovimiento())];
  }

  void _verDetalle() {
    Navigator.of(context)
      ..popUntil((r) => r.isFirst)
      ..push(MaterialPageRoute(builder: (_) => PantallaDetalleCliente(widget.clienteId)));
  }

  /// Los errores del formulario se muestran en una ventana emergente.
  Future<void> _mostrarError(String mensaje) async {
    if (mounted) await alerta(context, titulo: 'No se pudo guardar', mensaje: mensaje, icono: Ic.alert);
  }

  Future<void> _guardar() async {
    final e = context.read<EstadoApp>();
    final leidas = leerFilas([for (final f in _filas) f.leer()]);
    setState(() => _errores = leidas.errores);
    if (!leidas.ok) {
      // Los conceptos con errores ya quedan marcados en el formulario; solo se avisa si no hay ninguno.
      if (_filas.isEmpty) await _mostrarError('Agrega al menos un concepto al movimiento.');
      return;
    }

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

    final activo = contratoActivo(c);
    var sub = activo == null ? 'Sin deuda activa' : 'Deuda ${activo.etiqueta} · desde ${formatoFecha(activo.creadoEn)}';
    if (_objetivo != null) sub = 'Deuda ${_objetivo!.contrato.etiqueta} · movimiento del ${formatoFechaHora(_objetivo!.movimiento.fecha)}';
    if (!c.activo) sub = 'Cliente desactivado';
    final banner = _Banner(nombre: c.nombre, sub: sub, alHistorial: _verDetalle);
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
        for (var i = 0; i < _filas.length; i++) Padding(key: _filas[i].key, padding: const EdgeInsets.only(bottom: 12), child: _tarjetaConcepto(i)),
        Boton.punteado('Agregar concepto',
            icono: Ic.plus,
            alPulsar: () => setState(() => _filas.add(_Fila(FilaMovimiento())))),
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

  Widget _tarjetaConcepto(int i) {
    final f = _filas[i];
    final concepto = conceptos[f.datos.concepto]!;
    final err = i < _errores.length ? _errores[i] : const <String, String>{};

    Widget mosaico(Concepto c) => _Mosaico(
          c,
          seleccionado: f.datos.concepto == c.id,
          alPulsar: () => setState(() {
            f.datos.concepto = c.id;
            // Conceptos de balones: 10 kg seleccionado por defecto si aún no se eligió tipo.
            if (!c.esDinero && f.datos.balon.isEmpty) f.datos.balon = _balonPorDefecto;
          }),
        );
    Widget grupo(bool dinero) => Row(children: [
          for (final (j, c) in conceptos.values.where((c) => c.esDinero == dinero).indexed) ...[
            if (j > 0) const SizedBox(width: 8),
            Expanded(child: mosaico(c)),
          ],
        ]);

    final Widget campos;
    if (concepto.esDinero) {
      campos = Campo(
        etiqueta: 'Importe',
        separacion: 6,
        margen: 12,
        error: err['importe'],
        child: Entrada(
          controller: f.importe,
          prefijo: 'S/',
          pista: '0.00',
          compacto: true,
          error: err['importe'] != null,
          teclado: const TextInputType.numberWithOptions(decimal: true),
          formateadores: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          alCambiar: (_) => setState(() => _errores = const []),
        ),
      );
    } else {
      final tipo = Campo(
        etiqueta: 'Tipo de balón',
        separacion: 6,
        margen: 12,
        error: err['balon'],
        child: Row(children: [
          for (final (j, b) in balones.indexed) ...[
            if (j > 0) const SizedBox(width: 8),
            Expanded(child: _FichaBalon(b.id, seleccionada: f.datos.balon == b.id, alPulsar: () => setState(() => f.datos.balon = b.id))),
          ],
        ]),
      );
      final cantidad = Campo(
        etiqueta: 'Cantidad',
        separacion: 6,
        margen: 12,
        error: err['cantidad'],
        child: _Contador(
          controller: f.cantidad,
          error: err['cantidad'] != null,
          alCambiar: () => setState(() => _errores = const []),
        ),
      );
      campos = LayoutBuilder(
        builder: (context, k) => k.maxWidth >= 540
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: tipo), const SizedBox(width: 14), SizedBox(width: 170, child: cantidad)])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [tipo, cantidad]),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 2),
      decoration: BoxDecoration(color: Colores.superficie, borderRadius: BorderRadius.circular(Radios.lg), border: Border.all(color: Colores.linea)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 34),
          child: Row(children: [
            Container(
              constraints: const BoxConstraints(minWidth: 30),
              height: 24,
              padding: const EdgeInsets.symmetric(horizontal: 7),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: Colores.superficie3, borderRadius: BorderRadius.circular(7)),
              child: Text((i + 1).toString().padLeft(2, '0'), style: const TextStyle(fontSize: 12, height: 1, fontWeight: FontWeight.w500, color: Colores.texto2)),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(concepto.etiqueta)),
            if (_filas.length > 1)
              BotonIcono(Ic.trash,
                  tooltip: 'Eliminar concepto ${i + 1}',
                  pequeno: true,
                  alPulsar: () => setState(() {
                        _filas.removeAt(i);
                        _errores = const [];
                      })),
          ]),
        ),
        const SizedBox(height: 12),
        // Conceptos: efectivo | separador | balones.
        LayoutBuilder(
          builder: (context, k) => k.maxWidth >= 560
              ? IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(child: grupo(true)),
                    const Padding(padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4), child: LineaPunteada(vertical: true)),
                    Expanded(child: grupo(false)),
                  ]),
                )
              : Column(children: [
                  grupo(true),
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 4, vertical: 10), child: LineaPunteada()),
                  grupo(false),
                ]),
        ),
        const SizedBox(height: 14),
        campos,
      ]),
    );
  }
}

/// `.client-banner`: nombre del cliente sobre el degradado violeta y acceso al historial.
class _Banner extends StatelessWidget {
  final String nombre;
  final String sub;
  final VoidCallback alHistorial;
  const _Banner({required this.nombre, required this.sub, required this.alHistorial});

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
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(nombre, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w400, height: 1.25)),
                  const SizedBox(height: 3),
                  Text(sub, style: const TextStyle(fontSize: 12.5, color: Colores.texto2)),
                ]),
              ),
              const SizedBox(width: 10),
              Boton('Historial', icono: Ic.history, tipo: TipoBoton.fantasma, pequeno: true, soloIcono: angosto, alto: angosto ? 40 : null, alPulsar: alHistorial),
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
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _paso(d),
              child: SizedBox(width: 32, height: 32, child: Center(child: Icono(icono, tamano: 16, grosor: 2))),
            ),
          ),
        );
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: Colores.superficie2,
        borderRadius: BorderRadius.circular(Radios.sm),
        border: Border.all(color: error ? Colores.rojo : Colores.linea2),
        boxShadow: error ? const [BoxShadow(color: Colores.rojoSuave, spreadRadius: 3)] : null,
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
            decoration: const InputDecoration(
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
