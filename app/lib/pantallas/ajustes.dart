import 'package:flutter/services.dart' show rootBundle;
import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import '../datos/reporte.dart';
import '../datos/sistema.dart';
import 'usuarios.dart';

/// Ajustes, con la estructura de `js/views/settings.js`: usuario, sincronización y cuenta; el tema en la barra
/// superior y «Cerrar sesión» al final, suelto.
class PantallaAjustes extends StatelessWidget {
  const PantallaAjustes({super.key});

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final u = e.usuario;
    if (u == null) return const SizedBox.shrink();
    final otros = e.enColaDeOtros;

    return Pantalla(
      titulo: 'Ajustes',
      espacioNav: true,
      estrecho: true,
      accion: InterruptorTema(
        claro: e.modoClaro,
        alCambiar: (v) {
          aplicarModo(claro: v);
          e.cambiarModoClaro(v);
        },
      ),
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
                Text('@${u.usuario}', style: TextStyle(fontSize: 12, color: Colores.apagado)),
                const SizedBox(height: 8),
                Etiqueta.oscura(u.etiquetaRol),
              ]),
            ),
          ]),
        ),
        Tarjeta(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Seccion('Sincronización'),
            FilasEstadistica([
              ('Estado', e.enLinea ? 'Conectado' : 'Sin conexión'),
              ('Operaciones por enviar', '${e.enCola.length}'),
              if (e.ultimaSincronizacion != null) ('Última sincronización', formatoFechaHora(e.ultimaSincronizacion!)),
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
            const AvisoBateria(),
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
        if (u.esAdmin)
          Tarjeta(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Seccion('Reportes'),
              const _BotonReporte(),
            ]),
          ),
        const SizedBox(height: 6),
        Boton('Cerrar sesión', icono: Ic.logout, bloque: true, alto: 54, alPulsar: () => cerrarSesion(context)),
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

/// Reporte PDF de clientes con deuda (solo administradores): sincroniza, lo genera y abre el diálogo de impresión
/// de Android (desde ahí también se puede guardar como PDF).
class _BotonReporte extends StatefulWidget {
  const _BotonReporte();
  @override
  State<_BotonReporte> createState() => _BotonReporteState();
}

class _BotonReporteState extends State<_BotonReporte> {
  var _generando = false;

  Future<void> _imprimir() async {
    final e = context.read<EstadoApp>();
    setState(() => _generando = true);
    try {
      // Los datos más recientes del servidor (sin conexión se usa la última copia y el PDF lo indica).
      await e.sincronizar();
      final fuentes = FuentesReporte.desdeBytes(
        await rootBundle.load('fonts/Outfit-400.ttf'),
        await rootBundle.load('fonts/Outfit-500.ttf'),
        await rootBundle.load('fonts/Outfit-600.ttf'),
      );
      final fecha = DateTime.now();
      final bytes = await generarReportePdf(
        reporteDeudas(e.clientes),
        fuentes: fuentes,
        fecha: fecha,
        generadoPor: e.usuario?.nombre ?? '',
        sincronizado: e.ultimaSincronizacion,
        sinEnviar: e.enCola.length,
      );
      // El nombre (sin «.pdf») es el del trabajo de impresión y el del archivo si se guarda como PDF.
      await Printing.layoutPdf(onLayout: (_) => bytes, name: nombreReporte(fecha).replaceAll('.pdf', ''));
    } catch (error) {
      if (mounted) await alerta(context, titulo: 'No se pudo generar el reporte', mensaje: '$error');
    } finally {
      if (mounted) setState(() => _generando = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      Boton.secundario('Imprimir reporte de deudas', icono: Ic.printer, bloque: true, cargando: _generando, alPulsar: _imprimir);
}

/// Aviso si el ahorro de batería del teléfono restringe la app: así la cola no se envía con la app cerrada
/// (pasa en Xiaomi y otras marcas). Lleva a «Información de la app» y se vuelve a comprobar al regresar.
class AvisoBateria extends StatefulWidget {
  const AvisoBateria({super.key});
  @override
  State<AvisoBateria> createState() => _AvisoBateriaState();
}

class _AvisoBateriaState extends State<AvisoBateria> with WidgetsBindingObserver {
  bool? _libre;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _comprobar();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado == AppLifecycleState.resumed) _comprobar();
  }

  Future<void> _comprobar() async {
    final libre = await Sistema.sinRestriccionBateria();
    if (mounted && libre != _libre) setState(() => _libre = libre);
  }

  @override
  Widget build(BuildContext context) {
    // Sin restricción, o sin forma de saberlo: no se muestra nada.
    if (_libre != false) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Pista(Ic.warning,
            'El ahorro de batería limita la app: lo registrado sin conexión no se enviará hasta que la abras. '
            'En «Ahorro de batería» elige «Sin restricciones».',
            color: Colores.ambar),
        const SizedBox(height: 10),
        Boton.secundario('Quitar restricción de batería', icono: Ic.power, bloque: true, alPulsar: Sistema.abrirAjustesApp),
      ]),
    );
  }
}
