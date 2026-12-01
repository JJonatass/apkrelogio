import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:cuidatech/data/watch_platform.dart';
import 'package:cuidatech/features/solo/solo_home.dart';
import 'package:cuidatech/state/watch_controller.dart';

Future<(MockWatchPlatform, WatchController)> boot(WidgetTester t) async {
  t.view.physicalSize = const Size(400, 800); t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final p = MockWatchPlatform();
  final c = WatchController(p);
  await c.init();
  await t.pumpWidget(ChangeNotifierProvider.value(value: c, child: const MaterialApp(home: SoloHome())));
  return (p, c);
}

void main() {
  agendaTests();
  testWidgets('solo: parear, começar e contagem sem resposta envia quedaPossivel', (t) async {
    final (p, c) = await boot(t);
    await t.enterText(find.byType(TextField), 'AB7K 9M2X Q4T3');
    await t.tap(find.text('Parear')); await t.pumpAndSettle();
    expect(c.snapshot.paired, isTrue);
    await t.tap(find.text('Começar')); await t.pumpAndSettle();
    expect(find.text('Preciso de ajuda'), findsOneWidget);
    p.simulateFall(seconds: 2); await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Você está bem?'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    expect(p.sent, contains(WatchEventType.quedaPossivel));
  });

  testWidgets('solo: "Estou bem" na contagem cancela e não envia nada (RN09)', (t) async {
    final (p, _) = await boot(t);
    await t.enterText(find.byType(TextField), 'AB7K 9M2X Q4T3');
    await t.tap(find.text('Parear')); await t.pumpAndSettle();
    await t.tap(find.text('Começar')); await t.pumpAndSettle();
    p.simulateFall(); await t.pump(const Duration(milliseconds: 100));
    await t.tap(find.text('Estou bem')); await t.pump();
    await t.pump(const Duration(seconds: 31));
    expect(find.text('Cancelado'), findsOneWidget);
    expect(p.sent, isEmpty);
  });
}

// ---- agenda e segundo plano
void agendaTests() {
  testWidgets('solo: lembrete de remédio com Tomei marca como feito', (t) async {
    final (p, c) = await boot(t);
    p.seedAgenda(const [
      AgendaItem(id: 'm1', kind: 'med', title: 'Losartana', detail: '50 mg', time: '00:00'),
      AgendaItem(id: 'r1', kind: 'routine', title: 'Caminhar', time: '23:59'),
    ]);
    await t.enterText(find.byType(TextField), 'AB7K 9M2X Q4T3');
    await t.tap(find.text('Parear')); await t.pumpAndSettle();
    await t.tap(find.text('Começar')); await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Losartana'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Losartana'), findsOneWidget);
    await t.tap(find.byKey(const Key('feito-m1'))); await t.pumpAndSettle();
    expect(p.done, ['m1']);
    expect(find.byKey(const Key('feito-m1')), findsNothing);
    expect(c.snapshot.agenda.firstWhere((i) => i.id == 'm1').done, isTrue);
  });

  testWidgets('solo: desligar em segundo plano pede confirmação', (t) async {
    final (p, c) = await boot(t);
    await t.enterText(find.byType(TextField), 'AB7K 9M2X Q4T3');
    await t.tap(find.text('Parear')); await t.pumpAndSettle();
    await t.tap(find.text('Começar')); await t.pumpAndSettle();
    await t.scrollUntilVisible(find.byKey(const Key('segundo-plano')), 200, scrollable: find.byType(Scrollable).first);
    await t.tap(find.byKey(const Key('segundo-plano'))); await t.pumpAndSettle();
    expect(find.text('Desligar a vigilância?'), findsOneWidget);
    await t.tap(find.text('Continuar vigiando')); await t.pumpAndSettle();
    expect(c.snapshot.tracking, isTrue);
    await t.tap(find.byKey(const Key('segundo-plano'))); await t.pumpAndSettle();
    await t.tap(find.text('Desligar')); await t.pumpAndSettle();
    expect(c.snapshot.tracking, isFalse);
    expect(find.text('Começar'), findsOneWidget);
  });

  test('AgendaItem: atrasado depois de 90 min, "agora" dentro da janela', () {
    const i = AgendaItem(id: 'a', kind: 'med', title: 'X', time: '08:00');
    expect(i.isDue(DateTime(2026, 12, 1, 8, 30)), isTrue);
    expect(i.isLate(DateTime(2026, 12, 1, 8, 30)), isFalse);
    expect(i.isLate(DateTime(2026, 12, 1, 9, 31)), isTrue);
    expect(i.isDue(DateTime(2026, 12, 1, 7, 59)), isFalse);
    expect(i.copyWith(done: true).isLate(DateTime(2026, 12, 1, 12)), isFalse);
  });
}
