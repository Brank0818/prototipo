part of '../comunes.dart';

// ---------------------------------------------------------------------------
// Piezas reutilizables
// ---------------------------------------------------------------------------

/// `.section-head`: título a la izquierda y extra (contador) a la derecha.
class Seccion extends StatelessWidget {
  final String titulo;
  final Widget? extra;
  final double arriba;
  const Seccion(this.titulo, {super.key, this.extra, this.arriba = 0});

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: arriba, bottom: 14),
        child: Row(children: [
          Expanded(child: Text(titulo, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w400))),
          if (extra != null) ...[const SizedBox(width: 10), extra!],
        ]),
      );
}

/// `.sub-head`
class SubTitulo extends StatelessWidget {
  final String texto;
  const SubTitulo(this.texto, {super.key});
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(top: 22, bottom: 12), child: Text(texto, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w400)));
}

/// `.count-pill`
class Contador extends StatelessWidget {
  final int n;
  const Contador(this.n, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 26),
        height: 22,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        alignment: Alignment.center,
        child: Text('$n', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, height: 1)),
      );
}

/// `.tag`: etiqueta de estado con punto (verde por defecto).
/// Los colores se toman de la paleta al construir (cambian con el modo claro).
class Etiqueta extends StatelessWidget {
  final String texto;
  final Color? _color;
  final Color? _fondo;
  final bool punto;
  final _TonoEtiqueta _tono;
  const Etiqueta(this.texto, {super.key, this._color, this._fondo, this.punto = true}) : _tono = _TonoEtiqueta.verde;

  /// `.tag-dark`: lavanda, sin punto.
  const Etiqueta.oscura(this.texto, {super.key})
      : _color = null,
        _fondo = null,
        punto = false,
        _tono = _TonoEtiqueta.oscura;

  /// `.tag-debt`
  const Etiqueta.deuda(this.texto, {super.key})
      : _color = null,
        _fondo = null,
        punto = true,
        _tono = _TonoEtiqueta.deuda;

  /// `.tag-muted`
  const Etiqueta.apagada(this.texto, {super.key})
      : _color = null,
        _fondo = null,
        punto = true,
        _tono = _TonoEtiqueta.apagada;

  const Etiqueta.roja(this.texto, {super.key})
      : _color = null,
        _fondo = null,
        punto = true,
        _tono = _TonoEtiqueta.roja;

  Color get color =>
      _color ??
      switch (_tono) {
        _TonoEtiqueta.verde => Colores.verde,
        _TonoEtiqueta.oscura => Colores.acentoTinta,
        _TonoEtiqueta.deuda => Colores.texto2,
        _TonoEtiqueta.apagada => Colores.apagado,
        _TonoEtiqueta.roja => Colores.rojo,
      };

  Color get fondo =>
      _fondo ??
      switch (_tono) {
        _TonoEtiqueta.verde => Colores.verdeSuave,
        _TonoEtiqueta.oscura => Colores.acento,
        _TonoEtiqueta.deuda || _TonoEtiqueta.apagada => Colores.superficie3,
        _TonoEtiqueta.roja => Colores.rojoSuave,
      };

  @override
  Widget build(BuildContext context) => Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(7)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (punto) ...[
            Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(texto,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, height: 1.2, color: color, fontWeight: FontWeight.w500)),
          ),
        ]),
      );
}

/// Punto ámbar de «Sin enviar»: registrado sin conexión, aún no llegó al servidor (lista y detalle de clientes).
class PuntoPendiente extends StatelessWidget {
  const PuntoPendiente({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Sin enviar',
        child: Container(width: 8, height: 8, decoration: BoxDecoration(color: Colores.ambar, shape: BoxShape.circle)),
      );
}

/// `.card`
class Tarjeta extends StatelessWidget {
  final Widget child;
  final bool anillo;
  final EdgeInsetsGeometry relleno;
  const Tarjeta({super.key, required this.child, this.anillo = false, this.relleno = const EdgeInsets.all(18)});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colores.superficie, borderRadius: BorderRadius.circular(Radios.xl), border: Border.all(color: Colores.linea)),
        child: anillo
            ? Stack(children: [
                const Positioned(right: -90, top: -110, child: AnilloDeco()),
                Padding(padding: relleno, child: child),
              ])
            : Padding(padding: relleno, child: child),
      );
}

/// `.deco-ring`: resplandor violeta decorativo.
class AnilloDeco extends StatelessWidget {
  final bool claro;
  const AnilloDeco({super.key, this.claro = false});
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: 220,
          height: 220,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: claro ? const [Color(0x59B6A8FF), Color(0x00B6A8FF)] : const [Color(0x387C64FF), Color(0x007C64FF)],
              stops: const [0, 0.7],
            ),
          ),
        ),
      );
}

