import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';

/// Inicio de sesión, como `js/views/login.js`: marca, saludo, ilustración y formulario.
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
                    const SizedBox(height: 30),
                    const Text('¡Hola!', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w300, height: 1.2, letterSpacing: -0.34)),
                    const SizedBox(height: 4),
                    const Text('Control de deudas de dinero y balones', style: TextStyle(fontSize: 14, color: Colores.texto2)),
                    const SizedBox(height: 22),
                    const AspectRatio(aspectRatio: 320 / 176, child: CustomPaint(painter: _Ilustracion())),
                    const SizedBox(height: 16),
                    if (e.sesionExpirada)
                      const AlertaFormulario('Tu sesión terminó. Vuelve a entrar: lo registrado sin conexión sigue guardado en este celular.',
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
                                    TextSpan(text: host == null || host.isEmpty ? e.servidor : host, style: const TextStyle(color: Colores.texto, fontWeight: FontWeight.w500)),
                                  ]),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, height: 1.5, color: Colores.apagado),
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

/// `.nav-brand`: cuadro lavanda con el balón y el nombre de la app.
class _Marca extends StatelessWidget {
  const _Marca();
  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: Colores.acento, borderRadius: BorderRadius.circular(11)),
          child: const Center(child: Icono(Ic.cylinder, tamano: 21, grosor: 1.9, color: Colores.acentoTinta)),
        ),
        const SizedBox(width: 12),
        const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('GLP Control', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, height: 1.2)),
          Text('Deudas de clientes', style: TextStyle(fontSize: 12, color: Colores.apagado, height: 1.2)),
        ]),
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
                const Text('Ingresar', style: TextStyle(fontWeight: FontWeight.w500, color: Colores.acentoTinta)),
                const SizedBox(width: 8),
                if (cargando)
                  const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colores.acentoTinta))
                else
                  const Icono(Ic.arrowRight, tamano: 18, grosor: 2, color: Colores.acentoTinta),
              ]),
            ),
          ),
        ),
      );
}

/// La ilustración SVG de `login.js` (viewBox 320 × 176): tarjeta de saldo con gráfico lavanda luminoso.
class _Ilustracion extends CustomPainter {
  const _Ilustracion();

  static final _curva = rutaSvg('M150 150c12 0 16-22 30-22s16 14 30 10 16-30 32-32 16 14 30 6 14-34 28-40');
  static final _area = rutaSvg('M150 150c12 0 16-22 30-22s16 14 30 10 16-30 32-32 16 14 30 6 14-34 28-40V176H150z');

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 320);
    final tarjeta = RRect.fromRectAndRadius(const Rect.fromLTWH(0.75, 0.75, 318.5, 174.5), const Radius.circular(20));

    // drop-shadow(0 20px 40px rgba(0,0,0,.5))
    canvas.drawRRect(tarjeta.shift(const Offset(0, 20)),
        Paint()
          ..color = const Color(0x80000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20));
    canvas.drawRRect(
        tarjeta,
        Paint()
          ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF191921), Color(0xFF111117)])
              .createShader(const Rect.fromLTWH(0, 0, 320, 176)));
    canvas.drawRRect(
        tarjeta,
        Paint()
          ..color = const Color(0xFF26262F)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);

    Paint trazo(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Icono del balón.
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(18, 18, 32, 32), const Radius.circular(9)), Paint()..color = Colores.acento);
    final tinta = trazo(Colores.acentoTinta, 1.8);
    canvas.drawPath(rutaSvg('M31.5 25v-1.6c0-.5.4-.9.9-.9h3.2c.5 0 .9.4.9.9V25'), tinta);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(27, 25, 14, 19), const Radius.circular(5)), tinta);
    canvas.drawLine(const Offset(27, 31.5), const Offset(41, 31.5), tinta);

    // Textos (y = línea base, como en SVG).
    void texto(String t, double x, double y, double tam, Color c, {FontWeight peso = FontWeight.w400, bool centro = false, List<TextSpan> mas = const []}) {
      final tp = TextPainter(
        text: TextSpan(text: t, style: TextStyle(fontFamily: fuente, fontSize: tam, color: c, fontWeight: peso), children: mas),
        textDirection: TextDirection.ltr,
      )..layout();
      final base = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      tp.paint(canvas, Offset(centro ? x - tp.width / 2 : x, y - base));
    }

    const gris = Color(0xFF7F7F8C);
    texto('Deuda de balones', 62, 30, 11, gris);
    texto('Balón 10 kg', 62, 46, 15, Colores.texto);
    texto('Saldo pendiente', 18, 84, 11, gris);
    texto('S/ 1,328', 18, 118, 34, Colores.texto,
        peso: FontWeight.w300, mas: const [TextSpan(text: '.00', style: TextStyle(fontSize: 20, color: Color(0xFF8C8C99)))]);
    texto('12.4% cobrado', 36, 144, 12, Colores.verde);

    canvas.drawCircle(const Offset(25, 140), 6, Paint()..color = Colores.verde);
    canvas.drawPath(rutaSvg('M22.4 140.2l1.8 1.8 3.4-3.6'), trazo(Colores.fondo, 1.6));

    // Botón de flecha arriba a la derecha.
    canvas.drawCircle(const Offset(294, 34), 14, trazo(const Color(0xFF2E2E39), 1.5));
    canvas.drawPath(rutaSvg('M289.5 38.5l9-9M291 29.5h7.5V37'), trazo(Colores.texto, 1.6));

    // Línea base punteada.
    final base = trazo(const Color(0xFF3B3B48), 1.2)..strokeCap = StrokeCap.butt;
    for (var x = 150.0; x < 320; x += 7) {
      canvas.drawLine(Offset(x, 140), Offset(x + 3, 140), base);
    }

    // Área y curva luminosa.
    canvas.drawPath(
        _area,
        Paint()
          ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x47B6A8FF), Color(0x00B6A8FF)])
              .createShader(_area.getBounds()));
    canvas.drawPath(_curva, trazo(Colores.acento, 2.4)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5));
    canvas.drawPath(_curva, trazo(Colores.acento, 2.4));
    canvas.drawCircle(const Offset(242, 106), 4.5, Paint()..color = Colores.fondo);
    canvas.drawCircle(const Offset(242, 106), 4.5, trazo(Colores.acento, 2));

    // Globo «+S/ 245».
    final globo = RRect.fromRectAndRadius(const Rect.fromLTWH(214, 78, 56, 20), const Radius.circular(7));
    canvas.drawRRect(globo, Paint()..color = const Color(0xFF1E1E27));
    canvas.drawRRect(globo, trazo(const Color(0xFF2E2E39), 1));
    texto('+S/ 245', 242, 92, 11, Colores.texto, centro: true);

    canvas.restore();
  }

  @override
  bool shouldRepaint(_Ilustracion old) => false;
}
