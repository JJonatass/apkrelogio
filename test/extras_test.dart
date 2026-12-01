import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:cuidatech/data/care_repository.dart';
import 'package:cuidatech/features/report/report_builder.dart';
import 'package:cuidatech/features/report/report_page.dart';
import 'package:cuidatech/main.dart';
import 'package:cuidatech/state/family_controller.dart';

Future<void> pumpApp(WidgetTester t, MockCareRepository repo) async {
  t.view.physicalSize = const Size(800, 1800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(CuidaApp(repo: repo, live: false));
  await t.pumpAndSettle();
}

Future<void> openProfile(WidgetTester t, String item) async {
  await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Perfil')));
  await t.pumpAndSettle();
  await t.tap(find.text(item));
  await t.pumpAndSettle();
}

void main() {
  // ------------------------------------------------------------ rotina
  testWidgets('rotina: marcar como feita atualiza o início', (t) async {
    await pumpApp(t, MockCareRepository());
    expect(find.textContaining('Rotina hoje: 0 de 2'), findsOneWidget);
    await openProfile(t, 'Rotina diária');
    expect(find.textContaining('Caminhar 20 minutos'), findsOneWidget);
    await t.tap(find.byKey(const Key('fiz-r1')));
    await t.pumpAndSettle();
    expect(find.textContaining('07:00 · feito hoje'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Início')));
    await t.pumpAndSettle();
    expect(find.textContaining('Rotina hoje: 1 de 2'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('rotina: modo idoso mostra "Fiz"', (t) async {
    await pumpApp(t, MockCareRepository());
    await openProfile(t, 'Modo idoso');
    await t.tap(find.byKey(const Key('fiz-r1')));
    await t.pumpAndSettle();
    expect(find.textContaining('Caminhar'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('rotina: quem só visualiza não marca', (t) async {
    await pumpApp(t, MockCareRepository(role: Role.visualizacao));
    await openProfile(t, 'Rotina diária');
    expect(t.widget<Checkbox>(find.byKey(const Key('fiz-r1'))).onChanged, isNull);
    expect(find.text('Atividade'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  // ------------------------------------------------------------ áreas
  testWidgets('áreas: lista, desliga e valida o cadastro', (t) async {
    await pumpApp(t, MockCareRepository());
    await openProfile(t, 'Áreas combinadas');
    expect(find.textContaining('Raio de 300 m · avisa após 5 min fora · ativa'), findsOneWidget);
    await t.tap(find.byKey(const Key('area-g1')));
    await t.pumpAndSettle();
    expect(find.textContaining('desligada'), findsOneWidget);

    await t.tap(find.text('Área'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).at(0), 'Padaria');
    await t.enterText(find.byType(TextField).at(1), '10');
    await t.enterText(find.byType(TextField).at(2), '-8.05');
    await t.enterText(find.byType(TextField).at(3), '-34.88');
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();
    expect(find.textContaining('entre 50 e 5000'), findsOneWidget);
    await t.enterText(find.byType(TextField).at(1), '200');
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();
    expect(find.textContaining('só vale se a pessoa concordou'), findsOneWidget); // consentimento obrigatório
    await t.tap(find.byType(CheckboxListTile));
    await t.pump();
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();
    expect(find.text('Padaria'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('áreas: latitude inválida é recusada', (t) async {
    await pumpApp(t, MockCareRepository());
    await openProfile(t, 'Áreas combinadas');
    await t.tap(find.text('Área'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).at(0), 'X');
    await t.enterText(find.byType(TextField).at(2), '95');
    await t.enterText(find.byType(TextField).at(3), '-34');
    await t.tap(find.byType(CheckboxListTile));
    await t.pump();
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();
    expect(find.text('Informe uma posição válida.'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  // ------------------------------------------------------------ relatório
  Vital v(VitalKind k, double a, double? b, int daysAgo) => Vital('x$daysAgo$a', k, a, b, DateTime.now().subtract(Duration(days: daysAgo)));

  test('estatísticas dos sinais (mín, máx, média, último)', () {
    final s = vitalStats([
      v(VitalKind.pressao, 120, 80, 1), v(VitalKind.pressao, 140, 90, 2), v(VitalKind.glicose, 100, null, 1),
    ]);
    expect(s.length, 2);
    final p = s.firstWhere((x) => x.kind == VitalKind.pressao);
    expect(p.count, 2);
    expect(p.minText, '120/80');
    expect(p.maxText, '140/90');
    expect(p.avgText, '130/85');
    expect(p.last.value, 120); // o mais recente
  });

  test('o período filtra sinais e eventos, e testes não entram', () {
    final now = DateTime(2026, 11, 30, 12);
    CareEvent ev(String type, int daysAgo) => CareEvent('e$type$daysAgo', type, 'recebido', now.subtract(Duration(days: daysAgo)), now.subtract(Duration(days: daysAgo)), null);
    final d = ReportData.build(
      familyName: 'F', elder: ElderDetail('Lúcia', 79, 'O+', ['dipirona'], [], ''), contacts: [], meds: [], routine: [],
      allVitals: [Vital('a', VitalKind.peso, 60, null, now.subtract(const Duration(days: 3))), Vital('b', VitalKind.peso, 61, null, now.subtract(const Duration(days: 40)))],
      allEvents: [ev('sos', 2), ev('teste', 1), ev('quedaPossivel', 20), ev('sos', 60)], days: 30, now: now,
    );
    expect(d.vitals.length, 1);
    expect(d.events.map((e) => e.type), ['sos', 'quedaPossivel']);
  });

  test('gera um PDF válido com acentos e dados', () async {
    final now = DateTime.now();
    final d = ReportData.build(
      familyName: 'Família Oliveira',
      elder: ElderDetail('Lúcia Conceição', 79, 'O+', ['dipirona'], ['hipertensão'], 'Usa bengala — caminha devagar ✓'),
      contacts: [ContactInfo(name: 'Marina', relation: 'Filha', phone: '81999990000')],
      meds: [Medication(name: 'Losartana', dose: '50 mg', time: '08:00')],
      routine: [RoutineItem(title: 'Caminhar', time: '07:00')],
      allVitals: [v(VitalKind.pressao, 128, 82, 1), v(VitalKind.glicose, 104, null, 2)],
      allEvents: [CareEvent('q', 'quedaPossivel', 'verificado', now, now, 88)],
      days: 30,
    );
    final Uint8List bytes = await buildReportPdf(d); // inclui "—" e "✓": fora do Latin-1, não podem derrubar
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(1500));
  });

  testWidgets('relatório: gera, audita e entrega o arquivo', (t) async {
    final repo = MockCareRepository();
    final c = FamilyController(repo);
    Uint8List? out;
    String? name;
    await c.load();
    await t.pumpWidget(ChangeNotifierProvider.value(
      value: c,
      child: MaterialApp(home: ReportPage(output: (b, n) async { out = b; name = n; })),
    ));
    await t.tap(find.text('90 dias'));
    await t.pump();
    await t.tap(find.text('Gerar PDF'));
    for (var i = 0; i < 5; i++) { await t.pump(const Duration(milliseconds: 200)); }
    await t.pump();
    expect(out, isNotNull);
    expect(String.fromCharCodes(out!.take(5)), '%PDF-');
    expect(name, 'relatorio-lúcia-90d.pdf');
    expect(repo.exports, [90]); // exportação auditada
    await t.pumpWidget(const SizedBox());
    c.dispose();
  });
}
