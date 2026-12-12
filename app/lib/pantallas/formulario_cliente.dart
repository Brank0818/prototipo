import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'movimiento.dart';

/// Registro (con o sin conexión) y edición (solo con conexión) de clientes.
class PantallaFormularioCliente extends StatefulWidget {
  final Cliente? cliente;
  const PantallaFormularioCliente({super.key, this.cliente});
  @override
  State<PantallaFormularioCliente> createState() => _PantallaFormularioClienteState();
}

class _PantallaFormularioClienteState extends State<PantallaFormularioCliente> {
  late final _nombre = TextEditingController(text: widget.cliente?.nombre);
  late final _numero = TextEditingController(text: widget.cliente?.numDoc);
  late final _telefono = TextEditingController(text: widget.cliente?.telefono);
  late final _direccion = TextEditingController(text: widget.cliente?.direccion);
  late String _tipo = widget.cliente?.tipoDoc ?? '';
  var _errores = <String, String>{};
  var _guardando = false;

  bool get _editando => widget.cliente != null;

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
        // Igual que el prototipo: tras registrar se abre el formulario de movimientos.
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => PantallaMovimiento(clienteId: id)));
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
    return Scaffold(
      appBar: AppBar(title: Text(_editando ? 'Editar cliente' : 'Nuevo cliente')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (_editando)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Row(children: [
              Icon(Icons.wifi, size: 16, color: Colores.texto2),
              SizedBox(width: 6),
              Expanded(child: Text('Modificar un cliente requiere conexión.', style: TextStyle(color: Colores.texto2, fontSize: 13))),
            ]),
          ),
        TextField(
          controller: _nombre,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(labelText: 'Nombre o razón social', errorText: _errores['nombre']),
        ),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 140,
            child: DropdownButtonFormField<String>(
              initialValue: _tipo,
              decoration: InputDecoration(labelText: 'Documento', errorText: _errores['tipo_doc']),
              items: [
                const DropdownMenuItem(value: '', child: Text('Ninguno')),
                for (final t in tiposDocumento) DropdownMenuItem(value: t.id, child: Text(t.etiqueta)),
              ],
              onChanged: (v) => setState(() {
                _tipo = v ?? '';
                if (_tipo.isEmpty) _numero.clear();
              }),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _numero,
              enabled: _tipo.isNotEmpty,
              keyboardType: (tipo?.numerico ?? false) ? TextInputType.number : TextInputType.text,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(labelText: 'Número', helperText: tipo?.pista, errorText: _errores['num_doc']),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        TextField(
          controller: _telefono,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(labelText: 'Teléfono (opcional)', errorText: _errores['telefono']),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _direccion,
          maxLength: maxDireccion,
          decoration: InputDecoration(labelText: 'Dirección (opcional)', errorText: _errores['direccion']),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _guardando ? null : _guardar,
          icon: _guardando
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colores.acentoTinta))
              : const Icon(Icons.check),
          label: Text(_editando ? 'Guardar cambios' : 'Registrar cliente'),
        ),
      ]),
    );
  }
}
