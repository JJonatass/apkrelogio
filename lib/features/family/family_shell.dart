import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../state/family_controller.dart';
import '../health/health_page.dart';
import '../health/meds_page.dart';
import '../profile/profile_page.dart';
import 'alerts_page.dart';
import 'dashboard_page.dart';

/// T10 · Casca com navegação: Início, Avisos, Saúde, Remédios, Perfil.
class FamilyShell extends StatefulWidget {
  const FamilyShell({super.key});
  @override
  State<FamilyShell> createState() => _FamilyShellState();
}

class _FamilyShellState extends State<FamilyShell> {
  int _i = 0;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<FamilyController>();
    final pages = const [DashboardPage(), AlertsPage(), HealthPage(), MedsPage(), ProfilePage()];
    final badge = c.attention.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(c.elder!.name),
        actions: [
          if (c.elders.length > 1)
            PopupMenuButton<String>(
              icon: const Icon(Icons.swap_horiz),
              tooltip: 'Trocar pessoa',
              onSelected: (id) => c.select(c.elders.firstWhere((e) => e.id == id)),
              itemBuilder: (_) => [for (final e in c.elders) PopupMenuItem(value: e.id, child: Text(e.name))],
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: c.refreshAll,
        child: pages[_i],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _i,
        onDestinationSelected: (v) => setState(() => _i = v),
        destinations: [
          const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Início'),
          NavigationDestination(
            icon: Badge(isLabelVisible: badge > 0, label: Text('$badge'), child: const Icon(Icons.notifications_outlined)),
            selectedIcon: Badge(isLabelVisible: badge > 0, label: Text('$badge'), child: const Icon(Icons.notifications)),
            label: 'Avisos',
          ),
          const NavigationDestination(icon: Icon(Icons.favorite_border), selectedIcon: Icon(Icons.favorite), label: 'Saúde'),
          const NavigationDestination(icon: Icon(Icons.medication_outlined), selectedIcon: Icon(Icons.medication), label: 'Remédios'),
          const NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Perfil'),
        ],
      ),
    );
  }
}
