import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'formulario_cliente.dart';
import 'movimiento.dart';

/// Detalle, como `js/views/detail.js`: resumen compacto de la deuda actual y deudas en
/// acordeones con su historial (tocar el nombre del cliente abre sus datos). Llamar (si tiene
/// teléfono), Ver datos, Editar, Desactivar (solo administradores) o Reactivar y
/// (solo administradores, cliente desactivado) Eliminar están en el menú kebab.
/// Cada movimiento ya enviado tiene, con el cliente activo, su propio menú kebab a la derecha
/// con Editar y Eliminar (requieren conexión).
/// Tocar o mantener pulsado un movimiento muestra lo que se debía justo después de él.
/// Un administrador elimina una deuda saldada manteniendo pulsada su cabecera.
class PantallaDetalleCliente extends StatelessWidget {
  final String clienteId;
  const PantallaDetalleCliente(this.clienteId, {super.key});

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final c = e.cliente(clienteId);
    if (c == null) {
      return Pantalla(
        titulo: 'No encontrado',
        atras: true,
        navegacion: 'clientes',
        hijos: [
          EstadoVacio(
            icono: Ic.alert,
            titulo: 'Página no encontrada',
            mensaje: 'El cliente o la página que buscas no existe.',
            accion: Boton('Ir a clientes', alPulsar: () => Navigator.maybePop(context)),
          ),
        ],
      );
    }
    final contratos = [...c.contratos]..sort((a, b) => b.creadoEn.compareTo(a.creadoEn));
    final abierto = (contratoActivo(c) ?? (contratos.isEmpty ? null : contratos.first))?.id;

    return Pantalla(
      titulo: 'Detalle del cliente',
      atras: true,
      navegacion: 'clientes',
      estrecho: true,
      alRefrescar: e.sincronizar,
      menuTitulo: 'Cliente',
      menu: [
        if (c.telefono.isNotEmpty) OpcionMenu('Llamar', Ic.phone, () => llamar(context, c.telefono)),
        OpcionMenu('Ver datos', Ic.idcard, () => mostrarDialogo<void>(context, (_) => _DialogoDatos(c))),
        OpcionMenu('Editar', Ic.pencil, () => Navigator.push(context, MaterialPageRoute(builder: (_) => PantallaFormularioCliente(cliente: c)))),
        // Desactivar, solo administradores (el servidor también lo exige); reactivar, cualquiera.
        if (!c.activo || e.esAdmin) OpcionMenu(c.activo ? 'Desactivar' : 'Reactivar', Ic.power, () => _cambiarEstado(context, e, c)),
        if (e.esAdmin && !c.activo) OpcionMenu('Eliminar', Ic.trash, () => _eliminar(context, e, c)),
      ],
      hijos: [
        _Resumen(c, sinEnviar: c.pendiente || e.enColaDe(c.id).isNotEmpty, alPulsar: () => mostrarDialogo<void>(context, (_) => _DialogoDatos(c))),
        const SizedBox(height: 22),
        Seccion('Deudas', extra: contratos.isEmpty ? null : Contador(contratos.length)),
        if (contratos.isEmpty) const EstadoVacio(icono: Ic.file, titulo: 'Sin deudas'),
        for (final (i, k) in contratos.indexed) ...[
          if (i > 0) const SizedBox(height: 10),
          _Deuda(k, key: ValueKey(k.id), abierta: k.id == abierto, clienteActivo: c.activo, clienteId: c.id),
        ],
      ],
    );
  }

  /// Pide escribir el nombre del cliente antes de eliminarlo (requiere conexión).
  Future<void> _eliminar(BuildContext context, EstadoApp e, Cliente c) async {
    final nombre = await mostrarDialogo<String>(context, (_) => _DialogoEliminar(c));
    if (nombre == null || !context.mounted) return;
    final hecho = await intentar(context, () async {
      await e.eliminarCliente(c.id, nombre);
      return true;
    }, tituloError: 'No se pudo eliminar');
    if (hecho != true || !context.mounted) return;
    avisar(context, 'Cliente eliminado');
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Future<void> _cambiarEstado(BuildContext context, EstadoApp e, Cliente c) async {
    final desactivar = c.activo;
    final ok = await confirmar(context,
        titulo: desactivar ? '¿Desactivar cliente?' : '¿Reactivar cliente?',
        mensaje: desactivar
            ? 'El cliente no se elimina: se conservan sus deudas y movimientos, pero no podrá registrar nuevas operaciones. Requiere conexión.'
            : 'El cliente podrá volver a registrar movimientos. Requiere conexión.',
        aceptar: desactivar ? 'Desactivar' : 'Reactivar',
        icono: Ic.power);
    if (!ok || !context.mounted) return;
    final hecho = await intentar(context, () async {
      await e.cambiarEstadoCliente(c.id, desactivar ? estadoInactivo : estadoActivo);
      return true;
    }, tituloError: desactivar ? 'No se pudo desactivar' : 'No se pudo reactivar');
    if (hecho == true && context.mounted) avisar(context, desactivar ? 'Cliente desactivado' : 'Cliente reactivado');
  }
}

