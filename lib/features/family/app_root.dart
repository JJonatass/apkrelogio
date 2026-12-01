import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/cuida_tokens.dart';
import '../../state/family_controller.dart';
import '../add_elder_page.dart';
import '../onboarding_page.dart';
import 'family_shell.dart';

/// Carrega os dados e decide a tela: cadastro inicial, "adicionar pessoa" ou o app (T10).
class AppRoot extends StatefulWidget {
  const AppRoot({super.key});
  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<FamilyController>().load());
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<FamilyController>();
    if (c.loading && c.families.isEmpty) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (c.error != null && c.families.isEmpty) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(c.error!, textAlign: TextAlign.center, style: const TextStyle(color: Cuida.warn)),
              const SizedBox(height: 12),
              FilledButton(onPressed: c.load, child: const Text('Tentar de novo')),
            ]),
          ),
        ),
      );
    }
    if (c.needsOnboarding) return OnboardingPage(repo: c.repo, onDone: c.load);
    if (c.elder == null) {
      final fam = c.family!;
      return Scaffold(
        appBar: AppBar(title: Text(fam.name)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('Ninguém está sendo acompanhado ainda.', textAlign: TextAlign.center, style: TextStyle(fontSize: 17)),
              const SizedBox(height: 12),
              if (fam.canWrite)
                FilledButton.icon(
                  icon: const Icon(Icons.person_add),
                  label: const Text('Adicionar pessoa'),
                  onPressed: () async {
                    final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => AddElderPage(repo: c.repo, familyId: fam.id)));
                    if (ok == true) c.load();
                  },
                )
              else
                const Text('Peça ao responsável para cadastrar.', style: TextStyle(color: Cuida.inkSoft)),
            ]),
          ),
        ),
      );
    }
    return const FamilyShell();
  }
}
