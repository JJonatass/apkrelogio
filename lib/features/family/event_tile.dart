import 'package:flutter/material.dart';
import '../../core/cuida_tokens.dart';
import '../../core/util.dart';
import '../../data/care_repository.dart';
import 'fall_event_card.dart';

String eventLabel(String t) => switch (t) {
      'sos' => 'Pediu ajuda',
      'perdido' => 'Disse que está perdido',
      'estouBem' => 'Disse que está bem',
      'teste' => 'Teste do relógio',
      'quedaPossivel' => 'Possível queda',
      'foraArea' => 'Saiu da área combinada',
      _ => t,
    };

/// Um aviso da lista. Queda ganha o cartão completo (S32); os demais, uma linha.
class EventTile extends StatelessWidget {
  final CareEvent ev;
  final String elderName;
  final bool canVerify;
  final VoidCallback onVerify;
  const EventTile({super.key, required this.ev, required this.elderName, required this.canVerify, required this.onVerify});

  @override
  Widget build(BuildContext context) {
    if (ev.type == 'quedaPossivel') {
      return FallEventCard(
        elderName: elderName, occurredAt: ev.occurredAt, receivedAt: ev.receivedAt, status: ev.status, bpm: ev.bpm,
        canVerify: canVerify, onVerify: onVerify,
      );
    }
    final alert = ev.type == 'sos' || ev.type == 'perdido';
    return Card(
      child: ListTile(
        leading: Icon(alert ? Icons.sos : Icons.info_outline, color: alert && ev.status != 'verificado' ? Cuida.danger : Cuida.inkSoft),
        title: Text('${eventLabel(ev.type)} · $elderName'),
        subtitle: Text(
          'No relógio/aparelho: ${when(ev.occurredAt)} · Recebido: ${hhmm(ev.receivedAt)}'
          '${ev.status == 'verificado' ? '\nVerificado por um membro da família' : ev.needsAttention ? '\nRecebido pela família. Ainda ninguém confirmou.' : ''}',
        ),
        isThreeLine: ev.needsAttention || ev.status == 'verificado',
        trailing: (ev.needsAttention && canVerify) ? FilledButton(onPressed: onVerify, child: const Text('Verifiquei')) : null,
      ),
    );
  }
}