/// Degradado radial elíptico como `radial-gradient(rx% ry% at cx% cy%, color 0%, transparent fin%)`.
RadialGradient brilloRadial(Color color, {required double cx, required double cy, double rx = 1.2, double ry = 0.9, double fin = 0.6}) =>
    RadialGradient(radius: 0.5, colors: [color, color.withAlpha(0)], stops: [0, fin], transform: _Elipse(cx, cy, rx, ry));

class _Elipse extends GradientTransform {
  final double cx, cy, rx, ry;
  const _Elipse(this.cx, this.cy, this.rx, this.ry);

  @override
  Matrix4 transform(Rect b, {TextDirection? textDirection}) {
    // El degradado base es un círculo de radio s centrado en la caja: se lleva a la elipse pedida.
    final s = b.shortestSide / 2;
    final sx = rx * b.width / s, sy = ry * b.height / s;
    final tx = b.left + cx * b.width, ty = b.top + cy * b.height;
    return Matrix4(sx, 0, 0, 0, 0, sy, 0, 0, 0, 0, 1, 0, tx - sx * b.center.dx, ty - sy * b.center.dy, 0, 1);
  }
}

/// Fondo `--hero` / `--hero-soft`: degradado vertical violeta con brillo abajo a la derecha.
class FondoHeroe extends StatelessWidget {
  final bool suave;
  final double radio;
  final Color borde;
  final EdgeInsetsGeometry relleno;
  final Widget child;
  const FondoHeroe({super.key, required this.child, this.suave = false, this.radio = Radios.xl, this.borde = const Color(0x4DB6A8FF), this.relleno = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: suave ? Colores.heroeSuave : Colores.heroe,
          borderRadius: BorderRadius.circular(radio),
          border: Border.all(color: borde),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: suave
                ? brilloRadial(Colores.heroeSuaveBrillo, cx: 0.85, cy: 1.2)
                : brilloRadial(Colores.heroeBrillo, cx: 0.85, cy: 1.1),
          ),
          child: Padding(padding: relleno, child: child),
        ),
      );
}

/// `.empty`
class EstadoVacio extends StatelessWidget {
  final List<Forma> icono;
  final String titulo;
  final String mensaje;
  final Widget? accion;
  const EstadoVacio({super.key, required this.icono, required this.titulo, this.mensaje = '', this.accion});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 30),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: Colores.superficie2, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colores.linea2)),
            child: Center(child: Icono(icono, tamano: 24, color: Colores.acento)),
          ),
          const SizedBox(height: 14),
          Text(titulo, style: const TextStyle(fontWeight: FontWeight.w500), textAlign: TextAlign.center),
          if (mensaje.isNotEmpty) ...[
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Text(mensaje, style: TextStyle(fontSize: 13.5, color: Colores.texto2), textAlign: TextAlign.center),
            ),
          ],
          if (accion != null) ...[const SizedBox(height: 18), accion!],
        ]),
      );
}

/// `.muted-note`
class NotaApagada extends StatelessWidget {
  final String texto;
  const NotaApagada(this.texto, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 4, 2, 8),
        child: Text(texto, style: TextStyle(fontSize: 13.5, color: Colores.texto2)),
      );
}

enum _TonoEtiqueta { verde, oscura, deuda, apagada, roja }

/// `.hint`: icono y texto secundario.
class Pista extends StatelessWidget {
  final List<Forma> icono;
  final String texto;
  final Color? color;
  const Pista(this.icono, this.texto, {super.key, this.color});
  @override
  Widget build(BuildContext context) {
    final c = color ?? Colores.texto2;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: Icono(icono, tamano: 17, color: c)),
        const SizedBox(width: 8),
        Expanded(child: Text(texto, style: TextStyle(fontSize: 13, color: c))),
      ]),
    );
  }
}

/// `.form-alert`: recuadro rojo con el error general del formulario.
class AlertaFormulario extends StatelessWidget {
  final String texto;
  final Color? color;
  final Color? fondo;
  final List<Forma> icono;
  const AlertaFormulario(this.texto, {super.key, this.color, this.fondo, this.icono = Ic.alert});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 6, bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
            color: fondo ?? Colores.rojoSuave, borderRadius: BorderRadius.circular(Radios.md), border: Border.all(color: (color ?? Colores.rojo).withAlpha(0x66))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: Icono(icono, tamano: 19, color: color ?? Colores.rojo)),
          const SizedBox(width: 10),
          Expanded(child: Text(texto, style: const TextStyle(fontSize: 13.5))),
        ]),
      );
}

