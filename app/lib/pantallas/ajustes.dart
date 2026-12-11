import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'usuarios.dart';

/// Ajustes, con la estructura de `js/views/settings.js`: usuario, sincronización, cuenta y sesión.
class PantallaAjustes extends StatelessWidget {
  const PantallaAjustes({super.key});

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final u = e.usuario;
    if (u == null) return const SizedBox.shrink();
    final otros = e.enColaDeOtros;
    final contratos = e.clientes.fold(0, (n, c) => n + c.contratos.length);
    final movimientos = e.clientes.fold(0, (n, c) => n + c.contratos.fold(0, (m, k) => m + k.movimientos.length));

    return Pantalla(
      titulo: 'Ajustes',
      espacioNav: true,
      estrecho: true,
      hijos: [
        // `.user-card`
        Tarjeta(
          anillo: true,
          child: Row(children: [
            const AvatarUsuario(tamano: 64),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(u.nombre, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w400, height: 1.2)),
                const SizedBox(height: 2),
                Text('@${u.usuario}', style: const TextStyle(fontSize: 12, color: Colores.apagado)),
                const SizedBox(height: 8),
                Etiqueta.oscura(u.etiquetaRol),
              ]),
            ),
          ]),
        ),
        Tarjeta(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Seccion('Sincronización'),
            NotaApagada(e.enLinea
                ? 'Los datos se guardan en el servidor y en este celular. Lo registrado sin conexión se envía solo al recuperar la señal.'
                : 'Sin conexión: trabajas con los datos guardados en este celular. ${e.errorSincronizacion ?? ''}'.trim()),
            FilasEstadistica([
              ('Estado', e.enLinea ? 'Conectado' : 'Sin conexión'),
              ('Operaciones por enviar', '${e.enCola.length}'),
              if (e.ultimaSincronizacion != null) ('Última sincronización', formatoFechaHora(e.ultimaSincronizacion!)),
              ('Clientes', '${e.clientes.length}'),
              ('Deudas', '$contratos'),
              ('Movimientos', '$movimientos'),
            ]),
            if (otros.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Pista(Ic.warning,
                    '${plural(otros.length, 'es', 'son')} de ${otros.map((p) => p.usuarioNombre).toSet().join(', ')}: se enviarán cuando esa persona inicie sesión.',
                    color: Colores.ambar),
              ),
            Boton.secundario('Sincronizar ahora', icono: Ic.refresh, bloque: true, cargando: e.sincronizando, alPulsar: e.sincronizar),
            const SizedBox(height: 10),
            Pista(Ic.server, 'Servidor: ${e.servidor}'),
          ]),
        ),
        Tarjeta(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Seccion('Cuenta'),
            Boton.secundario('Cambiar contraseña',
                icono: Ic.lock, bloque: true, alPulsar: () => mostrarDialogo<void>(context, (_) => const _DialogoClave())),
            if (u.esAdmin) ...[
              const SizedBox(height: 10),
              Boton.secundario('Usuarios y sesiones',
                  icono: Ic.users, bloque: true, alPulsar: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PantallaUsuarios()))),
            ],
          ]),
        ),
        Tarjeta(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Seccion('Sesión'),
            Boton('Cerrar sesión', icono: Ic.logout, bloque: true, alPulsar: () => cerrarSesion(context)),
            const SizedBox(height: 16),
            const Text('GLP Control · versión 1.0.0 · Android', textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: Colores.apagado)),
          ]),
        ),
      ],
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
  Widget build(BuildContext context) => Modal(
        icono: Ic.lock,
        titulo: 'Cambiar contraseña',
        cuerpo: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Campo(
            etiqueta: 'Contraseña actual',
            error: _errores['actual'],
            child: Entrada(controller: _actual, oculto: true, icono: Ic.lock, error: _errores['actual'] != null),
          ),
          Campo(
            etiqueta: 'Nueva contraseña',
            margen: 0,
            error: _errores['nueva'],
            child: Entrada(controller: _nueva, oculto: true, icono: Ic.lock, error: _errores['nueva'] != null, alEnviar: (_) => _guardar()),
          ),
        ]),
        acciones: [
          Boton.secundario('Cancelar', alPulsar: () => Navigator.pop(context)),
          Boton('Guardar', cargando: _guardando, alPulsar: _guardar),
        ],
      );
}
