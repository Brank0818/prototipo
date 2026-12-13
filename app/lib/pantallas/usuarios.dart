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
      if (!mounted) return;
      setState(() {
        _usuarios = [for (final u in r['usuarios'] as List) (u as Map).cast<String, dynamic>()];
        _error = null;
      });
    } on Fallo catch (f) {
      if (mounted) setState(() => _error = f.mensaje);
    }
  }

  Future<void> _editar([Map<String, dynamic>? u]) async {
    final cambio = await mostrarDialogo<bool>(context, (_) => _FormularioUsuario(usuario: u));
    if (cambio == true) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final yo = context.watch<EstadoApp>().usuario;
    final lista = _usuarios;
    return Pantalla(
      titulo: 'Usuarios',
      atras: true,
      estrecho: true,
      alRefrescar: _cargar,
      fab: BotonFlotante(tooltip: 'Nuevo usuario', alPulsar: () => _editar()),
      hijos: [
        if (_error != null)
          EstadoVacio(icono: Ic.cloudOff, titulo: 'No se pudo cargar', mensaje: _error!, accion: Boton.secundario('Reintentar', icono: Ic.refresh, alPulsar: _cargar))
        else if (lista == null)
          const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
        else ...[
          Seccion('Usuarios', extra: Contador(lista.length)),
          for (final u in lista) _FilaUsuario(u, esYo: u['id'] == yo?.id, alPulsar: () => _editar(u)),
        ],
      ],
    );
  }
}

class _FilaUsuario extends StatelessWidget {
  final Map<String, dynamic> u;
  final bool esYo;
  final VoidCallback alPulsar;
  const _FilaUsuario(this.u, {required this.esYo, required this.alPulsar});

