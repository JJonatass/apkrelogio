import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../core/util.dart';
import '../../data/care_repository.dart';

/// Tudo que entra no relatório de consulta (doc: export-report). Montado no aparelho: os dados não passam por terceiros.
class ReportData {
  final String familyName;
  final ElderDetail elder;
  final List<ContactInfo> contacts;
  final List<Medication> meds;
  final List<RoutineItem> routine;
  final List<Vital> vitals; // já filtrados pelo período
  final List<CareEvent> events; // já filtrados pelo período
  final int days;
  final DateTime generatedAt;
  ReportData({
    required this.familyName, required this.elder, required this.contacts, required this.meds, required this.routine,
    required this.vitals, required this.events, required this.days, required this.generatedAt,
  });

  /// Filtra pelo período e tira os eventos de teste.
  factory ReportData.build({
    required String familyName, required ElderDetail elder, required List<ContactInfo> contacts,
    required List<Medication> meds, required List<RoutineItem> routine,
    required List<Vital> allVitals, required List<CareEvent> allEvents, required int days, DateTime? now,
  }) {
    final n = now ?? DateTime.now();
    final from = n.subtract(Duration(days: days));
    return ReportData(
      familyName: familyName, elder: elder, contacts: contacts, meds: meds, routine: routine,
      vitals: allVitals.where((v) => v.at.isAfter(from)).toList(),
      events: allEvents.where((e) => e.occurredAt.isAfter(from) && e.type != 'teste').toList(),
      days: days, generatedAt: n,
    );
  }
}

class VitalStats {
  final VitalKind kind;
  final int count;
  final double min, max, avg;
  final double? min2, max2, avg2; // só pressão (diastólica)
  final Vital last;
  VitalStats(this.kind, this.count, this.min, this.max, this.avg, this.min2, this.max2, this.avg2, this.last);

  static String _n(double v) => v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1).replaceAll('.', ',');
  String _pair(double a, double? b) => b == null ? _n(a) : '${_n(a)}/${_n(b)}';
  String get minText => _pair(min, min2);
  String get maxText => _pair(max, max2);
  String get avgText => _pair(avg, avg2);
}

List<VitalStats> vitalStats(List<Vital> vitals) {
  final out = <VitalStats>[];
  for (final k in VitalKind.values) {
    final l = vitals.where((v) => v.kind == k).toList()..sort((a, b) => b.at.compareTo(a.at));
    if (l.isEmpty) continue;
    final a = l.map((v) => v.value).toList();
    double avg(List<double> x) => x.reduce((p, q) => p + q) / x.length;
    List<double>? b = k.hasSecond ? [for (final v in l) if (v.value2 != null) v.value2!] : null;
    if (b != null && b.isEmpty) b = null;
    out.add(VitalStats(
      k, l.length, a.reduce((p, q) => p < q ? p : q), a.reduce((p, q) => p > q ? p : q), avg(a),
      b?.reduce((p, q) => p < q ? p : q), b?.reduce((p, q) => p > q ? p : q), b == null ? null : avg(b), l.first,
    ));
  }
  return out;
}

/// As fontes padrão do PDF cobrem Latin-1 (acentos do português). Qualquer outro símbolo vira "?".
String _t(String s) => s.runes.map((r) => r <= 0xFF ? String.fromCharCode(r) : '?').join();

String _eventName(String t) => switch (t) {
      'sos' => 'Pedido de ajuda',
      'perdido' => 'Disse que estava perdido',
      'estouBem' => 'Avisou que estava bem',
      'quedaPossivel' => 'Possivel queda',
      'foraArea' => 'Saiu da area combinada',
      _ => t,
    };

Future<Uint8List> buildReportPdf(ReportData d) async {
  final doc = pw.Document(title: 'Relatorio de acompanhamento', author: 'CuidaTech');
  final h = pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold);
  final small = pw.TextStyle(fontSize: 9, color: PdfColors.grey700);
  pw.Widget sec(String t) => pw.Padding(padding: const pw.EdgeInsets.only(top: 14, bottom: 4), child: pw.Text(_t(t), style: h));
  pw.Widget kv(String k, String v) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 2),
        child: pw.RichText(text: pw.TextSpan(children: [
          pw.TextSpan(text: _t('$k: '), style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.TextSpan(text: _t(v.isEmpty ? '-' : v)),
        ])),
      );
  pw.Widget table(List<String> head, List<List<String>> rows) => pw.TableHelper.fromTextArray(
        headers: head.map(_t).toList(),
        data: [for (final r in rows) r.map(_t).toList()],
        headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
        cellStyle: const pw.TextStyle(fontSize: 10),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      );

  final stats = vitalStats(d.vitals);
  final events = [...d.events]..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    footer: (c) => pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
      pw.Text(_t('Registro informativo. Nao substitui a avaliacao de um profissional de saude.'), style: small),
      pw.Text('${c.pageNumber}/${c.pagesCount}', style: small),
    ]),
    build: (c) => [
      pw.Text('Relatorio de acompanhamento', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
      pw.Text(_t('Periodo: ultimos ${d.days} dias  |  Gerado em ${dayMonth(d.generatedAt)}/${d.generatedAt.year} ${hhmm(d.generatedAt)}  |  ${d.familyName}'), style: small),
      sec('Dados da pessoa'),
      kv('Nome', d.elder.name),
      kv('Idade', '${d.elder.age} anos'),
      kv('Tipo sanguineo', d.elder.bloodType ?? ''),
      kv('Alergias', d.elder.allergies.join(', ')),
      kv('Condicoes de saude', d.elder.conditions.join(', ')),
      kv('Observacoes', d.elder.notes),
      sec('Medicamentos em uso'),
      d.meds.isEmpty
          ? pw.Text('Nenhum cadastrado.')
          : table(['Medicamento', 'Dose', 'Horario'], [for (final m in d.meds) [m.name, m.dose, m.time]]),
      sec('Sinais registrados no periodo'),
      stats.isEmpty
          ? pw.Text('Nenhum registro no periodo.')
          : table(['Sinal', 'Registros', 'Minimo', 'Maximo', 'Media', 'Ultimo'], [
              for (final s in stats)
                [s.kind.label, '${s.count}', s.minText, s.maxText, s.avgText, '${s.last.text} (${dayMonth(s.last.at)})'],
            ]),
      sec('Ocorrencias no periodo'),
      events.isEmpty
          ? pw.Text('Nenhuma ocorrencia.')
          : table(['Data e hora', 'Ocorrencia', 'Situacao'], [
              for (final e in events.take(40))
                ['${dayMonth(e.occurredAt)} ${hhmm(e.occurredAt)}', _eventName(e.type), e.status == 'verificado' ? 'Verificada pela familia' : 'Sem verificacao registrada'],
            ]),
      if (d.routine.isNotEmpty) ...[
        sec('Rotina combinada'),
        table(['Atividade', 'Horario'], [for (final r in d.routine) [r.title, r.time]]),
      ],
      sec('Contatos de emergencia'),
      d.contacts.isEmpty
          ? pw.Text('Nenhum cadastrado.')
          : table(['Nome', 'Parentesco', 'Telefone'], [for (final x in d.contacts) [x.name, x.relation, x.phone]]),
    ],
  ));
  return doc.save();
}
