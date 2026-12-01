import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/care_repository.dart';
import '../../state/family_controller.dart';

/// Ficha de saúde (RF11–RF13). Quem só visualiza não edita.
class FichaPage extends StatefulWidget {
  const FichaPage({super.key});
  @override
  State<FichaPage> createState() => _FichaPageState();
}

class _FichaPageState extends State<FichaPage> {
  final _name = TextEditingController(), _age = TextEditingController(), _allergies = TextEditingController(),
      _conditions = TextEditingController(), _notes = TextEditingController();
  String? _blood;
  bool _loading = true, _busy = false;
  String? _msg;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final c = context.read<FamilyController>();
    try {
      final d = await c.repo.elderDetail(c.elder!.id);
      _name.text = d.name; _age.text = '${d.age}'; _blood = d.bloodType;
      _allergies.text = d.allergies.join(', '); _conditions.text = d.conditions.join(', '); _notes.text = d.notes;
    } catch (_) {
      _msg = 'Não foi possível carregar a ficha.';
    }
    if (mounted) setState(() => _loading = false);
  }

  List<String> _split(String s) => s.split(',').map((x) => x.trim()).where((x) => x.isNotEmpty).toList();

  Future<void> _save() async {
    final c = context.read<FamilyController>();
    final age = int.tryParse(_age.text.trim());
    if (_name.text.trim().isEmpty || age == null || age < 0 || age > 120) {
      setState(() => _msg = 'Informe o nome e uma idade entre 0 e 120.');
      return;
    }
    setState(() { _busy = true; _msg = null; });
    try {
      await c.repo.updateElder(c.elder!.id, ElderDetail(_name.text, age, _blood, _split(_allergies.text), _split(_conditions.text), _notes.text.trim()));
      await c.load();
      if (mounted) Navigator.pop(context);
    } catch (_) {
      setState(() { _msg = 'Não foi possível salvar.'; _busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final can = context.watch<FamilyController>().canWrite;
    return Scaffold(
      appBar: AppBar(title: const Text('Ficha de saúde')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              TextField(controller: _name, enabled: can, decoration: const InputDecoration(labelText: 'Nome')),
              TextField(controller: _age, enabled: can, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Idade')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                value: _blood,
                decoration: const InputDecoration(labelText: 'Tipo sanguíneo'),
                items: [const DropdownMenuItem(value: null, child: Text('Não informado')), for (final b in bloodTypes) DropdownMenuItem(value: b, child: Text(b))],
                onChanged: can ? (v) => setState(() => _blood = v) : null,
              ),
              TextField(controller: _allergies, enabled: can, decoration: const InputDecoration(labelText: 'Alergias (separe por vírgula)')),
              TextField(controller: _conditions, enabled: can, decoration: const InputDecoration(labelText: 'Condições de saúde (separe por vírgula)')),
              TextField(controller: _notes, enabled: can, maxLines: 3, decoration: const InputDecoration(labelText: 'Observações')),
              if (_msg != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_msg!, style: const TextStyle(color: Colors.red))),
              const SizedBox(height: 16),
              if (can) FilledButton(onPressed: _busy ? null : _save, child: const Text('Salvar')),
            ]),
    );
  }
}
