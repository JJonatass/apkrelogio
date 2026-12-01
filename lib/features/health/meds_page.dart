import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/cuida_tokens.dart';
import '../../data/care_repository.dart';
import '../../state/family_controller.dart';

/// T05 · Remédios: horários, "tomei hoje" e estoque.
class MedsPage extends StatelessWidget {
  const MedsPage({super.key});

  Future<void> _edit(BuildContext context, FamilyController c, [Medication? m]) async {
    final name = TextEditingController(text: m?.name ?? '');
    final dose = TextEditingController(text: m?.dose ?? '');
    final stock = TextEditingController(text: '${m?.stockDays ?? 30}');
    var time = m?.time ?? '08:00';
    String? err;
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(m == null ? 'Novo remédio' : 'Editar remédio'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Nome')),
              TextField(controller: dose, decoration: const InputDecoration(labelText: 'Dose (ex.: 50 mg)')),
              TextField(controller: stock, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Estoque (dias)')),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Horário: $time'),
                trailing: const Icon(Icons.schedule),
                onTap: () async {
                  final parts = time.split(':');
                  final t = await showTimePicker(context: ctx, initialTime: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])));
                  if (t != null) set(() => time = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
                },
              ),
              if (err != null) Text(err!, style: const TextStyle(color: Colors.red)),
            ]),
          ),
          actions: [
            if (m != null) TextButton(onPressed: () => Navigator.pop(ctx, 'del'), child: const Text('Apagar', style: TextStyle(color: Colors.red))),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () {
                if (name.text.trim().isEmpty || dose.text.trim().isEmpty || int.tryParse(stock.text.trim()) == null) {
                  set(() => err = 'Preencha nome, dose e estoque.');
                  return;
                }
                Navigator.pop(ctx, 'ok');
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    try {
      if (action == 'del') await c.deleteMed(m!.id);
      if (action == 'ok') {
        await c.saveMed(Medication(id: m?.id ?? '', name: name.text, dose: dose.text, time: time, stockDays: int.parse(stock.text.trim())));
      }
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Não foi possível salvar.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<FamilyController>();
    final canWrite = c.canWrite;
    return Stack(children: [
      ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
        children: [
          if (c.error != null) Text(c.error!, style: const TextStyle(color: Cuida.warn)),
          if (c.meds.isEmpty) const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('Nenhum remédio cadastrado.'))),
          for (final m in c.meds)
            Card(
              child: ListTile(
                leading: Checkbox(
                  key: Key('tomei-${m.id}'),
                  value: m.takenToday,
                  onChanged: canWrite ? (v) => c.markMed(m, v ?? false) : null,
                ),
                title: Text('${m.name} · ${m.dose}', style: TextStyle(decoration: m.takenToday ? TextDecoration.lineThrough : null)),
                subtitle: Text(
                  '${m.time} · ${m.takenToday ? 'tomado hoje' : 'ainda não tomou hoje'}'
                  '${m.stockDays <= 3 ? '\nEstoque para ${m.stockDays} dia(s): hora de comprar' : '\nEstoque para ${m.stockDays} dias'}',
                  style: TextStyle(color: m.stockDays <= 3 ? Cuida.warn : null),
                ),
                isThreeLine: true,
                onTap: canWrite ? () => _edit(context, c, m) : null,
              ),
            ),
        ],
      ),
      if (canWrite)
        Positioned(right: 16, bottom: 16, child: FloatingActionButton.extended(onPressed: () => _edit(context, c), icon: const Icon(Icons.add), label: const Text('Remédio'))),
    ]);
  }
}
