import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'usuarios.dart';

class PantallaAjustes extends StatelessWidget {
  const PantallaAjustes({super.key});

  Future<void> _salir(BuildContext context, EstadoApp e) async {
    final mias = e.enCola.where((p) => p.usuarioId == e.usuario?.id).length;
    if (mias > 0) {
      await e.sincronizar();
      if (!context.mounted) return;
    }
    final quedan = e.enCola.where((p) => p.usuarioId == e.usuario?.id).length;
    final ok = await confirmar(context,
        titulo: '¿Cerrar sesión?',
        mensaje: quedan > 0
            ? 'Tienes ${plural(quedan, 'operación', 'operaciones')} sin enviar. No se borrarán: se enviarán cuando vuelvas a entrar con tu usuario y haya conexión.'
            : 'Tendrás que volver a ingresar tu usuario y contraseña (con conexión).',
        aceptar: 'Cerrar sesión',
        icono: Icons.logout);
    if (ok) await e.cerrarSesion();
  }

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final u = e.usuario;
    if (u == null) return const SizedBox.shrink();
    final otros = e.enColaDeOtros;
    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(gradient: Colores.heroe, borderRadius: BorderRadius.circular(22)),
          child: Row(children: [
            CircleAvatar(radius: 24, backgroundColor: Colores.acentoSuave, child: Text(u.nombre.characters.first.toUpperCase(), style: const TextStyle(color: Colores.acento, fontSize: 20))),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(u.nombre, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                Text('@${u.usuario}', style: const TextStyle(color: Colores.texto2)),
              ]),
            ),
            Etiqueta.acento(u.etiquetaRol),
          ]),
        ),
        const Seccion('Sincronización'),
        Card(
          child: Column(children: [
            ListTile(
              leading: Icon(e.enLinea ? Icons.cloud_done_outlined : Icons.cloud_off_outlined, color: e.enLinea ? Colores.acento : Colores.ambar),
              title: Text(e.enLinea ? 'Conectado' : 'Sin conexión'),
              subtitle: Text(
                [
                  if (e.ultimaSincronizacion != null) 'Última sincronización: ${formatoFechaHora(e.ultimaSincronizacion!)}',
                  if (e.errorSincronizacion != null && !e.enLinea) e.errorSincronizacion!,
                ].join('\n'),
                style: const TextStyle(color: Colores.texto2),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.cloud_upload_outlined),
              title: Text(e.enCola.isEmpty ? 'Nada pendiente de enviar' : '${plural(e.enCola.length, 'operación', 'operaciones')} por enviar'),
              subtitle: otros.isEmpty
                  ? null
                  : Text('${plural(otros.length, 'es', 'son')} de ${otros.map((p) => p.usuarioNombre).toSet().join(', ')}: se enviarán cuando esa persona inicie sesión.',
                      style: const TextStyle(color: Colores.ambar)),
              trailing: e.sincronizando
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : TextButton(onPressed: e.sincronizar, child: const Text('Sincronizar')),
            ),
            ListTile(leading: const Icon(Icons.dns_outlined), title: const Text('Servidor'), subtitle: Text(e.servidor, style: const TextStyle(color: Colores.texto2))),
          ]),
        ),
        const Seccion('Cuenta'),
        Card(
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.password),
              title: const Text('Cambiar contraseña'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showDialog<void>(context: context, builder: (_) => const _DialogoClave()),
            ),
            if (u.esAdmin)
              ListTile(
                leading: const Icon(Icons.manage_accounts_outlined),
                title: const Text('Usuarios y sesiones'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PantallaUsuarios())),
              ),
            ListTile(
              leading: const Icon(Icons.logout, color: Colores.rojo),
              title: const Text('Cerrar sesión', style: TextStyle(color: Colores.rojo)),
              onTap: () => _salir(context, e),
            ),
          ]),
        ),
        const SizedBox(height: 24),
        const Center(child: Text('GLP Control · versión 1.0.0', style: TextStyle(color: Colores.apagado, fontSize: 12))),
      ]),
    );
  }
}

class _DialogoClave extends StatefulWidget {
  const _DialogoClave();
  @override
  State<_DialogoClave> createState() => _DialogoClaveState();
}

class _DialogoClaveState extends State<_DialogoClave> {
  final _actual = TextEditingController();
  final _nueva = TextEditingController();
  var _errores = <String, String>{};
  var _guardando = false;

  Future<void> _guardar() async {
    setState(() {
      _guardando = true;
      _errores = {};
    });
    try {
      await context.read<EstadoApp>().enLineaObligatorio((api) => api.post('/auth/clave', {'actual': _actual.text, 'nueva': _nueva.text}));
      if (!mounted) return;
      Navigator.pop(context);
      avisar(context, 'Contraseña cambiada. Tus otros dispositivos tendrán que volver a entrar.');
    } on Fallo catch (f) {
      setState(() => _errores = f.errores.isEmpty ? {'nueva': f.mensaje} : f.errores);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Cambiar contraseña'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: _actual, obscureText: true, decoration: InputDecoration(labelText: 'Contraseña actual', errorText: _errores['actual'])),
          const SizedBox(height: 12),
          TextField(controller: _nueva, obscureText: true, decoration: InputDecoration(labelText: 'Nueva contraseña', errorText: _errores['nueva'])),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(onPressed: _guardando ? null : _guardar, child: const Text('Guardar')),
        ],
      );
}
