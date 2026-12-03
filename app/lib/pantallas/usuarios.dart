import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';

/// Gestión de usuarios y sesiones (solo administradores, con conexión).
class PantallaUsuarios extends StatefulWidget {
  const PantallaUsuarios({super.key});
  @override
  State<PantallaUsuarios> createState() => _PantallaUsuariosState();
}

class _PantallaUsuariosState extends State<PantallaUsuarios> {
  List<Map<String, dynamic>>? _usuarios;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final r = await context.read<EstadoApp>().enLineaObligatorio((api) => api.get('/usuarios'));
      setState(() {
        _usuarios = [for (final u in r['usuarios'] as List) (u as Map).cast<String, dynamic>()];
        _error = null;
      });
    } on Fallo catch (f) {
      setState(() => _error = f.mensaje);
    }
  }

  Future<void> _editar([Map<String, dynamic>? u]) async {
    final cambio = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FormularioUsuario(usuario: u),
    );
    if (cambio == true) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final yo = context.watch<EstadoApp>().usuario;
    final lista = _usuarios;
    return Scaffold(
      appBar: AppBar(title: const Text('Usuarios')),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _editar(), icon: const Icon(Icons.person_add_alt), label: const Text('Nuevo usuario')),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 4, 12, 96), children: [
          if (_error != null)
            EstadoVacio(icono: Icons.cloud_off_outlined, titulo: 'No se pudo cargar', mensaje: _error!, accion: OutlinedButton(onPressed: _cargar, child: const Text('Reintentar')))
          else if (lista == null)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else
            for (final u in lista)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  onTap: () => _editar(u),
                  leading: CircleAvatar(
                    backgroundColor: u['activo'] == true ? Colores.acentoSuave : Colores.superficie3,
                    child: Icon(u['rol'] == rolAdmin ? Icons.admin_panel_settings_outlined : Icons.person_outline,
                        color: u['activo'] == true ? Colores.acento : Colores.apagado),
                  ),
                  title: Text('${u['nombre']}${u['id'] == yo?.id ? ' (tú)' : ''}'),
                  subtitle: Text(
                    '@${u['usuario']} · ${u['rol'] == rolAdmin ? 'Administrador' : 'Trabajador'}\n'
                    '${plural(u['sesiones_abiertas'] as int, 'sesión abierta', 'sesiones abiertas')}'
                    '${u['ultimo_uso'] == null ? '' : ' · último uso ${formatoFechaHora(DateTime.parse(u['ultimo_uso'] as String))}'}',
                    style: const TextStyle(color: Colores.texto2),
                  ),
                  isThreeLine: true,
                  trailing: u['activo'] == true ? null : const Etiqueta('Inactivo'),
                ),
              ),
        ]),
      ),
    );
  }
}

class _FormularioUsuario extends StatefulWidget {
  final Map<String, dynamic>? usuario;
  const _FormularioUsuario({this.usuario});
  @override
  State<_FormularioUsuario> createState() => _FormularioUsuarioState();
}

class _FormularioUsuarioState extends State<_FormularioUsuario> {
  late final _usuario = TextEditingController(text: widget.usuario?['usuario'] as String?);
  late final _nombre = TextEditingController(text: widget.usuario?['nombre'] as String?);
  final _clave = TextEditingController();
  late String _rol = widget.usuario?['rol'] as String? ?? rolTrabajador;
  late bool _activo = widget.usuario?['activo'] as bool? ?? true;
  var _errores = <String, String>{};
  var _guardando = false;

  bool get _nuevo => widget.usuario == null;

  Future<void> _guardar({bool cerrarSesiones = false}) async {
    final e = context.read<EstadoApp>();
    setState(() {
      _guardando = true;
      _errores = {};
    });
    try {
      if (_nuevo) {
        await e.enLineaObligatorio((api) => api.post('/usuarios', {'usuario': _usuario.text, 'nombre': _nombre.text, 'rol': _rol, 'clave': _clave.text}));
      } else {
        await e.enLineaObligatorio((api) => api.put('/usuarios/${widget.usuario!['id']}', {
              'nombre': _nombre.text,
              'rol': _rol,
              'activo': _activo,
              if (_clave.text.isNotEmpty) 'clave': _clave.text,
              if (cerrarSesiones) 'cerrar_sesiones': true,
            }));
      }
      if (!mounted) return;
      Navigator.pop(context, true);
      avisar(context, _nuevo ? 'Usuario creado' : (cerrarSesiones ? 'Sesiones cerradas' : 'Usuario actualizado'));
    } on Fallo catch (f) {
      setState(() => _errores = f.errores.isEmpty ? {'general': f.mensaje} : f.errores);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(_nuevo ? 'Nuevo usuario' : 'Editar usuario', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          const SizedBox(height: 16),
          TextField(
            controller: _usuario,
            enabled: _nuevo,
            autocorrect: false,
            decoration: InputDecoration(labelText: 'Usuario', helperText: _nuevo ? 'Minúsculas, números, punto o guion' : null, errorText: _errores['usuario']),
          ),
          const SizedBox(height: 12),
          TextField(controller: _nombre, decoration: InputDecoration(labelText: 'Nombre completo', errorText: _errores['nombre'])),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: rolTrabajador, label: Text('Trabajador'), icon: Icon(Icons.person_outline)),
              ButtonSegment(value: rolAdmin, label: Text('Administrador'), icon: Icon(Icons.admin_panel_settings_outlined)),
            ],
            selected: {_rol},
            onSelectionChanged: (s) => setState(() => _rol = s.first),
          ),
          const SizedBox(height: 4),
          Text(_rol == rolAdmin ? 'Ve la auditoría, gestiona usuarios y revisa operaciones rechazadas.' : 'Registra clientes y movimientos; no ve la auditoría.',
              style: const TextStyle(color: Colores.texto2, fontSize: 12)),
          const SizedBox(height: 12),
          TextField(
            controller: _clave,
            obscureText: true,
            decoration: InputDecoration(labelText: _nuevo ? 'Contraseña' : 'Nueva contraseña (opcional)', errorText: _errores['clave']),
          ),
          if (!_nuevo)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Usuario activo'),
              subtitle: const Text('Al desactivarlo se cierran sus sesiones.', style: TextStyle(color: Colores.texto2)),
              value: _activo,
              onChanged: (v) => setState(() => _activo = v),
            ),
          if (_errores['general'] != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_errores['general']!, style: const TextStyle(color: Colores.rojo))),
          const SizedBox(height: 12),
          FilledButton(onPressed: _guardando ? null : _guardar, child: Text(_nuevo ? 'Crear usuario' : 'Guardar')),
          if (!_nuevo) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _guardando ? null : () => _guardar(cerrarSesiones: true),
              icon: const Icon(Icons.logout),
              label: const Text('Cerrar todas sus sesiones'),
            ),
          ],
        ]),
      ),
    );
  }
}
