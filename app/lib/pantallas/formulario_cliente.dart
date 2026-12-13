import 'package:flutter/services.dart';
import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'detalle_cliente.dart';
import 'movimiento.dart';

/// Registro (con o sin conexión) y edición (solo con conexión) de clientes, como `js/views/client-form.js`.
class PantallaFormularioCliente extends StatefulWidget {
  final Cliente? cliente;

  /// Cliente nuevo desde una búsqueda sin resultados: lo buscado llega como nombre o como documento.
  final String nombreInicial;
  final String tipoInicial;
  final String numeroInicial;
  const PantallaFormularioCliente({super.key, this.cliente, this.nombreInicial = '', this.tipoInicial = '', this.numeroInicial = ''});

  /// Formulario de un cliente nuevo con lo que se buscó: 8 dígitos → DNI, 11 dígitos → RUC, si no, el nombre.
  factory PantallaFormularioCliente.desdeBusqueda(String consulta, {Key? key}) {
    final q = consulta.trim();
    final digitos = q.replaceAll(RegExp(r'\s+'), '');
    if (RegExp(r'^\d{8}$').hasMatch(digitos)) return PantallaFormularioCliente(key: key, tipoInicial: 'DNI', numeroInicial: digitos);
    if (RegExp(r'^\d{11}$').hasMatch(digitos)) return PantallaFormularioCliente(key: key, tipoInicial: 'RUC', numeroInicial: digitos);
    return PantallaFormularioCliente(key: key, nombreInicial: q.toUpperCase());
  }
  @override
  State<PantallaFormularioCliente> createState() => _PantallaFormularioClienteState();
}

class _Mayusculas extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue anterior, TextEditingValue nuevo) => nuevo.copyWith(text: nuevo.text.toUpperCase());
}

class _PantallaFormularioClienteState extends State<PantallaFormularioCliente> {
  late final _nombre = TextEditingController(text: widget.cliente?.nombre ?? widget.nombreInicial);
  late final _numero = TextEditingController(text: widget.cliente?.numDoc ?? widget.numeroInicial);
  late final _telefono = TextEditingController(text: widget.cliente?.telefono);
  late final _direccion = TextEditingController(text: widget.cliente?.direccion);
  late String _tipo = widget.cliente?.tipoDoc ?? widget.tipoInicial;
  var _errores = <String, String>{};
  var _guardando = false;

  bool get _editando => widget.cliente != null;

  void _limpiarError(String campo) {
    if (_errores.containsKey(campo)) setState(() => _errores = {..._errores}..remove(campo));
  }

