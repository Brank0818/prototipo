import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';

/// Inicio de sesión: logo y título centrados, y el formulario en el centro de la pantalla.
class PantallaLogin extends StatefulWidget {
  const PantallaLogin({super.key});
  @override
  State<PantallaLogin> createState() => _PantallaLoginState();
}

class _PantallaLoginState extends State<PantallaLogin> {
  final _usuario = TextEditingController();
  final _clave = TextEditingController();
  late final TextEditingController _servidor;
  var _verServidor = false;
  var _cargando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = context.read<EstadoApp>();
    _servidor = TextEditingController(text: e.servidor);
  }

  Future<void> _entrar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      await context.read<EstadoApp>().iniciarSesion(_servidor.text, _usuario.text, _clave.text);
    } on Fallo catch (f) {
      setState(() {
        _error = f.mensaje;
        if (f.errores.containsKey('servidor')) _verServidor = true;
      });
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _escribiendo(String _) {
    if (_error != null) setState(() => _error = null);
  }

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final relleno = MediaQuery.paddingOf(context);
    final host = Uri.tryParse(e.servidor)?.host;
    return Scaffold(
      backgroundColor: Colores.fondo,
      body: LayoutBuilder(
        builder: (context, k) => Stack(children: [
          // `.login-rings`: resplandor violeta de fondo.
          Positioned(
            top: k.maxHeight * 0.08,
            left: (k.maxWidth - 760) / 2,
            child: IgnorePointer(
              child: SizedBox(
                width: 760,
                height: 520,
                child: DecoratedBox(
                  decoration: BoxDecoration(gradient: brilloRadial(const Color(0x476E56E6), cx: 0.5, cy: 0.5, rx: 0.5, ry: 0.5, fin: 1)),
                ),
              ),
            ),
          ),
          Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(16, 28 + relleno.top, 16, 28 + relleno.bottom),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 368),
                child: AutofillGroup(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const _Marca(),
                    const SizedBox(height: 28),
                    if (e.sesionExpirada)
                      AlertaFormulario('Tu sesión terminó. Vuelve a entrar: lo registrado sin conexión sigue guardado en este celular.',
                          color: Colores.acento, fondo: Colores.acentoSuave, icono: Ic.info),
                    Container(
                      padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                      decoration: BoxDecoration(color: Colores.superficie, borderRadius: BorderRadius.circular(Radios.xl), border: Border.all(color: Colores.linea)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Campo(
                          etiqueta: 'Usuario',
                          child: Entrada(
                            controller: _usuario,
                            icono: Ic.user,
                            autocompletar: const [AutofillHints.username],
                            autocorregir: false,
                            accion: TextInputAction.next,
                            alCambiar: _escribiendo,
                          ),
                        ),
                        Campo(
                          etiqueta: 'Contraseña',
                          child: Entrada(
                            controller: _clave,
                            icono: Ic.lock,
                            oculto: true,
                            error: _error != null && !_verServidor,
                            autocompletar: const [AutofillHints.password],
                            alCambiar: _escribiendo,
                            alEnviar: (_) => _entrar(),
                          ),
                        ),
                        if (_verServidor)
                          Campo(
                            etiqueta: 'Servidor',
                            child: Entrada(
                              controller: _servidor,
                              icono: Ic.server,
                              pista: 'https://glp.tuempresa.pe',
                              teclado: TextInputType.url,
                              autocorregir: false,
                              alCambiar: _escribiendo,
                            ),
                          ),
                        if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 16), child: ErrorCampo(_error!)),
                        // `.login-foot`: servidor a la izquierda (en la web, el usuario de prueba) y botón Ingresar.
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(children: [
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => setState(() => _verServidor = !_verServidor),
                                child: Text.rich(
                                  TextSpan(children: [
                                    TextSpan(text: _verServidor ? 'Ocultar servidor\n' : 'Servidor\n'),
                                    TextSpan(text: host == null || host.isEmpty ? e.servidor : host, style: TextStyle(color: Colores.texto, fontWeight: FontWeight.w500)),
                                  ]),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, height: 1.5, color: Colores.apagado),
                                ),
                              ),
                            ),
                            const SizedBox(width: 16),
                            _BotonFlecha(cargando: _cargando, alPulsar: _entrar),
                          ]),
                        ),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Logo (cuadro lavanda con el balón) y el nombre de la app, centrados.
class _Marca extends StatelessWidget {
  const _Marca();
  @override
  Widget build(BuildContext context) => Column(children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(color: Colores.acento, borderRadius: BorderRadius.circular(18)),
          child: Center(child: Icono(Ic.cylinder, tamano: 34, grosor: 1.9, color: Colores.acentoTinta)),
        ),
        const SizedBox(height: 16),
        const Text('GLP Control',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 34, fontWeight: FontWeight.w400, height: 1.15, letterSpacing: -0.34)),
      ]);
}

/// `.arrow-btn`: «Ingresar →».
class _BotonFlecha extends StatelessWidget {
  final bool cargando;
  final VoidCallback alPulsar;
  const _BotonFlecha({required this.cargando, required this.alPulsar});

  @override
  Widget build(BuildContext context) => Material(
        color: Colores.acento,
        borderRadius: BorderRadius.circular(Radios.sm),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radios.sm),
          onTap: cargando ? null : alPulsar,
          child: SizedBox(
            height: 46,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('Ingresar', style: TextStyle(fontWeight: FontWeight.w500, color: Colores.acentoTinta)),
                const SizedBox(width: 8),
                if (cargando)
                  SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colores.acentoTinta))
                else
                  Icono(Ic.arrowRight, tamano: 18, grosor: 2, color: Colores.acentoTinta),
              ]),
            ),
          ),
        ),
      );
}
