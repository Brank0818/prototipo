import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../datos/estado.dart';
import 'ajustes.dart';
import 'auditoria.dart';
import 'avisos.dart';
import 'clientes.dart';
import 'resumen.dart';

/// Navegación principal. Los trabajadores no ven la pestaña de auditoría.
class PantallaInicio extends StatefulWidget {
  const PantallaInicio({super.key});
  @override
  State<PantallaInicio> createState() => _PantallaInicioState();
}

class _PantallaInicioState extends State<PantallaInicio> {
  var _indice = 0;

  @override
  Widget build(BuildContext context) {
    final e = context.watch<EstadoApp>();
    final pestanas = <(NavigationDestination, Widget)>[
      (const NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Clientes'), const PantallaClientes()),
      (const NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights), label: 'Resumen'), const PantallaResumen()),
      (
        NavigationDestination(
          icon: Badge(isLabelVisible: e.noLeidas + e.rechazadas.length > 0, label: Text('${e.noLeidas + e.rechazadas.length}'), child: const Icon(Icons.notifications_outlined)),
          selectedIcon: const Icon(Icons.notifications),
          label: 'Avisos',
        ),
        const PantallaAvisos()
      ),
      if (e.esAdmin)
        (const NavigationDestination(icon: Icon(Icons.fact_check_outlined), selectedIcon: Icon(Icons.fact_check), label: 'Auditoría'), const PantallaAuditoria()),
      (const NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Ajustes'), const PantallaAjustes()),
    ];
    final indice = _indice.clamp(0, pestanas.length - 1);
    return Scaffold(
      body: IndexedStack(index: indice, children: [for (final p in pestanas) p.$2]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: indice,
        onDestinationSelected: (i) => setState(() => _indice = i),
        destinations: [for (final p in pestanas) p.$1],
      ),
    );
  }
}