  Future<void> _guardar() async {
    final e = context.read<EstadoApp>();
    final datos = DatosCliente(nombre: _nombre.text, tipoDoc: _tipo, numDoc: _numero.text, telefono: _telefono.text, direccion: _direccion.text);
    setState(() {
      _guardando = true;
      _errores = {};
    });
    try {
      if (_editando) {
        await e.editarCliente(widget.cliente!.id, datos);
        if (!mounted) return;
        avisar(context, 'Cliente actualizado');
        Navigator.pop(context);
      } else {
        final id = await e.registrarCliente(datos);
        if (!mounted) return;
        avisar(context, e.enLinea ? 'Cliente registrado' : 'Cliente registrado · se enviará al recuperar la conexión');
        // Tras registrar se abre el formulario de movimientos sobre el detalle del cliente nuevo:
        // al guardar (o cancelar) el movimiento se vuelve a su detalle, no a la lista.
        Navigator.of(context)
          ..pushReplacement(MaterialPageRoute(builder: (_) => PantallaDetalleCliente(id)))
          ..push(MaterialPageRoute(builder: (_) => PantallaMovimiento(clienteId: id)));
      }
    } on Fallo catch (f) {
      if (!mounted) return;
      setState(() => _errores = f.errores);
      if (f.errores.isEmpty) await alerta(context, titulo: f == falloSinConexion ? 'Sin conexión' : 'No se pudo guardar', mensaje: f.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tipo = tipoDocumento(_tipo);
    final c = widget.cliente;

    final telefono = Campo(
      etiqueta: 'Teléfono',
      opcional: true,
      error: _errores['telefono'],
      child: Entrada(
        controller: _telefono,
        icono: Ic.phone,
        pista: '987 654 321',
        teclado: TextInputType.phone,
        maxLargo: 20,
        error: _errores['telefono'] != null,
        alCambiar: (_) => _limpiarError('telefono'),
      ),
    );
    final direccion = Campo(
      etiqueta: 'Dirección',
      opcional: true,
      error: _errores['direccion'],
      child: Entrada(
        controller: _direccion,
        icono: Ic.pin,
        pista: 'Av., Jr., Calle, Mz. Lt.',
        maxLargo: maxDireccion,
        error: _errores['direccion'] != null,
        alCambiar: (_) => _limpiarError('direccion'),
      ),
    );

    return Pantalla(
      titulo: _editando ? 'Editar cliente' : 'Nuevo cliente',
      atras: true,
      estrecho: true,
      hijos: [
        // Botones al principio del formulario.
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(children: [
            Expanded(flex: 10, child: Boton.secundario('Cancelar', alPulsar: () => Navigator.pop(context))),
            const SizedBox(width: 10),
            Expanded(
              flex: 14,
              child: Boton(_editando ? 'Guardar cambios' : 'Registrar cliente', icono: Ic.check, cargando: _guardando, alPulsar: _guardar),
            ),
          ]),
        ),
        if (_errores['general'] != null) Padding(padding: const EdgeInsets.only(bottom: 14), child: ErrorCampo(_errores['general']!)),
        Tarjeta(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // `.form-intro` con el resplandor decorativo detrás.
            Stack(clipBehavior: Clip.none, children: [
              const Positioned(right: -108, top: -128, child: AnilloDeco()),
              Padding(
                padding: const EdgeInsets.only(bottom: 22),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_editando ? 'Editar datos' : 'Datos del cliente', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w400, height: 1.3)),
                  const SizedBox(height: 2),
                  Text(c != null ? 'Registrado el ${formatoFecha(c.creadoEn)}' : 'Solo el nombre es obligatorio.',
                      style: TextStyle(fontSize: 13, color: Colores.apagado)),
                ]),
              ),
            ]),
            if (_editando) ...[const Pista(Ic.cloudUp, 'Modificar un cliente requiere conexión.'), const SizedBox(height: 16)],
            Campo(
              etiqueta: 'Nombre',
              error: _errores['nombre'],
              child: Entrada(
                controller: _nombre,
                pista: 'Nombre o razón social',
                maxLargo: 80,
                mayusculas: true,
                autocorregir: false,
                formateadores: [_Mayusculas()],
                error: _errores['nombre'] != null,
                alCambiar: (_) => _limpiarError('nombre'),
              ),
            ),
            Campo(
              etiqueta: 'Tipo de documento',
              opcional: true,
              error: _errores['tipo_doc'],
              child: DropdownButtonFormField<String>(
                initialValue: _tipo,
                isExpanded: true,
                dropdownColor: Colores.superficie2,
                borderRadius: BorderRadius.circular(Radios.sm),
                icon: Icono(Ic.chevronDown, tamano: 18, color: Colores.apagado),
                style: TextStyle(fontSize: 15, height: 1.3, color: Colores.texto),
                decoration: InputDecoration(
                  enabledBorder: _errores['tipo_doc'] != null
                      ? OutlineInputBorder(borderRadius: BorderRadius.circular(Radios.sm), borderSide: BorderSide(color: Colores.rojo))
                      : null,
                ),
                items: [
                  // El documento es opcional: «Sin documento» deja el tipo vacío.
                  DropdownMenuItem(value: '', child: Text('Sin documento', style: TextStyle(color: Colores.apagado))),
                  for (final t in tiposDocumento) DropdownMenuItem(value: t.id, child: Text(t.etiqueta)),
                ],
                onChanged: (v) => setState(() {
                  _tipo = v ?? '';
                  if (_tipo.isEmpty) _numero.clear();
                  _errores = {..._errores}
                    ..remove('tipo_doc')
                    ..remove('num_doc');
                }),
              ),
            ),
            Campo(
              etiqueta: 'Número de documento',
              opcional: true,
              error: _errores['num_doc'],
              child: Entrada(
                controller: _numero,
                habilitado: _tipo.isNotEmpty,
                pista: tipo?.pista ?? 'Elige primero el tipo de documento',
                maxLargo: 12,
                mayusculas: true,
                autocorregir: false,
                teclado: (tipo?.numerico ?? false) ? TextInputType.number : TextInputType.text,
                error: _errores['num_doc'] != null,
                alCambiar: (_) => _limpiarError('num_doc'),
              ),
            ),
            LayoutBuilder(
              builder: (context, k) => k.maxWidth >= 560
                  ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(flex: 10, child: telefono),
                      const SizedBox(width: 14),
                      Expanded(flex: 14, child: direccion),
                    ])
                  : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [telefono, direccion]),
            ),
          ]),
        ),
      ],
    );
  }
}
