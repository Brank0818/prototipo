import 'package:material_ui/material_ui.dart';

/// Iconos lineales del prototipo web (`js/icons.js`): rejilla de 24 × 24 y trazo fino de 1.7.
/// Cada icono es una lista de formas SVG; [Icono] las dibuja con el color del texto.

sealed class Forma {
  const Forma();
}

/// `<path d="…">`
class Trazo extends Forma {
  final String d;
  const Trazo(this.d);
}

/// `<circle>`; [relleno] para los puntos macizos (menú kebab).
class Circulo extends Forma {
  final double cx, cy, r;
  final bool relleno;
  const Circulo(this.cx, this.cy, this.r, {this.relleno = false});
}

/// `<rect>`
class Rect24 extends Forma {
  final double x, y, w, h, rx;
  const Rect24(this.x, this.y, this.w, this.h, [this.rx = 0]);
}

/// `<ellipse>`
class Elipse24 extends Forma {
  final double cx, cy, rx, ry;
  const Elipse24(this.cx, this.cy, this.rx, this.ry);
}

abstract final class Ic {
  static const user = [Circulo(12, 12, 9.5), Circulo(12, 10, 3.2), Trazo('M6.3 18.3c1.3-2.1 3.3-3.2 5.7-3.2s4.4 1.1 5.7 3.2')];
  static const kebab = [Circulo(12, 5.5, 1.8, relleno: true), Circulo(12, 12, 1.8, relleno: true), Circulo(12, 18.5, 1.8, relleno: true)];
  static const back = [Trazo('M19 12H5'), Trazo('M11 6l-6 6 6 6')];
  static const arrowRight = [Trazo('M4 12h16'), Trazo('M14 6l6 6-6 6')];
  static const search = [Circulo(11, 11, 6.5), Trazo('M20 20l-4.2-4.2')];
  static const plus = [Trazo('M12 5v14'), Trazo('M5 12h14')];
  static const minus = [Trazo('M5 12h14')];
  static const close = [Trazo('M6 6l12 12'), Trazo('M18 6L6 18')];
  static const check = [Trazo('M4.5 12.5l4.8 4.8L19.5 7')];
  static const chevronDown = [Trazo('M6 9l6 6 6-6')];
  static const chevronRight = [Trazo('M9 6l6 6-6 6')];
  static const users = [
    Circulo(9, 8, 3.4),
    Trazo('M2.8 19.5c.8-3.2 3.3-5 6.2-5s5.4 1.8 6.2 5'),
    Trazo('M15.6 4.8a3.4 3.4 0 010 6.4'),
    Trazo('M18 14.6c1.7.7 2.8 2.3 3.2 4.9'),
  ];
  static const chart = [Trazo('M4 20h16'), Trazo('M7 16.5v-5'), Trazo('M12 16.5V6'), Trazo('M17 16.5v-8')];
  static const audit = [Rect24(5, 4.5, 14, 16.5, 2.5), Trazo('M9 3h6v3H9z'), Trazo('M8.8 11h6.4'), Trazo('M8.8 14.5h6.4'), Trazo('M8.8 18h3.6')];
  static const sliders = [
    Trazo('M6 4v5'),
    Trazo('M6 13v7'),
    Trazo('M12 4v11'),
    Trazo('M12 19v1'),
    Trazo('M18 4v2'),
    Trazo('M18 10v10'),
    Trazo('M4 11h4'),
    Trazo('M10 17h4'),
    Trazo('M16 8h4'),
  ];
  static const pencil = [Trazo('M4 20h4.2L19 9.2 14.8 5 4 15.8z'), Trazo('M12.8 7l4.2 4.2')];
  static const cylinder = [
    Trazo('M9 5.5V3.8c0-.7.5-1.3 1.2-1.3h3.6c.7 0 1.2.6 1.2 1.3v1.7'),
    Rect24(5.5, 5.5, 13, 15.5, 5),
    Trazo('M5.5 11h13'),
    Trazo('M5.5 15.5h13'),
  ];
  /// Movimiento: dos flechas en sentidos opuestos (algo que se debe y algo que se devuelve).
  static const movimiento = [Trazo('M4 8h14'), Trazo('M14.5 4.5L18 8l-3.5 3.5'), Trazo('M20 16H6'), Trazo('M9.5 12.5L6 16l3.5 3.5')];
  static const cash = [Rect24(2.5, 6, 19, 12, 3), Circulo(12, 12, 2.7), Trazo('M6 9.5v.01'), Trazo('M18 14.5v.01')];
  static const clock = [Circulo(12, 12, 8.5), Trazo('M12 7.5V12l3 2')];
  static const trash = [
    Trazo('M4.5 7h15'),
    Trazo('M10 3.8h4'),
    Trazo('M6.8 7l.9 12.2c.1.8.7 1.3 1.5 1.3h5.6c.8 0 1.4-.5 1.5-1.3L17.2 7'),
    Trazo('M10.2 11v5.5'),
    Trazo('M13.8 11v5.5'),
  ];
  static const logout = [Trazo('M10 4H7a2.5 2.5 0 00-2.5 2.5v11A2.5 2.5 0 007 20h3'), Trazo('M15 8l4 4-4 4'), Trazo('M19 12H9.5')];
  static const power = [Trazo('M12 3.5v7.5'), Trazo('M7.2 6.6a7.5 7.5 0 109.6 0')];
  static const history = [Trazo('M3.8 12a8.2 8.2 0 102.4-5.8'), Trazo('M3.5 3.8v4h4'), Trazo('M12 8v4l2.8 1.8')];
  static const file = [
    Trazo('M7 2.8h7l5 5v11.7c0 .9-.7 1.6-1.6 1.6H7c-.9 0-1.6-.7-1.6-1.6V4.4c0-.9.7-1.6 1.6-1.6z'),
    Trazo('M14 2.8v5h5'),
    Trazo('M9 13h6'),
    Trazo('M9 16.5h4'),
  ];
  static const alert = [Circulo(12, 12, 8.5), Trazo('M12 7.6v5.2'), Trazo('M12 16.2v.01')];
  static const info = [Circulo(12, 12, 8.5), Trazo('M12 11v5'), Trazo('M12 7.8v.01')];
  static const refresh = [
    Trazo('M4.5 12a7.5 7.5 0 0113-5.1L19.5 9'),
    Trazo('M19.5 4.5V9H15'),
    Trazo('M19.5 12a7.5 7.5 0 01-13 5.1L4.5 15'),
    Trazo('M4.5 19.5V15H9'),
  ];
  static const phone = [Trazo('M5.5 3.5h3l1.7 4.4-2.1 1.4a10.5 10.5 0 006.6 6.6l1.4-2.1 4.4 1.7v3c0 1-.8 1.8-1.8 1.8A15.9 15.9 0 013.7 5.3c0-1 .8-1.8 1.8-1.8z')];
  static const pin = [Trazo('M12 21s-6.5-5.8-6.5-11a6.5 6.5 0 0113 0c0 5.2-6.5 11-6.5 11z'), Circulo(12, 10, 2.3)];
  static const idcard = [
    Rect24(2.8, 5, 18.4, 14, 2.6),
    Circulo(8.8, 11, 2),
    Trazo('M5.8 16c.6-1.3 1.6-2 3-2s2.4.7 3 2'),
    Trazo('M14.5 10h3.6'),
    Trazo('M14.5 13.5h3.6'),
  ];
  static const lock = [Rect24(5, 10.5, 14, 10, 2.6), Trazo('M8 10.5V8a4 4 0 018 0v2.5')];
  static const note = [Trazo('M5 4.5h14v10l-5 5H5z'), Trazo('M14 19.5v-5h5'), Trazo('M8.5 9h7'), Trazo('M8.5 12.5h4')];
  static const database = [
    Elipse24(12, 6, 7, 2.8),
    Trazo('M5 6v12c0 1.5 3.1 2.8 7 2.8s7-1.3 7-2.8V6'),
    Trazo('M5 12c0 1.5 3.1 2.8 7 2.8s7-1.3 7-2.8'),
  ];
  static const login = [Trazo('M14 4h3a2.5 2.5 0 012.5 2.5v11A2.5 2.5 0 0117 20h-3'), Trazo('M9 8l4 4-4 4'), Trazo('M13 12H3.5')];

