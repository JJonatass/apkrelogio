import 'package:flutter/material.dart';
import '../../core/cuida_tokens.dart';
import '../../data/watch_platform.dart';

/// Lista "Hoje": remédios e rotina com o botão Tomei/Fiz. Usada no relógio (escuro) e no celular (claro).
class AgendaList extends StatelessWidget {
  final List<AgendaItem> items;
  final void Function(String id) onDone;
  final bool dark;
  final DateTime? now; // para teste
  const AgendaList({super.key, required this.items, required this.onDone, this.dark = false, this.now});

  @override
  Widget build(BuildContext context) {
    final t = now ?? DateTime.now();
    final fg = dark ? Colors.white : Cuida.ink;
    final soft = dark ? Colors.white70 : Cuida.inkSoft;
    final big = !dark;
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(8),
        child: Text('Nada na agenda de hoje.', textAlign: TextAlign.center, style: TextStyle(color: soft, fontSize: big ? 16 : 12)),
      );
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      for (final i in items)
        Container(
          key: Key('agenda-${i.id}'),
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: EdgeInsets.symmetric(horizontal: big ? 12 : 8, vertical: big ? 8 : 5),
          decoration: BoxDecoration(
            color: i.isDue(t) ? (dark ? const Color(0xFF3E2B00) : const Color(0xFFFFF3E0)) : (dark ? const Color(0xFF1A1A1A) : Colors.white),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: i.isDue(t) ? Cuida.warn : (dark ? Colors.white12 : const Color(0xFFE0E6E3))),
          ),
          child: Row(children: [
            Icon(i.isMed ? Icons.medication_outlined : Icons.directions_walk, size: big ? 26 : 18, color: i.done ? Cuida.ok : soft),
            SizedBox(width: big ? 10 : 6),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(i.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: fg, fontSize: big ? 17 : 13, fontWeight: FontWeight.w700)),
                Text(
                  [i.time, if (i.detail.isNotEmpty) i.detail, if (i.done) 'feito' else if (i.isLate(t)) 'atrasado' else if (i.isDue(t)) 'agora'].join(' · '),
                  style: TextStyle(color: i.isLate(t) ? Cuida.danger : soft, fontSize: big ? 14 : 11),
                ),
              ]),
            ),
            if (i.done)
              Icon(Icons.check_circle, color: Cuida.ok, size: big ? 28 : 20)
            else
              FilledButton(
                key: Key('feito-${i.id}'),
                style: FilledButton.styleFrom(
                  backgroundColor: Cuida.ok,
                  minimumSize: Size(big ? 80 : 56, big ? 44 : 36),
                  padding: EdgeInsets.symmetric(horizontal: big ? 14 : 8),
                ),
                onPressed: () => onDone(i.id),
                child: Text(i.isMed ? 'Tomei' : 'Fiz', style: TextStyle(fontSize: big ? 16 : 12, fontWeight: FontWeight.w800)),
              ),
          ]),
        ),
    ]);
  }
}
