import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/cuida_tokens.dart';
import '../../data/care_repository.dart';
import '../../state/family_controller.dart';
import 'event_tile.dart';

/// T03 · Avisos: histórico completo com filtros. Mostra o horário do relógio e o de recebimento (RN08).
class AlertsPage extends StatefulWidget {
  const AlertsPage({super.key});
  @override
  State<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends State<AlertsPage> {
  String _f = 'todos';

  bool _match(CareEvent e) => switch (_f) {
        'quedas' => e.type == 'quedaPossivel',
        'ajuda' => e.type == 'sos' || e.type == 'perdido',
        'pendentes' => e.needsAttention,
        _ => true,
      };

  @override
  Widget build(BuildContext context) {
    final c = context.watch<FamilyController>();
    final e = c.elder!;
    final list = c.events.where(_match).toList();
    Widget chip(String id, String label) => ChoiceChip(label: Text(label), selected: _f == id, onSelected: (_) => setState(() => _f = id));
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      children: [
        Wrap(spacing: 8, children: [chip('todos', 'Todos'), chip('pendentes', 'Pendentes'), chip('quedas', 'Quedas'), chip('ajuda', 'Pedidos de ajuda')]),
        const SizedBox(height: 8),
        if (c.error != null) Text(c.error!, style: const TextStyle(color: Cuida.warn)),
        if (list.isEmpty) const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('Nenhum aviso aqui.'))),
        for (final ev in list) EventTile(ev: ev, elderName: e.name, canVerify: e.canVerify, onVerify: () => c.verify(ev.id)),
      ],
    );
  }
}
