import 'package:flutter/services.dart';
import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';

/// Registro de movimientos con varios conceptos (dinero y balones).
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
  String? _alerta;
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

  Future<void> _guardar() async {
    final e = context.read<EstadoApp>();
    final leidas = leerFilas([for (final f in _filas) f.leer()]);
    setState(() {
      _errores = leidas.errores;
      _alerta = null;
    });
    if (!leidas.ok) {
      setState(() => _alerta = _filas.isEmpty ? 'Agrega al menos un concepto al movimiento.' : 'Revisa los conceptos marcados.');
      return;
    }

    if (_editando) {
      setState(() => _guardando = true);
      try {
        await e.editarMovimiento(widget.clienteId, widget.movimientoId!, leidas.detalles, _notas.text);
        if (mounted) Navigator.pop(context);
      } on Fallo catch (f) {
        if (mounted) setState(() => _alerta = f.mensaje);
      } finally {
        if (mounted) setState(() => _guardando = false);
      }
      return;
    }

    final chk = e.comprobar(widget.clienteId, leidas.detalles, _notas.text);
    if (!chk.ok) {
      setState(() => _alerta = chk.error);
      return;
    }
    final cliente = e.cliente(widget.clienteId)!;
    final ok = await confirmar(context,
        titulo: '¿Registrar movimiento?',
        mensaje: (chk.abriraDeuda ? 'Se abrirá una nueva deuda para ${cliente.nombre}.' : 'Se registrará en la deuda ${chk.activo!.etiqueta} de ${cliente.nombre}.') +
            (chk.saldara ? ' Todos los saldos quedarán en cero y la deuda se marcará como saldada.' : ''),
        icono: Icons.sticky_note_2_outlined);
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
      if (mounted) setState(() => _alerta = f.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final c = e.cliente(widget.clienteId);
    final titulo = _editando ? 'Modificar movimiento' : 'Nuevo movimiento';
    if (c == null) return Scaffold(appBar: AppBar(title: Text(titulo)), body: const EstadoVacio(icono: Icons.person_off_outlined, titulo: 'Cliente no encontrado'));

    Widget? bloqueo;
    if (!c.activo) {
      bloqueo = const EstadoVacio(
          icono: Icons.power_settings_new, titulo: 'Cliente desactivado', mensaje: 'No se pueden registrar movimientos para clientes desactivados. Puedes reactivarlo desde su detalle.');
    } else if (_editando && _objetivo == null) {
      bloqueo = const EstadoVacio(icono: Icons.block, titulo: 'No se puede modificar', mensaje: 'Solo se puede modificar el último movimiento del cliente.');
    }

    final activo = contratoActivo(c);
    var sub = activo == null ? 'Sin deuda activa' : 'Deuda ${activo.etiqueta} · desde ${formatoFecha(activo.creadoEn)}';
    if (_objetivo != null) sub = 'Deuda ${_objetivo!.contrato.etiqueta} · movimiento del ${formatoFechaHora(_objetivo!.movimiento.fecha)}';

    return Scaffold(
      appBar: AppBar(title: Text(titulo)),
      body: Column(children: [
        const BarraSincronizacion(),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(12, 4, 12, 32), children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(gradient: Colores.heroe, borderRadius: BorderRadius.circular(22)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.nombre, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(sub, style: const TextStyle(color: Colores.texto2, fontSize: 13)),
              ]),
            ),
            if (bloqueo != null)
              bloqueo
            else ...[
              if (_editando)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Row(children: [
                    Icon(Icons.wifi, size: 16, color: Colores.texto2),
                    SizedBox(width: 6),
                    Expanded(child: Text('Modificar un movimiento requiere conexión.', style: TextStyle(color: Colores.texto2, fontSize: 13))),
                  ]),
                ),
              Seccion(titulo),
              for (var i = 0; i < _filas.length; i++) _tarjetaConcepto(i),
              OutlinedButton.icon(
                onPressed: () => setState(() {
                  _filas.add(_Fila(FilaMovimiento()));
                  _alerta = null;
                }),
                icon: const Icon(Icons.add),
                label: const Text('Agregar concepto'),
              ),
              const SizedBox(height: 16),
              TextField(controller: _notas, maxLength: maxNotas, maxLines: 2, decoration: const InputDecoration(labelText: 'Observaciones (opcional)')),
              if (_alerta != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colores.rojoSuave, borderRadius: BorderRadius.circular(13)),
                  child: Row(children: [
                    const Icon(Icons.error_outline, color: Colores.rojo),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_alerta!, style: const TextStyle(color: Colores.rojo))),
                  ]),
                ),
              Row(children: [
                Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar'))),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _guardando ? null : _guardar,
                    icon: _guardando
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colores.acentoTinta))
                        : const Icon(Icons.check),
                    label: Text(_editando ? 'Guardar cambios' : 'Guardar'),
                  ),
                ),
              ]),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _tarjetaConcepto(int i) {
    final f = _filas[i];
    final concepto = conceptos[f.datos.concepto]!;
    final err = i < _errores.length ? _errores[i] : const <String, String>{};

    Widget mosaico(Concepto c) {
      final sel = f.datos.concepto == c.id;
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: () => setState(() {
              f.datos.concepto = c.id;
              if (!c.esDinero && f.datos.balon.isEmpty) f.datos.balon = _balonPorDefecto;
              _alerta = null;
            }),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              decoration: BoxDecoration(
                color: sel ? Colores.acentoSuave : Colores.superficie2,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: sel ? Colores.acento : Colores.linea),
              ),
              child: Column(children: [
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(c.esDinero ? Icons.payments_outlined : Icons.propane_tank_outlined, size: 18, color: sel ? Colores.acento : Colores.texto2),
                  Text(c.esDeuda ? '+' : '−', style: TextStyle(fontWeight: FontWeight.w700, color: c.esDeuda ? Colores.verde : Colores.rojo)),
                ]),
                const SizedBox(height: 4),
                Text(c.etiqueta, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: sel ? Colores.texto : Colores.texto2)),
              ]),
            ),
          ),
        ),
      );
    }

    Widget campos;
    if (concepto.esDinero) {
      campos = TextField(
        controller: f.importe,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
        onChanged: (_) => setState(() => _errores = const []),
        decoration: InputDecoration(labelText: 'Importe', prefixText: 'S/ ', hintText: '0.00', errorText: err['importe']),
      );
    } else {
      final cantidad = int.tryParse(f.cantidad.text) ?? 0;
      void paso(int d) => setState(() {
            f.cantidad.text = '${(cantidad + d).clamp(0, maxCantidadBalones)}';
            _errores = const [];
          });
      campos = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Tipo de balón', style: TextStyle(fontSize: 12, color: Colores.texto2)),
        const SizedBox(height: 6),
        Row(children: [
          for (final b in balones)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: SizedBox(width: double.infinity, child: Text(b.etiqueta, textAlign: TextAlign.center)),
                  selected: f.datos.balon == b.id,
                  showCheckmark: false,
                  selectedColor: Colores.acentoSuave,
                  onSelected: (_) => setState(() => f.datos.balon = b.id),
                ),
              ),
            ),
        ]),
        if (err['balon'] != null) Text(err['balon']!, style: const TextStyle(color: Colores.rojo, fontSize: 12)),
        const SizedBox(height: 10),
        Row(children: [
          const Text('Cantidad', style: TextStyle(color: Colores.texto2)),
          const Spacer(),
          IconButton.filledTonal(onPressed: () => paso(-1), icon: const Icon(Icons.remove), tooltip: 'Restar uno'),
          SizedBox(
            width: 72,
            child: TextField(
              controller: f.cantidad,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
              onChanged: (_) => setState(() => _errores = const []),
              decoration: const InputDecoration(hintText: '0', isDense: true),
            ),
          ),
          IconButton.filledTonal(onPressed: () => paso(1), icon: const Icon(Icons.add), tooltip: 'Sumar uno'),
        ]),
        if (err['cantidad'] != null) Text(err['cantidad']!, style: const TextStyle(color: Colores.rojo, fontSize: 12)),
      ]);
    }

    return Padding(
      key: f.key,
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Text((i + 1).toString().padLeft(2, '0'), style: const TextStyle(color: Colores.apagado, fontWeight: FontWeight.w600)),
              const SizedBox(width: 8),
              Expanded(child: Text(concepto.etiqueta, style: const TextStyle(fontWeight: FontWeight.w600))),
              if (_filas.length > 1)
                IconButton(
                  tooltip: 'Eliminar concepto ${i + 1}',
                  icon: const Icon(Icons.delete_outline, color: Colores.texto2),
                  onPressed: () => setState(() {
                    _filas.removeAt(i);
                    _errores = const [];
                  }),
                ),
            ]),
            const SizedBox(height: 6),
            Row(children: [for (final c in conceptos.values.where((c) => c.esDinero)) mosaico(c)]),
            const Divider(height: 14),
            Row(children: [for (final c in conceptos.values.where((c) => !c.esDinero)) mosaico(c)]),
            const SizedBox(height: 12),
            campos,
          ]),
        ),
      ),
    );
  }
}