  @override
  Widget build(BuildContext context) {
    final activo = u['activo'] == true;
    final admin = u['rol'] == rolAdmin;
    final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radios.lg), side: BorderSide(color: Colores.linea));
    final ultimo = u['ultimo_uso'] == null ? '' : ' · último uso ${formatoFechaHora(DateTime.parse(u['ultimo_uso'] as String))}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colores.superficie,
        shape: forma,
        child: InkWell(
          customBorder: forma,
          onTap: alPulsar,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              AvatarUsuario(icono: admin ? Ic.shield : Ic.user, color: activo ? Colores.acento : Colores.apagado),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${u['nombre']}${esYo ? ' (tú)' : ''}', style: TextStyle(fontSize: 15, color: activo ? Colores.texto : Colores.apagado)),
                  Text('@${u['usuario']} · ${admin ? 'Administrador' : 'Trabajador'}', style: TextStyle(fontSize: 12.5, color: Colores.texto2)),
                  Text('${plural(u['sesiones_abiertas'] as int, 'sesión abierta', 'sesiones abiertas')}$ultimo',
                      style: TextStyle(fontSize: 11.5, color: Colores.apagado)),
                ]),
              ),
              if (!activo) ...[SizedBox(width: 8), const Etiqueta.apagada('Inactivo')],
            ]),
          ),
        ),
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

  /// Solo un usuario ya guardado como inactivo (y que no sea uno mismo) se puede eliminar.
  bool get _eliminable => !_nuevo && widget.usuario!['activo'] == false && widget.usuario!['id'] != context.read<EstadoApp>().usuario?.id;

  Future<void> _eliminar() async {
    final u = widget.usuario!;
    final ok = await confirmar(context,
        titulo: '¿Eliminar usuario?',
        mensaje: 'Se eliminará @${u['usuario']} (${u['nombre']}) y ya no podrá entrar. Sus movimientos y la auditoría conservan su nombre. '
            'No se puede deshacer y requiere conexión.',
        aceptar: 'Eliminar',
        icono: Ic.trash);
    if (!ok || !mounted) return;
    setState(() => _guardando = true);
    try {
      await context.read<EstadoApp>().enLineaObligatorio((api) => api.delete('/usuarios/${u['id']}'));
      if (!mounted) return;
      Navigator.pop(context, true);
      avisar(context, 'Usuario eliminado');
    } on Fallo catch (f) {
      if (mounted) setState(() => _errores = {'general': f.mensaje});
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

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
  Widget build(BuildContext context) => Modal(
        icono: _nuevo ? Ic.plus : Ic.user,
        titulo: _nuevo ? 'Nuevo usuario' : 'Editar usuario',
        cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Campo(
            etiqueta: 'Usuario',
            error: _errores['usuario'],
            child: Entrada(
              controller: _usuario,
              icono: Ic.user,
              habilitado: _nuevo,
              autocorregir: false,
              pista: 'Minúsculas, números, punto o guion',
              error: _errores['usuario'] != null,
            ),
          ),
          Campo(
            etiqueta: 'Nombre completo',
            error: _errores['nombre'],
            child: Entrada(controller: _nombre, error: _errores['nombre'] != null),
          ),
          Campo(
            etiqueta: 'Rol',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _Selector(
                opciones: const [(rolTrabajador, 'Trabajador', Ic.user), (rolAdmin, 'Administrador', Ic.shield)],
                valor: _rol,
                alCambiar: (v) => setState(() => _rol = v),
              ),
              const SizedBox(height: 8),
              Text(_rol == rolAdmin ? 'Ve toda la auditoría y gestiona usuarios.' : 'Registra clientes y movimientos; ve la auditoría de movimientos y deudas.',
                  style: TextStyle(color: Colores.texto2, fontSize: 12.5)),
            ]),
          ),
          Campo(
            etiqueta: _nuevo ? 'Contraseña' : 'Nueva contraseña',
            opcional: !_nuevo,
            error: _errores['clave'],
            child: Entrada(controller: _clave, oculto: true, icono: Ic.lock, error: _errores['clave'] != null),
          ),
          if (!_nuevo)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Usuario activo'),
                    Text('Al desactivarlo se cierran sus sesiones.', style: TextStyle(color: Colores.texto2, fontSize: 12.5)),
                  ]),
                ),
                Switch(value: _activo, onChanged: (v) => setState(() => _activo = v)),
              ]),
            ),
          if (_errores['general'] != null) ErrorCampo(_errores['general']!),
          if (!_nuevo) ...[
            const SizedBox(height: 4),
            Boton.secundario('Cerrar todas sus sesiones', icono: Ic.logout, bloque: true, alPulsar: _guardando ? null : () => _guardar(cerrarSesiones: true)),
          ],
          if (_eliminable) ...[
            const SizedBox(height: 10),
            Boton.secundario('Eliminar usuario', icono: Ic.trash, bloque: true, alPulsar: _guardando ? null : _eliminar),
          ],
        ]),
        acciones: [
          Boton.secundario('Cancelar', alPulsar: () => Navigator.pop(context, false)),
          Boton(_nuevo ? 'Crear usuario' : 'Guardar', cargando: _guardando, alPulsar: _guardar),
        ],
      );
}

/// `.theme-switch`: conmutador de dos opciones.
class _Selector extends StatelessWidget {
  final List<(String, String, List<Forma>)> opciones;
  final String valor;
  final ValueChanged<String> alCambiar;
  const _Selector({required this.opciones, required this.valor, required this.alCambiar});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: Colores.superficie2, borderRadius: BorderRadius.circular(Radios.md), border: Border.all(color: Colores.linea2)),
        child: Row(children: [
          for (final (i, (id, etiqueta, icono)) in opciones.indexed) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: Material(
                color: id == valor ? Colores.superficie : Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(Radios.sm),
                  side: BorderSide(color: id == valor ? Colores.linea2 : Colors.transparent),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(Radios.sm),
                  onTap: () => alCambiar(id),
                  child: SizedBox(
                    height: 42,
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icono(icono, tamano: 18, color: id == valor ? Colores.acento : Colores.texto2),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(etiqueta,
                            overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: id == valor ? Colores.texto : Colores.texto2)),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ],
        ]),
      );
}
