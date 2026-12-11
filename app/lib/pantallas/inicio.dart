import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'ajustes.dart';
import 'auditoria.dart';
import 'avisos.dart';
import 'clientes.dart';
import 'resumen.dart';

/// Navegación principal: las pestañas con la barra inferior flotante del prototipo.
/// Los trabajadores no ven la pestaña de auditoría.
class PantallaInicio extends StatefulWidget {
  const PantallaInicio({super.key});
  @override
  State<PantallaInicio> createState() => _PantallaInicioState();
}

class _PantallaInicioState extends State<PantallaInicio> {
  final _pestana = ValueNotifier('clientes');

  @override
  void initState() {
    super.initState();
    Navegacion.registrar(_pestana);
  }

  @override
  void dispose() {
    Navegacion.olvidar(_pestana);
    _pestana.dispose();
    super.dispose();
  }

  static Widget _pantalla(String id) => switch (id) {
        'resumen' => const PantallaResumen(),
        'avisos' => const PantallaAvisos(),
        'auditoria' => const PantallaAuditoria(),
        'ajustes' => const PantallaAjustes(),
        _ => const PantallaClientes(),
      };

  @override
  Widget build(BuildContext context) {
    final admin = context.select<EstadoApp, bool>((e) => e.esAdmin);
    final ids = [for (final p in pestanasDe(admin: admin)) p.$1];
    return ValueListenableBuilder(
      valueListenable: _pestana,
      builder: (context, actual, _) {
        final activa = ids.contains(actual) ? actual : ids.first;
        return Scaffold(
          backgroundColor: Colores.fondo,
          body: Stack(children: [
            IndexedStack(index: ids.indexOf(activa), children: [for (final id in ids) _pantalla(id)]),
            NavegacionInferior(activa: activa, alElegir: (id) => _pestana.value = id),
          ]),
        );
      },
    );
  }
}