/// `.debt-summary`: nombre, estado, franja de saldos y botón de nuevo movimiento.
/// Solo al tocar el nombre se abren los datos del cliente ([alPulsar]).
class _Resumen extends StatelessWidget {
  final Cliente c;
  final bool sinEnviar;
  final VoidCallback alPulsar;
  const _Resumen(this.c, {required this.sinEnviar, required this.alPulsar});

  @override
  Widget build(BuildContext context) {
    final s = situacion(c);
    final b = s.saldo;
    final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radios.xl), side: BorderSide(color: Colores.linea));
    return Material(
      color: Colores.superficie,
      shape: forma,
      child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            LayoutBuilder(
              builder: (context, k) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Semantics(
                      button: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(Radios.sm),
                        onTap: alPulsar,
                        child: Text(c.nombre, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w400, height: 1.2)),
                      ),
                    ),
                  ]),
                ),
                SizedBox(width: 12),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: k.maxWidth * 0.5),
                  child: Wrap(spacing: 8, runSpacing: 6, alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    if (sinEnviar) const PuntoPendiente(),
                    if (!c.activo)
                      Etiqueta.apagada('Inactivo')
                    else if (s.conDeuda)
                      Etiqueta.oscura('Con deuda')
                    else
                      const Etiqueta.apagada('Sin deuda'),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            // `.balance-strip`: el dinero en una franja degradada y los balones en fichas bajas.
            FondoHeroe(
              suave: true,
              radio: Radios.md,
              borde: s.conDeuda ? const Color(0x2EB6A8FF) : Colores.linea,
              relleno: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(formatoSoles(b.dinero), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w300, height: 1.1, letterSpacing: -0.6)),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(children: [
              for (final (i, bal) in balones.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: _FichaSaldo(bal.etiqueta, b.balones[bal.id]!)),
              ],
            ]),
            const SizedBox(height: 12),
            if (!c.activo)
              const Pista(Ic.power, 'Cliente desactivado: reactívalo desde el menú para registrar movimientos.')
            else
              Boton('Nuevo movimiento',
                  icono: Ic.plus,
                  bloque: true,
                  alto: 42,
                  alPulsar: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PantallaMovimiento(clienteId: c.id)))),
          ]),
      ),
    );
  }
}

/// `.strip-item`: tipo de balón a la izquierda, cantidad a la derecha.
class _FichaSaldo extends StatelessWidget {
  final String etiqueta;
  final int cantidad;
  const _FichaSaldo(this.etiqueta, this.cantidad);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: Colores.superficie2, borderRadius: BorderRadius.circular(Radios.sm), border: Border.all(color: Colores.linea)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text(etiqueta, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Colores.apagado))),
          const SizedBox(width: 6),
          Text('$cantidad', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w300, height: 1.1, color: cantidad == 0 ? Colores.apagado : Colores.texto)),
        ]),
      );
}

/// `.contract`: deuda en acordeón con su historial de movimientos.
class _Deuda extends StatefulWidget {
  final Contrato k;
  final bool abierta;
  final bool clienteActivo;
  final String clienteId;
  const _Deuda(this.k, {super.key, required this.abierta, required this.clienteActivo, required this.clienteId});
  @override
  State<_Deuda> createState() => _DeudaState();
}

class _DeudaState extends State<_Deuda> {
  late var _abierta = widget.abierta;
  Offset? _punto;

