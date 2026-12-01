import 'package:flutter/material.dart';
import '../../core/cuida_tokens.dart';

/// S32: cartão de "Possível queda" na lista de eventos da família.
/// RN08: mostra horário do relógio e horário de recebimento separados.
/// RN10: "Recebido" nunca é apresentado como "socorrido".
class FallEventCard extends StatelessWidget {
  final String elderName;
  final DateTime occurredAt;
  final DateTime receivedAt;
  final String status; // naFila | recebido | verificado
  final int? bpm;
  final bool canVerify; // cuidador/responsável
  final VoidCallback? onVerify;
  final DateTime? now;

  const FallEventCard({
    super.key,
    required this.elderName,
    required this.occurredAt,
    required this.receivedAt,
    required this.status,
    this.bpm,
    this.canVerify = false,
    this.onVerify,
    this.now,
  });

  static String hhmm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  /// "Prazo encerrado": o idoso não respondeu dentro da contagem, então o aviso é real.
  @override
  Widget build(BuildContext context) {
    final verified = status == 'verificado';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.warning_amber_rounded, color: verified ? Cuida.inkSoft : Cuida.danger),
            const SizedBox(width: 8),
            Expanded(child: Text('Possível queda · $elderName', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
          ]),
          const SizedBox(height: 4),
          const Text('Prazo encerrado: não houve resposta no relógio.'),
          const SizedBox(height: 4),
          Text('No relógio: ${hhmm(occurredAt)} · Recebido: ${hhmm(receivedAt)}', style: const TextStyle(color: Cuida.inkSoft)),
          if (bpm != null) Text('Pulso na hora: $bpm bpm', style: const TextStyle(color: Cuida.inkSoft)),
          const SizedBox(height: 4),
          Text(
            verified ? 'Verificado por um membro da família' : 'Recebido pela família. Ainda ninguém confirmou.',
            style: TextStyle(color: verified ? Cuida.ok : Cuida.warn, fontWeight: FontWeight.w600),
          ),
          if (!verified && canVerify)
            Align(alignment: Alignment.centerRight, child: FilledButton(onPressed: onVerify, child: const Text('Verifiquei'))),
        ]),
      ),
    );
  }
}
