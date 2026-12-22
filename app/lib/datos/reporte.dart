import 'dart:typed_data';

import 'package:glp_dominio/glp_dominio.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Fuentes del PDF (Outfit, la de la app; se cargan de los assets o, en pruebas, de archivos).
class FuentesReporte {
  final pw.Font normal;
  final pw.Font media;
  final pw.Font negrita;
  const FuentesReporte(this.normal, this.media, this.negrita);

  factory FuentesReporte.desdeBytes(ByteData normal, ByteData media, ByteData negrita) =>
      FuentesReporte(pw.Font.ttf(normal), pw.Font.ttf(media), pw.Font.ttf(negrita));
}

const _morado = PdfColor.fromInt(0xFF6B55E0);
const _lavanda = PdfColor.fromInt(0xFFEEEBFF);
const _gris = PdfColor.fromInt(0xFF6B6B78);
const _linea = PdfColor.fromInt(0xFFDDDDE5);
const _cebra = PdfColor.fromInt(0xFFF7F7FA);

/// Nombre del archivo: reporte-deudas-AAAA-MM-DD-HHMM.pdf
String nombreReporte(DateTime fecha) {
  final l = fecha.toLocal();
  String dos(int n) => n.toString().padLeft(2, '0');
  return 'reporte-deudas-${l.year}-${dos(l.month)}-${dos(l.day)}-${dos(l.hour)}${dos(l.minute)}.pdf';
}

