/// Formato de dinero, fechas y textos (equivale a js/utils.js del prototipo).
library;

const meses = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
const mesesCortos = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const diasCortos = ['LUN', 'MAR', 'MIÉ', 'JUE', 'VIE', 'SÁB', 'DOM'];

String dosDigitos(int n) => n.toString().padLeft(2, '0');

String plural(int n, String uno, String varios) => '$n ${n == 1 ? uno : varios}';

/// Texto sin tildes y en minúsculas, para búsquedas.
String normalizar(String? s) {
  const desde = 'áàäâãéèëêíìïîóòöôõúùüûñçÁÀÄÂÃÉÈËÊÍÌÏÎÓÒÖÔÕÚÙÜÛÑÇ';
  const hacia = 'aaaaaeeeeiiiiooooouuuuncAAAAAEEEEIIIIOOOOOUUUUNC';
  final buf = StringBuffer();
  for (final r in (s ?? '').runes) {
    final c = String.fromCharCode(r);
    final i = desde.indexOf(c);
    buf.write(i >= 0 ? hacia[i] : c);
  }
  return buf.toString().toLowerCase().trim();
}

/// Mayúsculas para nombres de clientes (con ñ y tildes).
String mayusculas(String s) => s.toUpperCase();

/* ---------- Dinero (en céntimos para evitar errores de coma flotante) ---------- */

/// 123456 → "S/ 1,234.56" (formato es-PE).
String formatoSoles(int centimos) {
  final signo = centimos < 0 ? '− ' : '';
  final abs = centimos.abs();
  final enteros = (abs ~/ 100).toString();
  final buf = StringBuffer();
  for (var i = 0; i < enteros.length; i++) {
    if (i > 0 && (enteros.length - i) % 3 == 0) buf.write(',');
    buf.write(enteros[i]);
  }
  return '${signo}S/ $buf.${dosDigitos(abs % 100)}';
}

/// Convierte "50", "50.5" o "50,50" en céntimos. Devuelve null si no es válido.
int? leerSoles(String? texto) {
  final s = (texto ?? '').trim().replaceFirst(',', '.');
  final m = RegExp(r'^(\d{1,9})(?:\.(\d{1,2}))?$').firstMatch(s);
  if (m == null) return null;
  final dec = (m.group(2) ?? '').padRight(2, '0');
  return int.parse(m.group(1)!) * 100 + int.parse(dec);
}

/// Céntimos → texto editable ("12.50").
String solesEditable(int centimos) => '${centimos ~/ 100}.${dosDigitos(centimos % 100)}';

/* ---------- Fechas (siempre en hora local del dispositivo) ---------- */

String formatoFecha(DateTime d) {
  final l = d.toLocal();
  return '${l.day} ${mesesCortos[l.month - 1]} ${l.year}';
}

String formatoHora(DateTime d) {
  final l = d.toLocal();
  return '${dosDigitos(l.hour)}:${dosDigitos(l.minute)}';
}

String formatoFechaHora(DateTime d) => '${formatoFecha(d)} · ${formatoHora(d)}';

String fechaLarga(DateTime d) {
  final l = d.toLocal();
  final dia = dias[l.weekday - 1];
  return '${dia[0].toUpperCase()}${dia.substring(1)}, ${l.day} de ${meses[l.month - 1]}';
}

String claveDia(DateTime d) {
  final l = d.toLocal();
  return '${l.year}-${dosDigitos(l.month)}-${dosDigitos(l.day)}';
}

class _Diferencia {
  final int anios, meses, dias;
  const _Diferencia(this.anios, this.meses, this.dias);
}

int _diasDelMes(int anio, int mes) => DateTime(anio, mes + 1, 0).day;

/// Diferencia de calendario (años, meses, días) entre dos fechas.
_Diferencia _diferencia(DateTime desde, DateTime hasta) {
  var a = hasta.year - desde.year;
  var m = hasta.month - desde.month;
  var d = hasta.day - desde.day;
  final segDesde = desde.hour * 3600 + desde.minute * 60 + desde.second;
  final segHasta = hasta.hour * 3600 + hasta.minute * 60 + hasta.second;
  if (segHasta < segDesde) d -= 1;
  if (d < 0) {
    m -= 1;
    d += _diasDelMes(hasta.year, hasta.month - 1);
  }
  if (m < 0) {
    a -= 1;
    m += 12;
  }
  return _Diferencia(a, m, d);
}

String _unir(String a, String b) => b.isEmpty ? a : '$a y $b';

/// Antigüedad legible: "3 días", "2 semanas", "1 mes y 5 días", "1 año y 2 meses".
String antiguedad(DateTime desde, [DateTime? ahora]) {
  final from = desde.toLocal();
  final to = (ahora ?? DateTime.now()).toLocal();
  final ms = to.difference(from).inMilliseconds;
  final minutos = (ms < 0 ? 0 : ms) ~/ 60000;
  if (minutos < 1) return 'Recién iniciado';
  if (minutos < 60) return plural(minutos, 'minuto', 'minutos');
  final horas = minutos ~/ 60;
  if (horas < 24) return plural(horas, 'hora', 'horas');

  final dif = _diferencia(from, to);
  if (dif.anios > 0) return _unir(plural(dif.anios, 'año', 'años'), dif.meses > 0 ? plural(dif.meses, 'mes', 'meses') : '');
  if (dif.meses > 0) return _unir(plural(dif.meses, 'mes', 'meses'), dif.dias > 0 ? plural(dif.dias, 'día', 'días') : '');
  final total = dif.dias < 1 ? 1 : dif.dias;
  if (total >= 7) {
    final semanas = total ~/ 7;
    final resto = total % 7;
    return _unir(plural(semanas, 'semana', 'semanas'), resto > 0 ? plural(resto, 'día', 'días') : '');
  }
  return plural(total, 'día', 'días');
}

/// Duración entre dos fechas (para deudas saldadas).
String duracion(DateTime desde, DateTime hasta) {
  final texto = antiguedad(desde, hasta);
  return texto == 'Recién iniciado' ? 'Menos de 1 minuto' : texto;
}
