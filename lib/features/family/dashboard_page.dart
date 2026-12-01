import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/cuida_tokens.dart';
import '../../core/util.dart';
import '../../data/care_repository.dart';
import '../../state/family_controller.dart';
import '../elder/elder_home_page.dart';
import 'event_tile.dart';

/// T02 · Início: o que precisa de atenção agora e o resumo do dia.
class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<FamilyController>();
    final e = c.elder!;
    final next = c.meds.where((m) => !m.takenToday).toList();
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      children: [
        if (c.error != null) Padding(padding: const EdgeInsets.all(8), child: Text(c.error!, style: const TextStyle(color: Cuida.warn))),
        if (c.attention.isNotEmpty) ...[
          const Padding(padding: EdgeInsets.fromLTRB(4, 4, 4, 6), child: Text('Precisa de atenção', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Cuida.danger))),
          for (final ev in c.attention)
            EventTile(ev: ev, elderName: e.name, canVerify: e.canVerify, onVerify: () => c.verify(ev.id)),
        ] else
          Card(
            color: const Color(0xFFE8F3EE),
            child: ListTile(
              leading: const Icon(Icons.check_circle, color: Cuida.ok),
              title: const Text('Nenhum aviso pendente'),
              subtitle: Text(c.events.isEmpty ? 'Sem avisos recentes.' : 'Último aviso: ${when(c.events.first.occurredAt)}'),
            ),
          ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: const Icon(Icons.medication),
            title: Text(c.meds.isEmpty ? 'Remédios' : 'Remédios hoje: ${c.medsTaken} de ${c.meds.length}'),
            subtitle: Text(c.meds.isEmpty
                ? 'Nenhum remédio cadastrado.'
                : next.isEmpty ? 'Todos tomados.' : 'Falta: ${next.map((m) => '${m.name} (${m.time})').join(', ')}'),
          ),
        ),
        if (c.routine.isNotEmpty)
          Card(
            child: ListTile(
              leading: const Icon(Icons.checklist),
              title: Text('Rotina hoje: ${c.routineDone} de ${c.routine.length}'),
              subtitle: Text(c.routineDone == c.routine.length ? 'Tudo feito.' : 'Falta: ${c.routine.where((r) => !r.doneToday).map((r) => r.title).join(', ')}'),
            ),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Últimos sinais', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (c.vitals.isEmpty) const Text('Nenhum registro ainda.', style: TextStyle(color: Cuida.inkSoft)),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final k in VitalKind.values)
                  if (c.latest(k) != null)
                    Chip(label: Text('${k.label}: ${c.latest(k)!.text}')),
              ]),
            ]),
          ),
        ),
        Card(
          child: ListTile(
            leading: Icon(Icons.watch, color: e.watchLinked ? Cuida.ok : Cuida.inkSoft),
            title: Text(e.watchLinked ? 'Relógio vinculado' : 'Sem relógio vinculado'),
            subtitle: Text(e.watchLinked ? 'Quedas e pedidos de ajuda chegam em Avisos.' : e.canPair ? 'Pareie pelo Perfil → Relógio.' : 'O responsável pode vincular em Perfil.'),
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.elderly),
          label: const Text('Abrir modo idoso neste aparelho'),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ElderHomePage())),
        ),
      ],
    );
  }
}
