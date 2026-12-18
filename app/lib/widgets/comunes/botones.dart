part of '../comunes.dart';

// ---------------------------------------------------------------------------
// Botones
// ---------------------------------------------------------------------------

enum TipoBoton { primario, secundario, punteado, fantasma }

/// `.btn` (`.btn-primary`, `.btn-secondary`, `.btn-dashed`, `.btn-ghost-light`, `.btn-sm`, `.btn-block`).
class Boton extends StatelessWidget {
  final String texto;
  final List<Forma>? icono;
  final VoidCallback? alPulsar;
  final TipoBoton tipo;
  final bool bloque;
  final bool pequeno;
  final bool cargando;
  final double? alto;
  final bool soloIcono;

  const Boton(this.texto,
      {super.key, this.icono, this.alPulsar, this.tipo = TipoBoton.primario, this.bloque = false, this.pequeno = false, this.cargando = false, this.alto, this.soloIcono = false});
  const Boton.secundario(this.texto, {super.key, this.icono, this.alPulsar, this.bloque = false, this.pequeno = false, this.cargando = false, this.alto, this.soloIcono = false})
      : tipo = TipoBoton.secundario;
  const Boton.punteado(this.texto, {super.key, this.icono, this.alPulsar, this.pequeno = false, this.alto})
      : tipo = TipoBoton.punteado,
        bloque = true,
        cargando = false,
        soloIcono = false;

  @override
  Widget build(BuildContext context) {
    final inactivo = alPulsar == null && !cargando;
    final (fondo, tinta, borde) = inactivo
        ? (Colores.superficie2, Colores.apagado, Colores.linea)
        : switch (tipo) {
            TipoBoton.primario => (Colores.acento, Colores.acentoTinta, Colors.transparent),
            TipoBoton.secundario => (Colores.superficie, Colores.texto, Colores.linea2),
            TipoBoton.punteado => (Colors.transparent, Colores.texto2, Colors.transparent),
            TipoBoton.fantasma => (Colores.fantasma, Colores.texto, Colores.fantasmaLinea),
          };
    final radio = pequeno ? 9.0 : Radios.sm;
    final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(radio), side: borde == Colors.transparent ? BorderSide.none : BorderSide(color: borde));
    final tamIcono = pequeno ? 16.0 : 18.0;
    final Widget? marca = cargando
        ? SizedBox(width: tamIcono, height: tamIcono, child: CircularProgressIndicator(strokeWidth: 2, color: tinta))
        : (icono == null ? null : Icono(icono!, tamano: tamIcono, color: tinta));
    final estilo = TextStyle(fontSize: pequeno ? 13 : 14.5, height: 1.25, fontWeight: FontWeight.w500, color: tinta);
    // `.btn` no parte el texto (salvo `.btn-block`): si no cabe, se reduce un poco en vez de recortarse.
    final contenido = soloIcono && marca != null
        ? marca
        : bloque
            ? Row(mainAxisSize: MainAxisSize.min, children: [
                if (marca != null) ...[marca, const SizedBox(width: 8)],
                Flexible(child: Text(texto, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: estilo)),
              ])
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (marca != null) ...[marca, const SizedBox(width: 8)],
                  Text(texto, maxLines: 1, style: estilo),
                ]),
              );
    Widget boton = Material(
      color: fondo,
      shape: forma,
      child: InkWell(
        customBorder: forma,
        onTap: cargando ? null : alPulsar,
        child: Container(
          constraints: BoxConstraints(minHeight: alto ?? (pequeno ? 36 : 46), minWidth: soloIcono ? (alto ?? 40) : 0),
          padding: EdgeInsets.symmetric(horizontal: soloIcono ? 0 : (pequeno ? 14 : 22), vertical: bloque ? 8 : 0),
          alignment: Alignment.center,
          child: contenido,
        ),
      ),
    );
    if (tipo == TipoBoton.punteado) boton = CustomPaint(foregroundPainter: _Punteado.caja(Colores.linea2, radio), child: boton);
    if (soloIcono) boton = Tooltip(message: texto, child: boton);
    return bloque ? SizedBox(width: double.infinity, child: boton) : boton;
  }
}

/// `.chip`: filtro o selector (tipo de documento, tipo de auditoría).
class Ficha extends StatelessWidget {
  final String texto;
  final bool seleccionada;
  final VoidCallback alPulsar;

  /// El texto se reduce si no cabe (fichas que reparten el ancho de una fila).
  final bool encoger;
  const Ficha(this.texto, {super.key, required this.seleccionada, required this.alPulsar, this.encoger = false});

  Widget _textoFicha() =>
      Text(texto, maxLines: 1, style: TextStyle(fontSize: 13, height: 1.2, color: seleccionada ? Colores.acento2 : Colores.texto2));

  @override
  Widget build(BuildContext context) {
    final forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radios.sm),
      side: BorderSide(color: seleccionada ? Colores.acentoLinea : Colores.linea2),
    );
    return Semantics(
      button: true,
      selected: seleccionada,
      child: Material(
        color: seleccionada ? Colores.acentoSuave : Colores.superficie,
        shape: forma,
        child: InkWell(
          customBorder: forma,
          onTap: alPulsar,
          child: Container(
            height: 36,
            padding: EdgeInsets.symmetric(horizontal: encoger ? 8 : 14),
            alignment: Alignment.center,
            child: encoger ? FittedBox(fit: BoxFit.scaleDown, child: _textoFicha()) : _textoFicha(),
          ),
        ),
      ),
    );
  }
}

/// Fila de fichas desplazable en horizontal (`.chips`).
class FilaFichas extends StatelessWidget {
  final List<Widget> fichas;
  const FilaFichas(this.fichas, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final (i, f) in fichas.indexed) ...[if (i > 0) const SizedBox(width: 8), f],
          ]),
        ),
      );
}