  /// Menú de la deuda saldada junto a la pulsación; eliminar pide confirmación (requiere conexión).
  Future<void> _opciones(Offset punto) async {
    final e = context.read<EstadoApp>();
    final k = widget.k;
    final pantalla = MediaQuery.sizeOf(context);
    final eliminar = await showMenu<bool>(
      context: context,
      position: RelativeRect.fromLTRB(punto.dx, punto.dy, pantalla.width - punto.dx, pantalla.height - punto.dy),
      constraints: const BoxConstraints.tightFor(width: 220),
      items: [
        PopupMenuItem<bool>(
          value: true,
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            Icono(Ic.trash, tamano: 18, color: Colores.rojo),
            const SizedBox(width: 12),
            Flexible(child: Text('Eliminar deuda', style: TextStyle(fontSize: 14, color: Colores.rojo))),
          ]),
        ),
      ],
    );
    if (eliminar != true || !mounted) return;
    final ok = await confirmar(context,
        titulo: '¿Eliminar deuda saldada?',
        mensaje: 'Se borrarán esta deuda y ${plural(k.movimientos.length, 'movimiento', 'movimientos')} de su historial. '
            'Quedará constancia en la auditoría. No se puede deshacer y requiere conexión.',
        aceptar: 'Eliminar',
        icono: Ic.trash);
    if (!ok || !mounted) return;
    final hecho = await intentar(context, () async {
      await e.eliminarContrato(widget.clienteId, k.id);
      return true;
    }, tituloError: 'No se pudo eliminar');
    if (hecho == true && mounted) avisar(context, 'Deuda eliminada');
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.k;
    final movimientos = [...k.movimientos]..sort((a, b) => b.fecha.compareTo(a.fecha));
    final fechas = ['Inicio ${formatoFechaHora(k.creadoEn)}', if (!k.activo && k.canceladoEn != null) 'Saldada ${formatoFechaHora(k.canceladoEn!)}'];
    final estiloEdad = TextStyle(fontSize: 12.5, color: Colores.apagado);
    final eliminable = !k.activo && context.select<EstadoApp, bool>((e) => e.esAdmin);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colores.superficie,
        borderRadius: BorderRadius.circular(Radios.lg),
        border: Border.all(color: _abierta ? Colores.linea2 : Colores.linea),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          button: true,
          expanded: _abierta,
          child: Material(
            color: _abierta ? Colores.superficie2 : Colors.transparent,
            child: InkWell(
              onTap: () => setState(() => _abierta = !_abierta),
              // onTapDown llega antes que la pulsación larga: guarda dónde abrir el menú.
              onTapDown: eliminable ? (d) => _punto = d.globalPosition : null,
              onLongPress: eliminable ? () => _opciones(_punto ?? Offset.zero) : null,
              child: Container(
                constraints: const BoxConstraints(minHeight: 56),
                padding: const EdgeInsets.fromLTRB(18, 8, 10, 8),
                decoration: BoxDecoration(border: _abierta ? Border(bottom: BorderSide(color: Colores.linea)) : null),
                child: Row(children: [
                  Expanded(
                    child: Row(children: [
                      Icono(Ic.clock, tamano: 14, color: Colores.apagado),
                      const SizedBox(width: 5),
                      Flexible(
                        child: k.activo
                            ? Antiguedad(ultimaFechaMovimiento(k), estilo: estiloEdad)
                            : Text(duracion(k.creadoEn, k.canceladoEn ?? k.creadoEn), style: estiloEdad, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ]),
                  ),
                  SizedBox(width: 10),
                  k.activo ? Etiqueta.oscura('Activa') : const Etiqueta.apagada('Saldada'),
                  const SizedBox(width: 10),
                  AnimatedRotation(
                    turns: _abierta ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: SizedBox(width: 30, height: 30, child: Center(child: Icono(Ic.chevronDown, tamano: 18, color: Colores.texto2))),
                  ),
                ]),
              ),
            ),
          ),
        ),
        if (_abierta)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 4),
                child: Row(children: [
                  Expanded(child: Text(fechas.join(' · '), style: TextStyle(fontSize: 12, color: Colores.apagado))),
                  if (k.pendiente) ...[const SizedBox(width: 8), const PuntoPendiente()],
                ]),
              ),
              if (movimientos.isEmpty)
                const EstadoVacio(icono: Ic.history, titulo: 'Sin movimientos')
              else
                ListaPunteada([for (final m in movimientos) _Movimiento(m, contrato: k, editable: widget.clienteActivo, clienteId: widget.clienteId)]),
            ]),
          ),
      ]),
    );
  }
}

/// `.mov`: fecha, responsable, conceptos y observaciones; con [editable] (cliente activo) y ya
/// enviado, un menú kebab a la derecha para editarlo o eliminarlo.
class _Movimiento extends StatelessWidget {
  final Movimiento m;
  final Contrato contrato;
  final bool editable;
  final String clienteId;
  const _Movimiento(this.m, {required this.contrato, required this.editable, required this.clienteId});

