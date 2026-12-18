import 'dart:async';

import 'package:glp_dominio/glp_dominio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'detalle_cliente.dart';

const _tipos = [
  ('', 'Todos', Ic.info),
  ('movimiento', 'Movimientos', Ic.cash),
  ('contrato', 'Deudas', Ic.file),
  ('cliente', 'Clientes', Ic.users),
  ('sincronizacion', 'Sincronización', Ic.refresh),
  ('sesion', 'Sesión', Ic.login),
  ('usuario', 'Usuarios', Ic.user),
  ('sistema', 'Sistema', Ic.database),
];

/// Tipos que ve un trabajador (el servidor solo le devuelve estos).
const _tiposTrabajador = {'', 'movimiento', 'contrato'};

/// Código de deuda al inicio de la descripción («DE-0001 · ROSA QUISPE»).
final _codigo = RegExp(r'^(DE-\d+) · (.*)$', dotAll: true);

/// Historial de auditoría, como `js/views/audit.js`. Los administradores ven todo; los
/// trabajadores, solo movimientos y deudas. Lo descargado se guarda en el celular
/// (`EstadoApp.guardarAuditoria`): sin conexión se muestra esa copia, filtrada aquí.
class PantallaAuditoria extends StatefulWidget {
  const PantallaAuditoria({super.key});
  @override
  State<PantallaAuditoria> createState() => _PantallaAuditoriaState();
}

class _PantallaAuditoriaState extends State<PantallaAuditoria> {
  final _buscar = TextEditingController();
  Timer? _espera;
  var _tipo = '';
  var _registros = <Map<String, dynamic>>[];
  var _hayMas = false;
  var _cargando = false;
  String? _error;

