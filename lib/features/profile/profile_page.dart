import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../state/family_controller.dart';
import '../elder/elder_home_page.dart';
import '../members_page.dart';
import '../report/report_page.dart';
import 'contacts_page.dart';
import 'geofences_page.dart';
import 'routine_page.dart';
import 'ficha_page.dart';
import 'watch_connect_page.dart';

/// T06 · Perfil: ficha, contatos, família, relógio, modo idoso e sair.
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<FamilyController>();
    final e = c.elder!;
    final fam = c.family!;
    void go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        ListTile(leading: const Icon(Icons.badge), title: const Text('Ficha de saúde'), subtitle: const Text('Tipo sanguíneo, alergias, condições'), onTap: () => go(const FichaPage())),
        ListTile(leading: const Icon(Icons.checklist), title: const Text('Rotina diária'), subtitle: Text(c.routine.isEmpty ? 'Atividades combinadas' : '${c.routineDone} de ${c.routine.length} feitas hoje'), onTap: () => go(const RoutinePage())),
        ListTile(leading: const Icon(Icons.share_location), title: const Text('Áreas combinadas'), subtitle: const Text('Aviso quando a pessoa sai de uma área'), onTap: () => go(const GeofencesPage())),
        ListTile(leading: const Icon(Icons.picture_as_pdf), title: const Text('Relatório para consulta'), subtitle: const Text('PDF para levar ao médico'), onTap: () => go(const ReportPage())),
        ListTile(leading: const Icon(Icons.contacts), title: const Text('Contatos de emergência'), onTap: () => go(const ContactsPage())),
        ListTile(
          leading: const Icon(Icons.group),
          title: Text('Família: ${fam.name}'),
          subtitle: const Text('Membros e convites'),
          onTap: () => go(MembersPage(repo: c.repo, family: fam, myUserId: c.live ? Supabase.instance.client.auth.currentUser?.id : 'u1')),
        ),
        if (e.canPair)
          ListTile(
            leading: Icon(Icons.watch, color: e.watchLinked ? Colors.green : null),
            title: const Text('Relógio'),
            subtitle: Text(e.watchLinked ? 'Vinculado' : 'Parear um relógio'),
            onTap: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => WatchConnectPage(repo: c.repo.pairing, elderId: e.id, linked: e.watchLinked)));
              c.load();
            },
          ),
        ListTile(leading: const Icon(Icons.elderly), title: const Text('Modo idoso'), subtitle: const Text('Telas grandes para a própria pessoa usar'), onTap: () => go(const ElderHomePage())),
        if (c.live) ...[
          const Divider(),
          ListTile(leading: const Icon(Icons.logout), title: const Text('Sair da conta'), onTap: () => Supabase.instance.client.auth.signOut()),
        ],
      ],
    );
  }
}