  /// Popover con el saldo de la deuda justo después de este movimiento.
  void _verSaldo(BuildContext context, Offset punto) {
    final s = saldoHasta(contrato, m.id);
    mostrarPopover(
      context,
      punto,
      Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('Saldo', style: TextStyle(fontSize: 11.5, color: Colores.apagado)),
        const SizedBox(height: 2),
        Text(formatoSoles(s.dinero), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w300, height: 1.15)),
        if (s.hayBalones) ...[const SizedBox(height: 10), FichasBalones(s)],
      ]),
    );
  }

  void _editar(BuildContext context) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => PantallaMovimiento(clienteId: clienteId, movimientoId: m.id)));

  /// Pide confirmación y elimina el movimiento (requiere conexión).
  Future<void> _eliminar(BuildContext context) async {
    final e = context.read<EstadoApp>();
    final unico = contrato.movimientos.length == 1;
    final ok = await confirmar(context,
        titulo: '¿Eliminar movimiento?',
        mensaje: 'Se borrará el movimiento del ${formatoFechaHora(m.fecha)} (${describirDetalles(m.detalles)}) y se recalcularán los saldos'
            '${unico ? '; es el único de su deuda, así que la deuda también se eliminará' : ''}. '
            'Quedará constancia en la auditoría. No se puede deshacer y requiere conexión.',
        aceptar: 'Eliminar',
        icono: Ic.trash);
    if (!ok || !context.mounted) return;
    // Al eliminarlo, este movimiento (y quizá su deuda) sale de la lista: el aviso va con el contexto del navegador.
    final pantalla = Navigator.of(context).context;
    final r = await intentar(context, () => e.eliminarMovimiento(clienteId, m.id), tituloError: 'No se pudo eliminar');
    if (r == null || !pantalla.mounted) return;
    final (reabierta, saldada, deudaEliminada) = r;
    avisar(pantalla, 'Movimiento eliminado${deudaEliminada ? ' · deuda eliminada' : reabierta ? ' · deuda reabierta' : saldada ? ' · deuda saldada' : ''}');
  }

  @override
  Widget build(BuildContext context) {
    final editar = editable && !m.pendiente;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (d) => _verSaldo(context, d.globalPosition),
      onLongPressStart: (d) => _verSaldo(context, d.globalPosition),
      child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // A la izquierda, fecha y responsable (pasan a dos líneas si no caben) y los conceptos, que
        // terminan donde empieza el menú kebab, siempre a la derecha.
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 4,
                children: [
                  Text(formatoFechaHora(m.fecha), style: const TextStyle(fontSize: 13.5)),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Icono(Ic.user, tamano: 14, color: Colores.apagado),
                    const SizedBox(width: 6),
                    Flexible(child: Text(m.responsable, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Colores.apagado))),
                    if (m.pendiente) ...[const SizedBox(width: 6), Icono(Ic.cloudUp, tamano: 15, color: Colores.ambar)],
                  ]),
                ],
              ),
              const SizedBox(height: 10),
              for (final (i, d) in m.detalles.indexed) ...[
                if (i > 0) const SizedBox(height: 8),
                FilaConcepto(d),
              ],
            ]),
          ),
          if (editar) ...[
            const SizedBox(width: 4),
            // Subido para que su centro quede a la altura de la fecha.
            Transform.translate(
              offset: const Offset(0, -8),
              child: MenuKebab(pequeno: true, opciones: [
                OpcionMenu('Editar', Ic.pencil, () => _editar(context)),
                OpcionMenu('Eliminar', Ic.trash, () => _eliminar(context), peligro: true, lineaAntes: true),
              ]),
            ),
          ],
        ]),
        if (m.notas.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: Colores.superficie2, borderRadius: BorderRadius.circular(Radios.sm)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: EdgeInsets.only(top: 2), child: Icono(Ic.note, tamano: 15, color: Colores.texto2)),
              const SizedBox(width: 8),
              Expanded(child: Text(m.notas, style: TextStyle(fontSize: 13, color: Colores.texto2))),
            ]),
          ),
      ]),
      ),
    );
  }
}

