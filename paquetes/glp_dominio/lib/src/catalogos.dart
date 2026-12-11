/// Catálogos fijos del dominio: balones, conceptos y tipos de documento.
library;

class Balon {
  final String id;
  final String etiqueta;
  const Balon(this.id, this.etiqueta);
}

const balones = <Balon>[Balon('5', '5 kg'), Balon('10', '10 kg'), Balon('45', '45 kg')];
const idsBalones = <String>['5', '10', '45'];

enum TipoConcepto { dinero, balon }

class Concepto {
  final String id;
  final String etiqueta;
  final TipoConcepto tipo;

  /// +1 deuda adquirida, −1 pago o entrega.
  final int signo;
  const Concepto(this.id, this.etiqueta, this.tipo, this.signo);

  bool get esDinero => tipo == TipoConcepto.dinero;
  bool get esDeuda => signo > 0;
}

const deudaDinero = 'deuda_dinero';
const pagoDinero = 'pago_dinero';
const deudaBalon = 'deuda_balon';
const entregaBalon = 'entrega_balon';

const conceptos = <String, Concepto>{
  deudaDinero: Concepto(deudaDinero, 'Debe efectivo', TipoConcepto.dinero, 1),
  pagoDinero: Concepto(pagoDinero, 'Pago efectivo', TipoConcepto.dinero, -1),
  deudaBalon: Concepto(deudaBalon, 'Debe balon(es)', TipoConcepto.balon, 1),
  entregaBalon: Concepto(entregaBalon, 'Entrega balon(es)', TipoConcepto.balon, -1),
};

class TipoDocumento {
  final String id;
  final String etiqueta;
  final RegExp patron;
  final String pista;
  final bool numerico;
  const TipoDocumento(this.id, this.etiqueta, this.patron, this.pista, this.numerico);
}

final tiposDocumento = <TipoDocumento>[
  TipoDocumento('DNI', 'DNI', RegExp(r'^\d{8}$'), '8 dígitos', true),
  TipoDocumento('RUC', 'RUC', RegExp(r'^\d{11}$'), '11 dígitos', true),
  TipoDocumento('CE', 'C.E.', RegExp(r'^[A-Z0-9]{8,12}$'), '8 a 12 caracteres', false),
  TipoDocumento('PAS', 'Pasaporte', RegExp(r'^[A-Z0-9]{6,12}$'), '6 a 12 caracteres', false),
];

TipoDocumento? tipoDocumento(String id) {
  for (final t in tiposDocumento) {
    if (t.id == id) return t;
  }
  return null;
}

/// Límites de validación (iguales en la app y en el servidor).
const maxImporte = 100000000; // céntimos (S/ 1 000 000.00)
const maxCantidadBalones = 999;
/// Un movimiento tiene uno o dos conceptos, distintos y del mismo lado:
/// «Debe efectivo» + «Debe balon(es)» o «Pago efectivo» + «Entrega balon(es)».
const maxConceptos = 2;
const maxNotas = 300;
const maxDireccion = 160;

/// Roles de usuario.
const rolAdmin = 'admin';
const rolTrabajador = 'trabajador';
