import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/care_repository.dart';

/// Membros da família e convites. Só o responsável convida ou remove.
class MembersPage extends StatefulWidget {
  final CareRepository repo;
  final FamilyInfo family;
  final String? myUserId;
  const MembersPage({super.key, required this.repo, required this.family, this.myUserId});
  @override
  State<MembersPage> createState() => _MembersPageState();
}

class _MembersPageState extends State<MembersPage> {
  List<Member> _members = [];
  Invite? _invite;
  String? _error;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final m = await widget.repo.members(widget.family.id);
      if (mounted) setState(() => _members = m);
    } catch (_) {
      if (mounted) setState(() => _error = 'Não foi possível carregar os membros.');
    }
  }

  Future<void> _invitePerson(Role role) async {
    try {
      final i = await widget.repo.createInvite(widget.family.id, role);
      setState(() { _invite = i; _error = null; });
    } catch (_) {
      setState(() => _error = 'Não foi possível criar o convite.');
    }
  }

  Future<void> _remove(Member m) async {
    try {
      await widget.repo.removeMember(widget.family.id, m.userId);
      _load();
    } catch (e) {
      setState(() => _error = e.toString().contains('ao menos um responsável')
          ? 'A família precisa de ao menos um responsável.' : 'Não foi possível remover.');
    }
  }

  String _role(Role r) => switch (r) { Role.responsavel => 'Responsável', Role.cuidador => 'Cuidador', Role.visualizacao => 'Só visualiza' };

  @override
  Widget build(BuildContext context) {
    final owner = widget.family.isOwner;
    return Scaffold(
      appBar: AppBar(title: Text(widget.family.name)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        for (final m in _members)
          ListTile(
            leading: const Icon(Icons.person),
            title: Text(m.name),
            subtitle: Text(_role(m.role)),
            trailing: owner && m.userId != widget.myUserId
                ? IconButton(icon: const Icon(Icons.person_remove), tooltip: 'Remover', onPressed: () => _remove(m))
                : null,
          ),
        if (_error != null) Padding(padding: const EdgeInsets.all(8), child: Text(_error!, style: const TextStyle(color: Colors.red))),
        if (owner) ...[
          const Divider(height: 32),
          const Text('Convidar alguém', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            OutlinedButton(onPressed: () => _invitePerson(Role.cuidador), child: const Text('Como cuidador')),
            OutlinedButton(onPressed: () => _invitePerson(Role.visualizacao), child: const Text('Só visualiza')),
          ]),
          if (_invite != null) ...[
            const SizedBox(height: 16),
            Center(child: SelectableText(_invite!.code, key: const Key('invite'), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: 4))),
            const Center(child: Text('Vale por 7 dias · uso único')),
            TextButton.icon(
              icon: const Icon(Icons.copy),
              label: const Text('Copiar código'),
              onPressed: () => Clipboard.setData(ClipboardData(text: _invite!.code)),
            ),
          ],
        ],
      ]),
    );
  }
}
