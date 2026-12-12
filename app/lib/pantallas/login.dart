import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';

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
  var _ocultar = true;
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

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AutofillGroup(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(
                    width: 64,
                    height: 64,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(gradient: Colores.heroe, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colores.linea2)),
                    child: const Icon(Icons.propane_tank_outlined, color: Colores.acento, size: 32),
                  ),
                  const SizedBox(height: 20),
                  const Text('GLP Control', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w300)),
                  const SizedBox(height: 4),
                  const Text('Deudas de dinero y balones de tus clientes', style: TextStyle(color: Colores.texto2)),
                  const SizedBox(height: 28),
                  if (e.sesionExpirada) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Colores.acentoSuave, borderRadius: BorderRadius.circular(13)),
                      child: const Text('Tu sesión terminó. Vuelve a entrar: lo registrado sin conexión sigue guardado en este celular.',
                          style: TextStyle(color: Colores.acento)),
                    ),
                    const SizedBox(height: 16),
                  ],
                  TextField(
                    controller: _usuario,
                    decoration: const InputDecoration(labelText: 'Usuario', prefixIcon: Icon(Icons.person_outline)),
                    autofillHints: const [AutofillHints.username],
                    autocorrect: false,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _clave,
                    obscureText: _ocultar,
                    decoration: InputDecoration(
                      labelText: 'Contraseña',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        icon: Icon(_ocultar ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                        onPressed: () => setState(() => _ocultar = !_ocultar),
                      ),
                    ),
                    autofillHints: const [AutofillHints.password],
                    onSubmitted: (_) => _entrar(),
                  ),
                  if (_verServidor) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _servidor,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      decoration: const InputDecoration(labelText: 'Servidor', hintText: 'https://glp.tuempresa.pe', prefixIcon: Icon(Icons.dns_outlined)),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Icon(Icons.error_outline, color: Colores.rojo, size: 20),
                      const SizedBox(width: 8),
                      Expanded(child: Text(_error!, style: const TextStyle(color: Colores.rojo))),
                    ]),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _cargando ? null : _entrar,
                    child: _cargando
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colores.acentoTinta))
                        : const Text('Iniciar sesión'),
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () => setState(() => _verServidor = !_verServidor),
                    icon: const Icon(Icons.dns_outlined, size: 18),
                    label: Text(_verServidor ? 'Ocultar servidor' : 'Servidor: ${e.servidor}', overflow: TextOverflow.ellipsis),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