/// Iniciales del cliente en un cuadro de color (`.cc-avatar`).
class AvatarCliente extends StatelessWidget {
  final String nombre;
  final bool apagado;
  const AvatarCliente(this.nombre, {super.key, this.apagado = false});

  static String iniciales(String nombre) {
    final letras = nombre.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w.characters.first).join().toUpperCase();
    return letras.isEmpty ? '?' : letras;
  }

  @override
  Widget build(BuildContext context) => Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: apagado ? Colores.superficie3 : Colores.acento, borderRadius: BorderRadius.circular(11)),
        child: Text(iniciales(nombre),
            style: TextStyle(fontSize: 13, height: 1, fontWeight: FontWeight.w600, letterSpacing: 0.26, color: apagado ? Colores.texto2 : Colores.acentoTinta)),
      );
}

/// `.avatar`: círculo con borde fino e icono de usuario lavanda.
class AvatarUsuario extends StatelessWidget {
  final double tamano;
  final List<Forma> icono;
  final Color? color;
  const AvatarUsuario({super.key, this.tamano = 40, this.icono = Ic.user, this.color});
  @override
  Widget build(BuildContext context) => Container(
        width: tamano,
        height: tamano,
        decoration: BoxDecoration(color: Colores.superficie2, shape: BoxShape.circle, border: Border.all(color: Colores.linea2)),
        child: Center(child: Icono(icono, tamano: tamano >= 60 ? 30 : tamano / 2, color: color ?? Colores.acento)),
      );
}

/// `.row-check`: círculo verde con visto.
class MarcaSaldado extends StatelessWidget {
  const MarcaSaldado({super.key});
  @override
  Widget build(BuildContext context) => Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(color: Colores.verde, shape: BoxShape.circle),
        child: Center(child: Icono(Ic.check, tamano: 14, grosor: 2.6, color: Colores.fondo)),
      );
}

/// `.mov-ico` / `.tile-ico`: icono del concepto con insignia de signo
/// (verde = suma deuda, rojo = paga o devuelve).
class IconoConcepto extends StatelessWidget {
  final Concepto concepto;
  final double tamano;
  final bool seleccionado;
  final Color? fondoInsignia;
  const IconoConcepto(this.concepto, {super.key, this.tamano = 36, this.seleccionado = false, this.fondoInsignia});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: tamano,
        height: tamano,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(color: seleccionado ? Colores.acento : Colores.superficie3, borderRadius: BorderRadius.circular(10)),
              child: Center(
                child: Icono(concepto.esDinero ? Ic.cash : Ic.cylinder,
                    tamano: tamano > 36 ? 18 : (tamano < 32 ? 15 : 17), color: seleccionado ? Colores.acentoTinta : Colores.texto),
              ),
            ),
          ),
          Positioned(
            right: tamano < 32 ? -4 : -5,
            top: tamano < 32 ? -4 : -5,
            child: Container(
              width: tamano < 32 ? 14 : 17,
              height: tamano < 32 ? 14 : 17,
              decoration: BoxDecoration(
                color: concepto.esDeuda ? Colores.verde : Colores.rojo,
                shape: BoxShape.circle,
                border: Border.all(color: fondoInsignia ?? Colores.superficie, width: 2),
              ),
              child: Center(
                child: Text(concepto.esDeuda ? '+' : '−',
                    style: TextStyle(fontSize: tamano < 32 ? 10 : 12, height: 1, fontWeight: FontWeight.w600, color: concepto.esDeuda ? Colors.white : Colores.fondo)),
              ),
            ),
          ),
        ]),
      );
}

/// Concepto de un movimiento (`.mov-line`): icono, nombre y valor (verde = deuda, rojo = pago o entrega).
/// Lo usan el historial de deudas y la auditoría.
class FilaConcepto extends StatelessWidget {
  final Detalle d;

  /// Con el icono del concepto; sin él, la etiqueta empieza con un guion («- Debe efectivo»).
  final bool icono;
  const FilaConcepto(this.d, {super.key, this.icono = true});
  @override
  Widget build(BuildContext context) => Row(children: [
        if (icono) ...[IconoConcepto(d.info), const SizedBox(width: 12)],
        Expanded(child: Text(icono ? d.info.etiqueta : '- ${d.info.etiqueta}', style: TextStyle(fontSize: 13.5, color: Colores.texto2))),
        const SizedBox(width: 12),
        Text(valorDetalle(d), style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: d.info.esDeuda ? Colores.verde : Colores.rojo)),
      ]);
}

/// Fichas de balones pendientes (`.cyl-chip`): solo los tipos con saldo distinto de cero.
class FichasBalones extends StatelessWidget {
  final Saldo saldo;

  /// Fichas que van antes, en la misma fila (p. ej. «Sin enviar»).
  final List<Widget> antes;