  // Iconos propios de la app Android, dibujados con el mismo trazo.
  static const bell = [Trazo('M6 16.5V11a6 6 0 0112 0v5.5l1.6 2.2H4.4z'), Trazo('M10 21a2.2 2.2 0 004 0')];
  static const cloudOff = [Trazo('M8.5 7.6A5.5 5.5 0 0117.6 10.6 4 4 0 0119 18.3'), Trazo('M15.5 18.5H7a4.5 4.5 0 01-1.3-8.8'), Trazo('M3.5 3.5l17 17')];
  static const cloudUp = [Trazo('M8 18.5H7a4.5 4.5 0 01-.1-9 5.5 5.5 0 0110.7 1 4 4 0 01-.6 8H16'), Trazo('M12 20.5v-7'), Trazo('M9.2 16.2L12 13.4l2.8 2.8')];
  static const server = [Rect24(3.5, 4, 17, 7, 2.2), Rect24(3.5, 13, 17, 7, 2.2), Trazo('M7.5 7.5v.01'), Trazo('M7.5 16.5v.01')];
  static const shield = [Trazo('M12 3l7.5 3v5.5c0 4.5-3.1 8-7.5 9.5-4.4-1.5-7.5-5-7.5-9.5V6z'), Trazo('M9 12l2.2 2.2L15.5 10')];
  static const warning = [Trazo('M10.3 4.4L2.9 17.5A2 2 0 004.6 20.5h14.8a2 2 0 001.7-3L13.7 4.4a2 2 0 00-3.4 0z'), Trazo('M12 9.5v4.2'), Trazo('M12 17v.01')];
  static const listCheck = [Trazo('M4 7l1.6 1.6L8.6 5.6'), Trazo('M11.5 7.2h8.5'), Trazo('M4 15l1.6 1.6 3-3'), Trazo('M11.5 15.2h8.5')];
  static const hourglass = [Trazo('M7 3.5h10'), Trazo('M7 20.5h10'), Trazo('M8 3.5c0 4.2 8 4.8 8 8.5s-8 4.3-8 8.5'), Trazo('M16 3.5c0 4.2-8 4.8-8 8.5s8 4.3 8 8.5')];
  static const sun = [
    Circulo(12, 12, 4),
    Trazo('M12 2.5v2'),
    Trazo('M12 19.5v2'),
    Trazo('M2.5 12h2'),
    Trazo('M19.5 12h2'),
    Trazo('M5.3 5.3l1.4 1.4'),
    Trazo('M17.3 17.3l1.4 1.4'),
    Trazo('M5.3 18.7l1.4-1.4'),
    Trazo('M17.3 6.7l1.4-1.4'),
  ];
  static const moon = [Trazo('M20.5 13.5A8.5 8.5 0 1110.5 3.5a6.5 6.5 0 0010 10z')];
  static const eye = [Trazo('M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z'), Circulo(12, 12, 3)];
  static const eyeOff = [Trazo('M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z'), Circulo(12, 12, 3), Trazo('M4 4l16 16')];
  static const printer = [
    Trazo('M7 9V3.5h10V9'),
    Trazo('M7 17.5H5.5a2 2 0 01-2-2V11a2 2 0 012-2h13a2 2 0 012 2v4.5a2 2 0 01-2 2H17'),
    Rect24(7, 14, 10, 6.5, 1),
  ];
  static const download = [Trazo('M12 3.5v11'), Trazo('M7.5 10.5L12 15l4.5-4.5'), Trazo('M4.5 15.5v2.5a2 2 0 002 2h11a2 2 0 002-2v-2.5')];
}

