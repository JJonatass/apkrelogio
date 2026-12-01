import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/care_repository.dart';
import '../../state/family_controller.dart';

/// Rotina diária (sem alarme automático nesta versão, como diz a doc): lista de atividades com "feito hoje".
class RoutinePage extends StatelessWidget {
  const RoutinePage({super.key});

  Future<void> _edit(BuildContext context, FamilyController c, [RoutineItem? r]) async {
    final title = TextEditingController(text: r?.title ?? '');
    var time = r?.time ?? '09:00';
    String? err;
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(r == null ? 'Nova atividade' : 'Editar atividade'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: title, decoration: const InputDecoration(labelText: 'Atividade (ex.: caminhar 20 min)')),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Horário: $time'),
              trailing: const Icon(Icons.schedule),
              onTap: () async {
                final p = time.split(':');
                final t = await showTimePicker(context: ctx, initialTime: TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1])));
                if (t != null) set(() => time = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
              },
            ),
            if (err != null) Text(err!, style: const TextStyle(color: Colors.red)),
          ]),
          actions: [
            if (r != null) TextButton(onPressed: () => Navigator.pop(ctx, 'del'), child: const Text('Apagar', style: TextStyle(color: Colors.red))),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () {
                if (title.text.trim().isEmpty) { set(() => err = 'Informe a atividade.'); return; }
                Navigator.pop(ctx, 'ok');
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    try {
      if (action == 'del') await c.deleteRoutine(r!.id);
      if (action == 'ok') await c.saveRoutine(RoutineItem(id: r?.id ?? '', title: title.text, time: time));
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Não foi possível salvar.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<FamilyController>();
    final can = c.canWrite;
    return Scaffold(
      appBar: AppBar(title: const Text('Rotina diária')),
      floatingActionButton: can ? FloatingActionButton.extended(onPressed: () => _edit(context, c), icon: const Icon(Icons.add), label: const Text('Atividade')) : null,
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 88), children: [
        if (c.routine.isEmpty) const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('Nenhuma atividade cadastrada.'))),
        for (final r in c.routine)
          Card(
            child: ListTile(
              leading: Checkbox(key: Key('fiz-${r.id}'), value: r.doneToday, onChanged: can ? (v) => c.markRoutine(r, v ?? false) : null),
              title: Text(r.title, style: TextStyle(decoration: r.doneToday ? TextDecoration.lineThrough : null)),
              subtitle: Text('${r.time} · ${r.doneToday ? 'feito hoje' : 'ainda não feito hoje'}'),
              onTap: can ? () => _edit(context, c, r) : null,
            ),
          ),
        const Padding(padding: EdgeInsets.only(top: 12), child: Text('Não há alarme automático nesta versão.', style: TextStyle(fontSize: 12))),
      ]),
    );
  }
}
