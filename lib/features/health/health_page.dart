import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/cuida_tokens.dart';
import '../../core/util.dart';
import '../../data/care_repository.dart';
import '../../state/family_controller.dart';
import '../family/sparkline.dart';

/// T04 · Saúde: registro e histórico de pressão, glicose, batimentos, peso e água.
/// Informativo: não faz diagnóstico (RN13).
class HealthPage extends StatefulWidget {
  const HealthPage({super.key});
  @override
  State<HealthPage> createState() => _HealthPageState();
}

class _HealthPageState extends State<HealthPage> {
  VitalKind _k = VitalKind.pressao;

  Future<void> _add(FamilyController c) async {
    final a = TextEditingController(), b = TextEditingController();
    String? err;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('Registrar ${_k.label.toLowerCase()}'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: a, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: _k.hasSecond ? 'Máxima (sistólica)' : 'Valor', suffixText: _k.hasSecond ? null : _k.unit)),
            if (_k.hasSecond)
              TextField(controller: b, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'Mínima (diastólica)', suffixText: _k.unit)),
            if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: const TextStyle(color: Colors.red))),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () {
                final v = double.tryParse(a.text.replaceAll(',', '.'));
                final v2 = _k.hasSecond ? double.tryParse(b.text.replaceAll(',', '.')) : null;
                if (v == null || v <= 0 || v >= 10000 || (_k.hasSecond && (v2 == null || v2 <= 0))) {
                  set(() => err = 'Informe valores válidos.');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await c.addVital(_k, double.parse(a.text.replaceAll(',', '.')), _k.hasSecond ? double.parse(b.text.replaceAll(',', '.')) : null);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Não foi possível salvar.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<FamilyController>();
    final list = c.vitals.where((v) => v.kind == _k).toList();
    final canWrite = c.canWrite;
    return Stack(children: [
      ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
        children: [
          Wrap(spacing: 8, children: [
            for (final k in VitalKind.values) ChoiceChip(label: Text(k.label), selected: _k == k, onSelected: (_) => setState(() => _k = k)),
          ]),
          const SizedBox(height: 12),
          if (list.isEmpty)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('Nenhum registro ainda.')))
          else ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(list.first.text, key: const Key('ultimo'), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                  Text('Último registro: ${when(list.first.at)}', style: const TextStyle(color: Cuida.inkSoft)),
                  const SizedBox(height: 8),
                  Sparkline([for (final v in list.take(14).toList().reversed) v.value]),
                ]),
              ),
            ),
            for (final v in list.take(30))
              ListTile(
                title: Text(v.text),
                subtitle: Text(when(v.at)),
                trailing: canWrite ? IconButton(tooltip: 'Apagar registro', icon: const Icon(Icons.delete_outline), onPressed: () => c.deleteVital(v.id)) : null,
              ),
          ],
          const Padding(
            padding: EdgeInsets.only(top: 16),
            child: Text('Registro informativo. Não substitui a orientação de um profissional de saúde.', style: TextStyle(color: Cuida.inkSoft, fontSize: 12)),
          ),
        ],
      ),
      if (canWrite)
        Positioned(
          right: 16, bottom: 16,
          child: FloatingActionButton.extended(onPressed: () => _add(c), icon: const Icon(Icons.add), label: const Text('Registrar')),
        ),
    ]);
  }
}