/// Icono lineal del prototipo. El color por defecto es el del [IconTheme].
class Icono extends StatelessWidget {
  final List<Forma> formas;
  final double tamano;
  final Color? color;
  final double grosor;
  const Icono(this.formas, {super.key, this.tamano = 20, this.color, this.grosor = 1.7});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CustomPaint(
          size: Size.square(tamano),
          painter: _PintorIcono(formas, color ?? IconTheme.of(context).color ?? const Color(0xFFF4F4F6), grosor),
        ),
      );
}

class _PintorIcono extends CustomPainter {
  final List<Forma> formas;
  final Color color;
  final double grosor;
  _PintorIcono(this.formas, this.color, this.grosor);

  static final _cache = <String, Path>{};

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24);
    final trazo = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = grosor
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    final relleno = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    for (final f in formas) {
      switch (f) {
        case Trazo(:final d):
          canvas.drawPath(_cache.putIfAbsent(d, () => rutaSvg(d)), trazo);
        case Circulo(:final cx, :final cy, :final r, relleno: final macizo):
          canvas.drawCircle(Offset(cx, cy), r, macizo ? relleno : trazo);
        case Rect24(:final x, :final y, :final w, :final h, :final rx):
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(rx)), trazo);
        case Elipse24(:final cx, :final cy, :final rx, :final ry):
          canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2), trazo);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PintorIcono old) => old.color != color || old.formas != formas || old.grosor != grosor;
}