/// Abre el marcador del teléfono con el número del cliente (la llamada la confirma la persona).
Future<void> llamar(BuildContext context, String telefono) async {
  final numero = telefono.replaceAll(RegExp(r'[^\d+]'), '');
  final ok = await launchUrl(Uri(scheme: 'tel', path: numero)).catchError((_) => false);
  if (!ok && context.mounted) {
    await alerta(context, titulo: 'No se pudo llamar', mensaje: 'Este celular no tiene una app para llamar al $telefono.', icono: Ic.phone);
  }
}

/// Datos del cliente (`.info-list` en un modal). Tocar el teléfono llama al cliente.
class _DialogoDatos extends StatelessWidget {
  final Cliente c;
  const _DialogoDatos(this.c);

  @override
  Widget build(BuildContext context) {
    final filas = [
      (Ic.idcard, 'Documento', c.documento.isEmpty ? 'Sin documento' : c.documento),
      (Ic.phone, 'Teléfono', c.telefono.isEmpty ? 'Sin teléfono' : c.telefono),
      (Ic.pin, 'Dirección', c.direccion.isEmpty ? 'Sin dirección' : c.direccion),
      (Ic.clock, 'Cliente desde', formatoFecha(c.creadoEn)),
      (Ic.power, 'Estado', c.activo ? 'Activo' : 'Inactivo'),
    ];
    final angosto = MediaQuery.sizeOf(context).width <= 380;
    return Modal(
      icono: Ic.idcard,
      titulo: c.nombre,
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, (icono, etiqueta, valor)) in filas.indexed)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: icono == Ic.phone && c.telefono.isNotEmpty ? () => llamar(context, c.telefono) : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 10),
              decoration: BoxDecoration(border: i < filas.length - 1 ? Border(bottom: BorderSide(color: Colores.linea)) : null),
              child: Row(children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: Colores.superficie2, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colores.linea2)),
                  child: Center(child: Icono(icono, tamano: 17, color: Colores.acento)),
                ),
                const SizedBox(width: 10),
                if (!angosto) ...[
                  SizedBox(width: 100, child: Text(etiqueta, style: TextStyle(fontSize: 12.5, color: Colores.apagado))),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(valor,
                      style: TextStyle(fontSize: 13.5, color: icono == Ic.phone && c.telefono.isNotEmpty ? Colores.acento2 : Colores.texto)),
                ),
              ]),
            ),
          ),
      ]),
      acciones: [
        if (c.telefono.isNotEmpty) Boton.secundario('Llamar', icono: Ic.phone, alPulsar: () => llamar(context, c.telefono)),
        Boton('Cerrar', alPulsar: () => Navigator.pop(context)),
      ],
    );
  }
}

/// Confirmación para eliminar: hay que escribir el nombre del cliente.
class _DialogoEliminar extends StatefulWidget {
  final Cliente c;
  const _DialogoEliminar(this.c);
  @override
  State<_DialogoEliminar> createState() => _DialogoEliminarState();
}

class _DialogoEliminarState extends State<_DialogoEliminar> {
  final _nombre = TextEditingController();

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final coincide = nombreConfirmado(c, _nombre.text);
    final movimientos = c.contratos.fold(0, (n, k) => n + k.movimientos.length);
    return Modal(
      icono: Ic.trash,
      titulo: '¿Eliminar cliente?',
      cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          'Se borrarán ${c.nombre} y su historial (${plural(c.contratos.length, 'deuda', 'deudas')}, '
          '${plural(movimientos, 'movimiento', 'movimientos')}). No se puede deshacer. Requiere conexión.',
          style: TextStyle(fontSize: 13.5, height: 1.45, color: Colores.texto2),
        ),
        const SizedBox(height: 14),
        Text.rich(
          TextSpan(children: [
            const TextSpan(text: 'Para confirmar, escribe '),
            TextSpan(text: c.nombre, style: TextStyle(fontWeight: FontWeight.w500, color: Colores.texto)),
          ]),
          style: TextStyle(fontSize: 12.5, color: Colores.apagado),
        ),
        const SizedBox(height: 8),
        Entrada(
          controller: _nombre,
          pista: 'Nombre del cliente',
          mayusculas: true,
          autocorregir: false,
          compacto: true,
          alCambiar: (_) => setState(() {}),
        ),
      ]),
      acciones: [
        Boton.secundario('Cancelar', alPulsar: () => Navigator.pop(context)),
        Boton('Eliminar', icono: Ic.trash, alPulsar: coincide ? () => Navigator.pop(context, _nombre.text) : null),
      ],
    );
  }
}