  /// Sin conexión: se muestran los registros guardados en el celular.
  var _sinConexion = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _espera?.cancel();
    super.dispose();
  }

  Future<void> _cargar({bool mas = false}) async {
    final e = context.read<EstadoApp>();
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final r = await e.enLineaObligatorio((api) => api.get('/auditoria', {
            'tipo': _tipo,
            'q': _buscar.text.trim(),
            if (mas && _registros.isNotEmpty) 'antes': '${_registros.last['id']}',
          }));
      final nuevos = [for (final x in r['registros'] as List) (x as Map).cast<String, dynamic>()];
      await e.guardarAuditoria(nuevos);
      if (!mounted) return;
      setState(() {
        _registros = mas ? [..._registros, ...nuevos] : nuevos;
        _hayMas = r['hay_mas'] == true;
        _sinConexion = false;
      });
    } on Fallo catch (f) {
      if (f.mensaje == falloSinConexion.mensaje) {
        await _mostrarGuardados(e, mas: mas);
      } else if (mounted) {
        setState(() => _error = f.mensaje);
      }
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  /// Sin conexión: los registros guardados que coinciden con el tipo y la búsqueda (como el servidor).
  Future<void> _mostrarGuardados(EstadoApp e, {required bool mas}) async {
    final guardados = await e.auditoriaGuardada();
    if (!mounted) return;
    if (guardados.isEmpty) {
      setState(() => _error = falloSinConexion.mensaje);
      return;
    }
    final q = _buscar.text.trim().toLowerCase();
    setState(() {
      _sinConexion = true;
      _hayMas = false;
      // «Ver más» sin conexión: se queda lo que ya se ve.
      if (mas) return;
      _registros = [
        for (final a in guardados)
          if ((_tipo.isEmpty || a['tipo'] == _tipo) &&
              (q.isEmpty || '${a['accion']} ${a['descripcion']} ${a['usuario_nombre']}'.toLowerCase().contains(q)))
            a,
      ];
    });
  }

  /// La web filtra al escribir: aquí se espera un momento para no consultar al servidor por cada letra.
  void _alEscribir(String _) {
    setState(() {});
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 400), _cargar);
  }

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final hijos = <Widget>[];
    var dia = '';
    var lista = <Widget>[];
    void cerrarDia() {
      if (lista.isNotEmpty) hijos.add(ListaPunteada(lista));
      lista = <Widget>[];
    }

    for (final a in _registros) {
      final fecha = DateTime.parse(a['fecha'] as String).toLocal();
      final d = formatoFecha(fecha);
      if (d != dia) {
        cerrarDia();
        hijos.add(Container(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colores.linea))),
          child: Text(d, style: TextStyle(fontSize: 12, color: Colores.apagado)),
        ));
        dia = d;
      }
      final tipo = _tipos.firstWhere((t) => t.$1 == a['tipo'], orElse: () => _tipos.first);
      final clienteId = a['cliente_id'] as String?;
      final enlace = clienteId != null && e.cliente(clienteId) != null;
      final texto = a['descripcion'] as String? ?? '';
      final codigo = _codigo.firstMatch(texto);
      final datos = a['datos'];
      final detalles = datos is Map ? detallesDesdeJson(datos['detalles']) : null;
      lista.add(_Registro(
        icono: tipo.$3,
        accion: a['accion'] as String,
        codigo: codigo?.group(1),
        descripcion: codigo?.group(2) ?? texto,
        detalles: detalles ?? const [],
        meta: '${formatoHora(fecha)} · ${a['usuario_nombre']} · #${a['id']}',
        alPulsar: enlace ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => PantallaDetalleCliente(clienteId))) : null,
      ));
    }
    cerrarDia();

    final sinRed = _error == falloSinConexion.mensaje;
    final Widget contenido;
    if (_error != null) {
      contenido = EstadoVacio(
        icono: sinRed ? Ic.cloudOff : Ic.alert,
        titulo: sinRed ? 'La auditoría necesita conexión' : 'No se pudo cargar',
        mensaje: sinRed ? 'Todavía no hay registros guardados en el celular: ábrela una vez con conexión para poder verlos después sin señal.' : _error!,
        accion: Boton.secundario('Reintentar', icono: Ic.refresh, alPulsar: _cargar),
      );
    } else if (_registros.isEmpty && !_cargando) {
      contenido = EstadoVacio(
        icono: _sinConexion ? Ic.cloudOff : Ic.audit,
        titulo: 'Sin registros',
        mensaje: _sinConexion
            ? 'Sin conexión: ninguno de los registros guardados en el celular coincide con la búsqueda.'
            : 'No hay acciones que coincidan con la búsqueda.',
      );
    } else {
      contenido = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_sinConexion)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              Icono(Ic.cloudOff, tamano: 14, color: Colores.apagado),
              const SizedBox(width: 6),
              Flexible(
                child: Text('Sin conexión · registros guardados en el celular',
                    style: TextStyle(fontSize: 12, color: Colores.apagado)),
              ),
            ]),
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Text(_hayMas ? 'Mostrando ${plural(_registros.length, 'registro', 'registros')}' : plural(_registros.length, 'registro', 'registros'),
              style: TextStyle(fontSize: 12, color: Colores.apagado)),
        ),
        ...hijos,
        if (_hayMas)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Boton.secundario('Ver más', bloque: true, cargando: _cargando, alPulsar: () => _cargar(mas: true)),
          ),
      ]);
    }

    return Pantalla(
      titulo: 'Historial de auditoría',
      espacioNav: true,
      estrecho: true,
      alRefrescar: _cargar,
      hijos: [
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Buscador(controller: _buscar, pista: 'Buscar acción, cliente o usuario', alCambiar: _alEscribir, alEnviar: (_) => _cargar()),
        ),
        FilaFichas([
          for (final t in _tipos)
            if (e.esAdmin || _tiposTrabajador.contains(t.$1))
            Ficha(t.$2, seleccionada: _tipo == t.$1, alPulsar: () {
              setState(() => _tipo = t.$1);
              _cargar();
            }),
        ]),
        Tarjeta(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            contenido,
            if (_cargando && _registros.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(strokeWidth: 2))),
          ]),
        ),
      ],
    );
  }
}

/// `.audit-item`
class _Registro extends StatelessWidget {
  final List<Forma> icono;
  final String accion;
  final String? codigo;
  final String descripcion;
  final List<Detalle> detalles;
  final String meta;
  final VoidCallback? alPulsar;
  const _Registro(
      {required this.icono, required this.accion, this.codigo, required this.descripcion, this.detalles = const [], required this.meta, this.alPulsar});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: alPulsar,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: Colores.superficie2, borderRadius: BorderRadius.circular(11), border: Border.all(color: Colores.linea2)),
                child: Center(child: Icono(icono, tamano: 17, color: Colores.acento)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // Acción y, en la misma fila, el código de la deuda.
                  Row(children: [
                    Flexible(child: Text(accion, style: const TextStyle(fontSize: 14.5))),
                    if (codigo != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: Colores.superficie3, borderRadius: BorderRadius.circular(6)),
                        child: Text(codigo!, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: Colores.texto2)),
                      ),
                    ],
                  ]),
                  Text(descripcion, style: TextStyle(fontSize: 13, color: alPulsar != null ? Colores.acento2 : Colores.texto2)),
                  const SizedBox(height: 2),
                  Text(meta, style: TextStyle(fontSize: 11.5, color: Colores.apagado)),
                ]),
              ),
            ]),
            // Conceptos del movimiento, igual que en el historial de deudas del cliente.
            for (final (i, d) in detalles.indexed) ...[
              SizedBox(height: i == 0 ? 12 : 8),
              FilaConcepto(d),
            ],
          ]),
        ),
      );
}
