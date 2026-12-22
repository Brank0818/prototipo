part of '../comunes.dart';

// ---------------------------------------------------------------------------
// Formularios
// ---------------------------------------------------------------------------

/// `.field`: etiqueta arriba, control y error abajo.
class Campo extends StatelessWidget {
  final String etiqueta;
  final bool opcional;
  final Widget child;
  final String? error;
  final double separacion;
  final double margen;
  const Campo({super.key, required this.etiqueta, required this.child, this.opcional = false, this.error, this.separacion = 7, this.margen = 16});

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: margen),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text.rich(TextSpan(children: [
            TextSpan(text: etiqueta),
            if (opcional) TextSpan(text: '  Opcional', style: TextStyle(fontSize: 11.5, color: Colores.apagado)),
          ]), style: TextStyle(fontSize: 12.5, color: Colores.texto2)),
          SizedBox(height: separacion),
          child,
          if (error != null) ...[SizedBox(height: separacion), ErrorCampo(error!)],
        ]),
      );
}

/// `.field-error`
class ErrorCampo extends StatelessWidget {
  final String texto;
  const ErrorCampo(this.texto, {super.key});
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: EdgeInsets.only(top: 1), child: Icono(Ic.alert, tamano: 15, color: Colores.rojo)),
        const SizedBox(width: 6),
        Expanded(child: Text(texto, style: TextStyle(fontSize: 12.5, color: Colores.rojo))),
      ]);
}

/// `.input`: caja de texto con icono o prefijo opcional y halo al enfocar.
class Entrada extends StatefulWidget {
  final TextEditingController? controller;
  final String? pista;
  final List<Forma>? icono;
  final String? prefijo;
  final Widget? sufijo;
  final bool error;
  final bool habilitado;
  final bool compacto;
  final bool oculto;
  final bool mayusculas;
  final TextInputType? teclado;
  final List<TextInputFormatter>? formateadores;
  final int? maxLargo;
  final int maxLineas;
  final int? minLineas;
  final ValueChanged<String>? alCambiar;
  final ValueChanged<String>? alEnviar;
  final Iterable<String>? autocompletar;
  final TextInputAction? accion;
  final bool autocorregir;
  final TextAlign alineacion;
  final TextStyle? estilo;
  const Entrada({
    super.key,
    this.controller,
    this.pista,
    this.icono,
    this.prefijo,
    this.sufijo,
    this.error = false,
    this.habilitado = true,
    this.compacto = false,
    this.oculto = false,
    this.mayusculas = false,
    this.teclado,
    this.formateadores,
    this.maxLargo,
    this.maxLineas = 1,
    this.minLineas,
    this.alCambiar,
    this.alEnviar,
    this.autocompletar,
    this.accion,
    this.autocorregir = true,
    this.alineacion = TextAlign.start,
    this.estilo,
  });

  @override
  State<Entrada> createState() => _EntradaState();
}

class _EntradaState extends State<Entrada> {
  final _foco = FocusNode();

  /// Contraseña a la vista (botón del ojo, solo en campos [Entrada.oculto]).
  var _ver = false;

  @override
  void initState() {
    super.initState();
    _foco.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final rojo = OutlineInputBorder(borderRadius: BorderRadius.circular(Radios.sm), borderSide: BorderSide(color: Colores.rojo));
    final Widget? delante = w.icono != null
        ? Padding(padding: const EdgeInsets.only(left: 15, right: 11), child: Icono(w.icono!, tamano: 18, color: Colores.apagado))
        : w.prefijo != null
            ? Padding(padding: const EdgeInsets.only(left: 16, right: 10), child: Text(w.prefijo!, style: TextStyle(fontSize: 15, color: Colores.acento)))
            : null;
    final halo = w.error ? Colores.rojoSuave : (_foco.hasFocus ? Colores.acentoSuave : Colors.transparent);
    final vertical = w.compacto ? 12.0 : 14.0;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(Radios.sm), boxShadow: [BoxShadow(color: halo, spreadRadius: 3)]),
      child: TextField(
        controller: w.controller,
        focusNode: _foco,
        enabled: w.habilitado,
        obscureText: w.oculto && !_ver,
        keyboardType: w.teclado,
        inputFormatters: w.formateadores,
        maxLength: w.maxLargo,
        maxLines: w.maxLineas,
        minLines: w.minLineas,
        onChanged: w.alCambiar,
        onSubmitted: w.alEnviar,
        autofillHints: w.autocompletar,
        textInputAction: w.accion,
        autocorrect: w.autocorregir,
        textAlign: w.alineacion,
        textCapitalization: w.mayusculas ? TextCapitalization.characters : TextCapitalization.none,
        style: TextStyle(fontSize: 15, height: 1.3, color: w.habilitado ? Colores.texto : Colores.apagado, fontWeight: w.prefijo != null ? FontWeight.w500 : FontWeight.w400)
            .merge(w.estilo),
        decoration: InputDecoration(
          hintText: w.pista,
          counterText: '',
          fillColor: w.habilitado ? Colores.superficie2 : Colores.superficie,
          prefixIcon: delante,
          prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
          suffixIcon: w.oculto
              ? Semantics(
                  button: true,
                  label: _ver ? 'Ocultar contraseña' : 'Ver contraseña',
                  excludeSemantics: true,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(Radios.sm),
                    onTap: () => setState(() => _ver = !_ver),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Icono(_ver ? Ic.eyeOff : Ic.eye, tamano: 19, color: _ver ? Colores.acento : Colores.apagado),
                    ),
                  ),
                )
              : w.sufijo,
          suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
          contentPadding: EdgeInsets.fromLTRB(delante == null ? 16 : 0, vertical, 16, vertical),
          enabledBorder: w.error ? rojo : null,
          focusedBorder: w.error ? rojo : null,
        ),
      ),
    );
  }
}

/// `.search`: búsqueda con lupa y botón para limpiar.
class Buscador extends StatelessWidget {
  final TextEditingController controller;
  final String pista;
  final ValueChanged<String> alCambiar;
  final ValueChanged<String>? alEnviar;

  /// Al pulsar la «x» (después de vaciar el texto y avisar a [alCambiar]).
  final VoidCallback? alLimpiar;
  const Buscador({super.key, required this.controller, required this.pista, required this.alCambiar, this.alEnviar, this.alLimpiar});

  @override
  Widget build(BuildContext context) => Entrada(
        controller: controller,
        pista: pista,
        icono: Ic.search,
        compacto: true,
        autocorregir: false,
        accion: TextInputAction.search,
        alCambiar: alCambiar,
        // Al terminar de buscar se suelta el foco: el teclado no vuelve a abrirse al regresar a la pantalla.
        alEnviar: (v) {
          FocusManager.instance.primaryFocus?.unfocus();
          alEnviar?.call(v);
        },
        sufijo: controller.text.isEmpty
            ? null
            : Padding(
                padding: const EdgeInsets.only(right: 7),
                child: Tooltip(
                  message: 'Limpiar búsqueda',
                  child: Material(
                    color: Colores.superficie3,
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        controller.clear();
                        alCambiar('');
                        alLimpiar?.call();
                      },
                      child: const SizedBox(width: 32, height: 32, child: Center(child: Icono(Ic.close, tamano: 15))),
                    ),
                  ),
                ),
              ),
      );
}
