/// Reglas de negocio de GLP Control, compartidas por la app y el servidor.
///
/// Los saldos NUNCA se guardan: se calculan sumando los detalles de los
/// movimientos del contrato activo (+ deuda, − pago o entrega).
library;

export 'src/catalogos.dart';
export 'src/formato.dart';
export 'src/modelos.dart';
export 'src/reglas.dart';
export 'src/resumen.dart';