/// Reporte de clientes con deuda (solo administradores): tabla con cliente, balones por
/// tipo, saldo, tiempo de deuda y responsable del último movimiento (de mayor a menor tiempo de
/// deuda), con una fila de totales al final.
Future<Uint8List> generarReportePdf(
  ReporteDeudas reporte, {
  required FuentesReporte fuentes,
  required DateTime fecha,
  required String generadoPor,
  DateTime? sincronizado,
  int sinEnviar = 0,
}) async {
  final doc = pw.Document(title: 'Reporte de clientes con deuda', author: generadoPor, creator: 'GLP Control');
  final tema = pw.ThemeData.withFont(base: fuentes.normal, bold: fuentes.negrita);
  pw.TextStyle estilo(double tamano, {pw.Font? fuente, PdfColor color = PdfColors.black}) =>
      pw.TextStyle(font: fuente ?? fuentes.normal, fontSize: tamano, color: color);

  // Columnas: N°, Cliente, 5 kg, 10 kg, 45 kg, Saldo, Tiempo de deuda, Responsable.
  final anchos = <int, pw.TableColumnWidth>{
    0: const pw.FixedColumnWidth(22),
    1: const pw.FlexColumnWidth(3.2),
    for (var i = 0; i < balones.length; i++) 2 + i: const pw.FixedColumnWidth(36),
    2 + balones.length: const pw.FixedColumnWidth(70),
    3 + balones.length: const pw.FixedColumnWidth(78),
    4 + balones.length: const pw.FlexColumnWidth(2),
  };
  final derecha = {0, for (var i = 0; i < balones.length; i++) 2 + i, 2 + balones.length};

  pw.Widget celda(String texto, int columna, {pw.TextStyle? estiloCelda, String? debajo}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5),
        child: pw.Column(
          crossAxisAlignment: derecha.contains(columna) ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
          children: [
            pw.Text(texto, style: estiloCelda ?? estilo(8.5), textAlign: derecha.contains(columna) ? pw.TextAlign.right : pw.TextAlign.left),
            if (debajo != null) pw.Text(debajo, style: estilo(7, color: _gris)),
          ],
        ),
      );

  final encabezado = pw.TableRow(
    decoration: const pw.BoxDecoration(color: _morado),
    repeat: true,
    children: [
      for (final (i, t) in ['N°', 'Cliente', for (final b in balones) b.etiqueta, 'Saldo', 'Tiempo de deuda', 'Responsable'].indexed)
        celda(t, i, estiloCelda: estilo(8, fuente: fuentes.negrita, color: PdfColors.white)),
    ],
  );

  final filas = <pw.TableRow>[
    for (final (i, f) in reporte.filas.indexed)
      pw.TableRow(
        decoration: pw.BoxDecoration(color: i.isOdd ? _cebra : PdfColors.white),
        children: [
          celda('${i + 1}', 0, estiloCelda: estilo(8, color: _gris)),
          celda(f.cliente.nombre, 1, debajo: f.cliente.numDoc.isEmpty ? null : '${f.cliente.tipoDoc} ${f.cliente.numDoc}'),
          for (final (j, b) in balones.indexed)
            celda('${f.saldo.balones[b.id]}', 2 + j, estiloCelda: f.saldo.balones[b.id] == 0 ? estilo(8.5, color: _gris) : estilo(8.5, fuente: fuentes.media)),
          celda(formatoSoles(f.saldo.dinero), 2 + balones.length, estiloCelda: estilo(8.5, fuente: f.saldo.dinero == 0 ? null : fuentes.media)),
          celda(f.ultimoMovimientoEn == null ? '—' : antiguedad(f.ultimoMovimientoEn!, fecha), 3 + balones.length,
              debajo: f.ultimoMovimientoEn == null ? null : 'desde ${formatoFecha(f.ultimoMovimientoEn!)}'),
          celda(f.responsable.isEmpty ? '—' : f.responsable, 4 + balones.length),
        ],
      ),
    pw.TableRow(
      decoration: const pw.BoxDecoration(color: _lavanda),
      children: [
        celda('', 0),
        celda('Total (${plural(reporte.clientes, 'cliente', 'clientes')})', 1, estiloCelda: estilo(8.5, fuente: fuentes.negrita)),
        for (final (j, b) in balones.indexed) celda('${reporte.total.balones[b.id]}', 2 + j, estiloCelda: estilo(8.5, fuente: fuentes.negrita)),
        celda(formatoSoles(reporte.total.dinero), 2 + balones.length, estiloCelda: estilo(8.5, fuente: fuentes.negrita)),
        celda('', 3 + balones.length),
        celda('', 4 + balones.length),
      ],
    ),
  ];

  doc.addPage(
    pw.MultiPage(
      theme: tema,
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 40),
      header: (c) => c.pageNumber == 1
          ? pw.SizedBox()
          : pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 10),
              child: pw.Text('Reporte de clientes con deuda · ${formatoFechaHora(fecha)}', style: estilo(8, color: _gris)),
            ),
      footer: (c) => pw.Container(
        alignment: pw.Alignment.centerRight,
        margin: const pw.EdgeInsets.only(top: 10),
        child: pw.Text('GLP Control · Página ${c.pageNumber} de ${c.pagesCount}', style: estilo(8, color: _gris)),
      ),
      build: (c) => [
        // Título y fecha.
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('GLP Control', style: estilo(10, fuente: fuentes.media, color: _morado)),
              pw.SizedBox(height: 2),
              pw.Text('Reporte de clientes con deuda', style: estilo(20, fuente: fuentes.negrita)),
            ]),
          ),
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            pw.Text('Fecha: ${fechaLarga(fecha)} de ${fecha.toLocal().year}', style: estilo(9.5)),
            pw.Text('Hora: ${formatoHora(fecha)}', style: estilo(9.5)),
            pw.Text('Generado por: $generadoPor', style: estilo(9.5)),
          ]),
        ]),
        pw.SizedBox(height: 8),
        pw.Divider(color: _morado, thickness: 1.5),
        pw.Text(
          'Deuda activa de cada cliente al momento del reporte, de mayor a menor tiempo de deuda. El tiempo de deuda se cuenta desde el último movimiento del cliente; '
          '«Responsable» es quien registró ese último movimiento.'
          '${sincronizado == null ? '' : ' Datos sincronizados con el servidor el ${formatoFechaHora(sincronizado)}.'}',
          style: estilo(8.5, color: _gris),
        ),
        if (sinEnviar > 0)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 4),
            child: pw.Text(
                'Atención: incluye ${plural(sinEnviar, 'operación registrada', 'operaciones registradas')} en este celular que aún no ${sinEnviar == 1 ? 'llegó' : 'llegaron'} al servidor.',
                style: estilo(8.5, fuente: fuentes.media, color: PdfColors.red700)),
          ),
        pw.SizedBox(height: 14),
        if (reporte.filas.isEmpty)
          pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 20), child: pw.Text('No hay clientes con deuda.', style: estilo(11)))
        else
          pw.Table(
            columnWidths: anchos,
            border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _linea, width: 0.5), bottom: pw.BorderSide(color: _linea, width: 0.5)),
            children: [encabezado, ...filas],
          ),
      ],
    ),
  );
  return doc.save();
}
