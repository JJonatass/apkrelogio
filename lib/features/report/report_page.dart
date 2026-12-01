import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import '../../core/cuida_tokens.dart';
import '../../state/family_controller.dart';
import 'report_builder.dart';

typedef PdfOutput = Future<void> Function(Uint8List bytes, String filename);

Future<void> _defaultOutput(Uint8List bytes, String filename) async {
  await Printing.layoutPdf(onLayout: (_) async => bytes, name: filename);
}

/// Relatório de consulta em PDF (doc: export-report). Todos os papéis da família podem gerar; cada exportação é auditada.
class ReportPage extends StatefulWidget {
  final PdfOutput output;
  const ReportPage({super.key, this.output = _defaultOutput});
  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  int _days = 30;
  bool _busy = false;
  String? _error;

  Future<void> _generate() async {
    final c = context.read<FamilyController>();
    setState(() { _busy = true; _error = null; });
    try {
      final elder = c.elder!;
      final data = ReportData.build(
        familyName: c.family?.name ?? '',
        elder: await c.repo.elderDetail(elder.id),
        contacts: await c.repo.contacts(elder.id),
        meds: c.meds,
        routine: c.routine,
        allVitals: c.vitals,
        allEvents: c.events,
        days: _days,
      );
      final bytes = await buildReportPdf(data);
      await c.repo.logReportExport(elder.id, _days);
      await widget.output(bytes, 'relatorio-${elder.name.split(' ').first.toLowerCase()}-${_days}d.pdf');
    } catch (_) {
      _error = 'Não foi possível gerar o relatório. Tente de novo.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<FamilyController>();
    final from = DateTime.now().subtract(Duration(days: _days));
    final nV = c.vitals.where((v) => v.at.isAfter(from)).length;
    final nE = c.events.where((e) => e.occurredAt.isAfter(from) && e.type != 'teste').length;
    return Scaffold(
      appBar: AppBar(title: const Text('Relatório para consulta')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Um PDF com a ficha, remédios, sinais e ocorrências para levar ao médico.'),
        const SizedBox(height: 16),
        const Text('Período', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          for (final d in const [7, 30, 90])
            ChoiceChip(label: Text('$d dias'), selected: _days == d, onSelected: (_) => setState(() => _days = d)),
        ]),
        const SizedBox(height: 16),
        Card(child: ListTile(
          leading: const Icon(Icons.summarize),
          title: Text('${c.elder!.name}: $nV registros de sinais e $nE ocorrências'),
          subtitle: const Text('Considera os registros mais recentes carregados no aplicativo (até 200 sinais e 100 avisos).'),
        )),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: Colors.red))),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _busy ? null : _generate,
          icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.picture_as_pdf),
          label: const Text('Gerar PDF'),
        ),
        const SizedBox(height: 12),
        const Text('O arquivo é gerado neste aparelho. Ao compartilhar, os dados de saúde saem do aplicativo: envie só a quem precisa.', style: TextStyle(color: Cuida.inkSoft, fontSize: 12)),
      ]),
    );
  }
}