  /// Todas las fichas en una fila, sin saltos (quien la usa decide cómo reducirla si no cabe).
  final bool unaFila;

  /// Sobre un [FondoHeroe]: fondos translúcidos del color del texto, que dejan ver el degradado.
  final bool sobreHeroe;

  /// Muestra los tres tipos de balón aunque alguno esté en cero (saldo de un movimiento).
  final bool ceros;
  const FichasBalones(this.saldo, {super.key, this.antes = const [], this.unaFila = false, this.sobreHeroe = false, this.ceros = false});

  @override
  Widget build(BuildContext context) {
    final fichas = <Widget>[
        ...antes,
        for (final b in balones)
          if (ceros || saldo.balones[b.id] != 0)
            Container(
              height: 26,
              padding: const EdgeInsets.only(left: 3, right: 9),
              decoration: BoxDecoration(color: sobreHeroe ? Colores.texto.withAlpha(0x14) : Colores.superficie3, borderRadius: BorderRadius.circular(8)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  constraints: const BoxConstraints(minWidth: 20),
                  height: 20,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: sobreHeroe ? Colores.texto.withAlpha(0x1F) : Colores.superficie2, borderRadius: BorderRadius.circular(6)),
                  child: Text('${saldo.balones[b.id]}', style: TextStyle(fontSize: 11.5, height: 1, fontWeight: FontWeight.w500, color: Colores.texto2)),
                ),
                const SizedBox(width: 6),
                Text(b.etiqueta, style: TextStyle(fontSize: 11.5, height: 1.2, color: Colores.texto2)),
              ]),
            ),
      ];
    if (!unaFila) return Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: fichas);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < fichas.length; i++) ...[if (i > 0) const SizedBox(width: 6), fichas[i]],
    ]);
  }
}

/// Antigüedad que se actualiza sola cada 30 s («hace 3 días»).
class Antiguedad extends StatefulWidget {
  final DateTime desde;
  final TextStyle? estilo;
  const Antiguedad(this.desde, {super.key, this.estilo});
  @override
  State<Antiguedad> createState() => _AntiguedadState();
}

class _AntiguedadState extends State<Antiguedad> {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(antiguedad(widget.desde), style: widget.estilo, maxLines: 1, overflow: TextOverflow.ellipsis);
}

/// Separador `1px dashed var(--line-2)`.
class LineaPunteada extends StatelessWidget {
  final Color? color;
  final bool vertical;
  const LineaPunteada({super.key, this.color, this.vertical = false});
  @override
  Widget build(BuildContext context) => CustomPaint(
        size: vertical ? const Size(1, double.infinity) : const Size(double.infinity, 1),
        painter: _Punteado(color ?? Colores.linea2, vertical: vertical),
      );
}

class _Punteado extends CustomPainter {
  final Color color;
  final bool vertical;
  final RRect? Function(Size)? caja;
  _Punteado(this.color, {this.vertical = false}) : caja = null;
  _Punteado.caja(this.color, double radio)
      : vertical = false,
        caja = ((s) => RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(radio)).deflate(0.5));

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    final ruta = Path();
    final r = caja?.call(size);
    if (r != null) {
      ruta.addRRect(r);
    } else if (vertical) {
      ruta
        ..moveTo(0.5, 0)
        ..lineTo(0.5, size.height);
    } else {
      ruta
        ..moveTo(0, 0.5)
        ..lineTo(size.width, 0.5);
    }
    for (final m in ruta.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, math.min(d + 4, m.length)), p);
      }
    }
  }

  @override
  bool shouldRepaint(_Punteado old) => old.color != color;
}

/// Lista con separadores punteados entre elementos (`.mov`, `.rank-row`, `.audit-item`).
class ListaPunteada extends StatelessWidget {
  final List<Widget> hijos;
  const ListaPunteada(this.hijos, {super.key});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, h) in hijos.indexed) ...[if (i > 0) const LineaPunteada(), h],
      ]);
}

/// `.stat-rows`: etiqueta a la izquierda, cifra fina a la derecha, separadas por líneas punteadas.
class FilasEstadistica extends StatelessWidget {
  final List<(String, String)> filas;
  const FilasEstadistica(this.filas, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (etiqueta, valor) in filas) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 11),
              child: Row(
                  // El sobrante de la etiqueta (Flexible) va entre ambos textos: el valor queda pegado a la derecha.
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                Flexible(child: Text(etiqueta, style: TextStyle(fontSize: 13.5, color: Colores.texto2))),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(valor,
                      textAlign: TextAlign.right,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: valor.length > 14 ? 14 : 18, fontWeight: FontWeight.w300)),
                ),
              ]),
            ),
            const LineaPunteada(),
          ],
        ]),
      );
}
