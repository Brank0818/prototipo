import 'almacen.dart';
import 'api.dart';

/// Contador de la pestaña Auditoría: registros de otros usuarios desde la última vez que se
/// abrió. Lo «visto» se guarda en el almacén (`auditoria_vista`) con el id del más reciente.
class ContadorAuditoria {
  final Almacen almacen;

  /// Se llama cuando cambia [nuevos] (para redibujar la pestaña).
  final void Function() alCambiar;

  ContadorAuditoria(this.almacen, {required this.alCambiar});

  int nuevos = 0;
  int? _ultimo;

  /// La pestaña está a la vista: lo que llegue se da por visto.
  bool _abierta = false;

  Future<void> contar(Api api) async {
    final vista = int.tryParse(await almacen.leer('auditoria_vista') ?? '');
    final r = await api.get('/auditoria/nuevos', {if (vista != null) 'desde': '$vista'});
    _ultimo = r['ultimo'] as int;
    // En el primer ingreso (o con la pestaña abierta) todo cuenta como visto.
    if (vista == null || _abierta) {
      await ver();
    } else {
      nuevos = r['nuevos'] as int;
    }
  }

  /// Se abrió (o se cerró) la pestaña Auditoría: el contador vuelve a cero.
  Future<void> abrir(bool abierta) async {
    _abierta = abierta;
    if (abierta) await ver();
  }

  Future<void> ver() async {
    final ultimo = _ultimo;
    if (nuevos != 0) {
      nuevos = 0;
      alCambiar();
    }
    if (ultimo != null) await almacen.escribir('auditoria_vista', '$ultimo');
  }

  /// Cierre de sesión o cambio de servidor: se empieza de cero.
  Future<void> olvidar() async {
    nuevos = 0;
    _ultimo = null;
    await almacen.escribir('auditoria_vista', null);
  }
}
