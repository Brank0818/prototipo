import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import '../tema.dart';
import '../widgets/comunes.dart';
import 'ajustes.dart';
import 'auditoria.dart';
import 'clientes.dart';
import 'resumen.dart';

/// Navegación principal: las pestañas con la barra inferior flotante del prototipo.
/// «Atrás» desde Resumen, Auditoría o Ajustes vuelve a Clientes en vez de salir de la app.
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
    _pestana.addListener(_alCambiarPestana);
  }

  /// Abrir Auditoría pone su contador a cero (y lo mantiene así mientras esté a la vista).
  void _alCambiarPestana() => context.read<EstadoApp>().abrirAuditoria(_pestana.value == 'auditoria');

  @override
  void dispose() {
    _pestana.removeListener(_alCambiarPestana);
    Navegacion.olvidar(_pestana);
    _pestana.dispose();
    super.dispose();
  }

  static Widget _pantalla(String id) => switch (id) {
        'resumen' => const PantallaResumen(),
        'auditoria' => const PantallaAuditoria(),
        'ajustes' => const PantallaAjustes(),
        _ => const PantallaClientes(),
      };

  @override
  Widget build(BuildContext context) {
    final admin = context.select<EstadoApp, bool>((e) => e.esAdmin);
    final ids = [for (final p in pestanasDe(admin: admin)) p.$1];
    // Con el teclado abierto (al buscar) la barra inferior se oculta en vez de subir sobre él.
    final teclado = MediaQuery.viewInsetsOf(context).bottom > 0;
    return ValueListenableBuilder(
      valueListenable: _pestana,
      builder: (context, actual, _) {
        final activa = ids.contains(actual) ? actual : ids.first;
        return PopScope(
          canPop: activa == ids.first,
          onPopInvokedWithResult: (hecho, _) {
            if (!hecho) _pestana.value = ids.first;
          },
          child: Scaffold(
            backgroundColor: Colores.fondo,
            // Cada pestaña ([Pantalla]) se ajusta al teclado por su cuenta y así sabe cuándo está abierto.
            resizeToAvoidBottomInset: false,
            body: Stack(children: [
              IndexedStack(index: ids.indexOf(activa), children: [for (final id in ids) _pantalla(id)]),
              if (!teclado)
                NavegacionInferior(
                  activa: activa,
                  alElegir: (id) {
                    // Las pestañas siguen montadas: sin esto el buscador conservaría el foco (y el teclado).
                    FocusManager.instance.primaryFocus?.unfocus();
                    _pestana.value = id;
                  },
                ),
            ]),
          ),
        );
      },
    );
  }
}