/// Convierte el atributo `d` de un `<path>` SVG en un [Path] (M L H V C S Q A Z, absolutos y relativos).
Path rutaSvg(String d) {
  final l = _Lector(d);
  final p = Path();
  var x = 0.0, y = 0.0, ix = 0.0, iy = 0.0;
  double? cx2, cy2; // último punto de control (para S)
  String? cmd;
  while (true) {
    l.saltar();
    if (l.fin) break;
    if (l.esComando) {
      cmd = l.comando();
    } else if (cmd == null) {
      break;
    }
    final rel = cmd == cmd.toLowerCase();
    final ox = rel ? x : 0.0, oy = rel ? y : 0.0;
    switch (cmd.toUpperCase()) {
      case 'M':
        x = ox + l.numero();
        y = oy + l.numero();
        p.moveTo(x, y);
        ix = x;
        iy = y;
        cx2 = null;
        cmd = rel ? 'l' : 'L'; // los pares siguientes son líneas
      case 'L':
        x = ox + l.numero();
        y = oy + l.numero();
        p.lineTo(x, y);
        cx2 = null;
      case 'H':
        x = ox + l.numero();
        p.lineTo(x, y);
        cx2 = null;
      case 'V':
        y = oy + l.numero();
        p.lineTo(x, y);
        cx2 = null;
      case 'C':
        final x1 = ox + l.numero(), y1 = oy + l.numero();
        final xc = ox + l.numero(), yc = oy + l.numero();
        x = ox + l.numero();
        y = oy + l.numero();
        p.cubicTo(x1, y1, xc, yc, x, y);
        cx2 = xc;
        cy2 = yc;
      case 'S':
        final x1 = cx2 == null ? x : 2 * x - cx2;
        final y1 = cy2 == null ? y : 2 * y - cy2;
        final xc = ox + l.numero(), yc = oy + l.numero();
        x = ox + l.numero();
        y = oy + l.numero();
        p.cubicTo(x1, y1, xc, yc, x, y);
        cx2 = xc;
        cy2 = yc;
      case 'Q':
        final x1 = ox + l.numero(), y1 = oy + l.numero();
        x = ox + l.numero();
        y = oy + l.numero();
        p.quadraticBezierTo(x1, y1, x, y);
        cx2 = null;
      case 'A':
        final rx = l.numero(), ry = l.numero(), rot = l.numero();
        final grande = l.bandera(), horario = l.bandera();
        x = ox + l.numero();
        y = oy + l.numero();
        p.arcToPoint(Offset(x, y), radius: Radius.elliptical(rx, ry), rotation: rot, largeArc: grande, clockwise: horario);
        cx2 = null;
      case 'Z':
        p.close();
        x = ix;
        y = iy;
        cx2 = null;
        cmd = null;
      default:
        return p;
    }
  }
  return p;
}

class _Lector {
  final String s;
  var i = 0;
  _Lector(this.s);

  bool get fin => i >= s.length;
  bool get esComando => !fin && RegExp(r'[MmLlHhVvCcSsQqAaZz]').hasMatch(s[i]);

  void saltar() {
    while (!fin && (s[i] == ' ' || s[i] == ',' || s[i] == '\n' || s[i] == '\t')) {
      i++;
    }
  }

  String comando() => s[i++];

  bool bandera() {
    saltar();
    return s[i++] == '1';
  }

  double numero() {
    saltar();
    final inicio = i;
    if (!fin && (s[i] == '-' || s[i] == '+')) i++;
    var punto = false;
    while (!fin) {
      final c = s[i];
      if (c == '.') {
        if (punto) break;
        punto = true;
      } else if (c.codeUnitAt(0) < 48 || c.codeUnitAt(0) > 57) {
        break;
      }
      i++;
    }
    if (!fin && (s[i] == 'e' || s[i] == 'E')) {
      i++;
      if (!fin && (s[i] == '-' || s[i] == '+')) i++;
      while (!fin && s[i].codeUnitAt(0) >= 48 && s[i].codeUnitAt(0) <= 57) {
        i++;
      }
    }
    return double.parse(s.substring(inicio, i));
  }
}
