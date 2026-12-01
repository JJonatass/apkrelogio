import 'package:flutter/material.dart';
import '../data/care_repository.dart';

/// Cadastro de quem é acompanhado. Exige o consentimento (LGPD): o responsável confirma
/// que a pessoa foi informada e concorda. Isso grava elders.authorized_at.
class AddElderPage extends StatefulWidget {
  final CareRepository repo;
  final String familyId;
  const AddElderPage({super.key, required this.repo, required this.familyId});
  @override
  State<AddElderPage> createState() => _AddElderPageState();
}

class _AddElderPageState extends State<AddElderPage> {
  final _name = TextEditingController();
  final _age = TextEditingController();
  bool _consent = false, _busy = false;
  String? _error;

  Future<void> _save() async {
    final age = int.tryParse(_age.text.trim());
    if (_name.text.trim().isEmpty || age == null || age < 0 || age > 120) {
      setState(() => _error = 'Informe o nome e uma idade entre 0 e 120.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await widget.repo.addElder(widget.familyId, name: _name.text, age: age);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      setState(() { _error = 'Não foi possível salvar. Tente de novo.'; _busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Adicionar pessoa')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nome')),
          TextField(controller: _age, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Idade')),
          const SizedBox(height: 12),
          CheckboxListTile(
            value: _consent,
            onChanged: (v) => setState(() => _consent = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: const Text('Esta pessoa sabe e concorda em ser acompanhada, inclusive com o relógio.'),
          ),
          if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 8),
          FilledButton(onPressed: (_consent && !_busy) ? _save : null, child: const Text('Salvar')),
        ]),
      );
}
