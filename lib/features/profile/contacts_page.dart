import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/care_repository.dart';
import '../../state/family_controller.dart';

/// Contatos de emergência (RF14–RF16). Aparecem no modo idoso como botões "Ligar".
class ContactsPage extends StatefulWidget {
  const ContactsPage({super.key});
  @override
  State<ContactsPage> createState() => _ContactsPageState();
}

class _ContactsPageState extends State<ContactsPage> {
  List<ContactInfo> _list = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final c = context.read<FamilyController>();
    try {
      _list = await c.repo.contacts(c.elder!.id);
      _error = null;
    } catch (_) {
      _error = 'Não foi possível carregar os contatos.';
    }
    if (mounted) setState(() => _loading = false);
  }

  String _fmt(String p) => p.length == 11 ? '(${p.substring(0, 2)}) ${p.substring(2, 7)}-${p.substring(7)}' : p.length == 10 ? '(${p.substring(0, 2)}) ${p.substring(2, 6)}-${p.substring(6)}' : p;

  Future<void> _edit([ContactInfo? x]) async {
    final c = context.read<FamilyController>();
    final name = TextEditingController(text: x?.name ?? ''), rel = TextEditingController(text: x?.relation ?? ''), ph = TextEditingController(text: x?.phone ?? '');
    var near = x?.livesNearby ?? false;
    String? err;
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(x == null ? 'Novo contato' : 'Editar contato'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Nome')),
              TextField(controller: rel, decoration: const InputDecoration(labelText: 'Parentesco (ex.: filha)')),
              TextField(controller: ph, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Telefone com DDD')),
              CheckboxListTile(contentPadding: EdgeInsets.zero, value: near, onChanged: (v) => set(() => near = v ?? false), title: const Text('Mora por perto')),
              if (err != null) Text(err!, style: const TextStyle(color: Colors.red)),
            ]),
          ),
          actions: [
            if (x != null) TextButton(onPressed: () => Navigator.pop(ctx, 'del'), child: const Text('Apagar', style: TextStyle(color: Colors.red))),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () {
                if (name.text.trim().isEmpty || rel.text.trim().isEmpty) { set(() => err = 'Informe nome e parentesco.'); return; }
                if (!validPhone(ph.text)) { set(() => err = 'Telefone inválido: use DDD + número (10 ou 11 dígitos).'); return; }
                Navigator.pop(ctx, 'ok');
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    try {
      if (action == 'del') await c.repo.deleteContact(x!.id);
      if (action == 'ok') {
        await c.repo.saveContact(c.elder!.id, ContactInfo(id: x?.id ?? '', name: name.text, relation: rel.text, phone: ph.text, livesNearby: near, priority: x?.priority ?? 0));
      }
      if (action != null) await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().contains('limite') ? 'Limite de 10 contatos.' : 'Não foi possível salvar.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final can = context.watch<FamilyController>().canWrite;
    return Scaffold(
      appBar: AppBar(title: const Text('Contatos de emergência')),
      floatingActionButton: can ? FloatingActionButton.extended(onPressed: _edit, icon: const Icon(Icons.add), label: const Text('Contato')) : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 88), children: [
              if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
              if (_list.isEmpty) const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('Nenhum contato cadastrado.'))),
              for (final x in _list)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.phone),
                    title: Text('${x.name} · ${x.relation}'),
                    subtitle: Text('${_fmt(x.phone)}${x.livesNearby ? ' · mora por perto' : ''}'),
                    onTap: can ? () => _edit(x) : null,
                  ),
                ),
            ]),
    );
  }
}
