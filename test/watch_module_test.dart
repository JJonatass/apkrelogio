import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:cuidatech/core/cuida_tokens.dart';
import 'package:cuidatech/data/pairing_repository.dart';
import 'package:cuidatech/data/watch_platform.dart';
import 'package:cuidatech/features/family/fall_event_card.dart';
import 'package:cuidatech/features/watch/watch_home.dart';
import 'package:cuidatech/state/watch_controller.dart';

Future<(MockWatchPlatform, WatchController)> boot(WidgetTester t, {Size size = const Size(200, 200)}) async {
  t.view.physicalSize = size; t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final p = MockWatchPlatform();
  final c = WatchController(p);
  await c.init();
  await t.pumpWidget(ChangeNotifierProvider.value(
    value: c, child: const MaterialApp(home: WatchHome())));
  return (p, c);
}

void main() {
  test('formFactorOf: < 260 px é relógio', () {
    expect(formFactorOf(200), FormFactor.watch);
    expect(formFactorOf(259), FormFactor.watch);
    expect(formFactorOf(360), FormFactor.phone);
  });

  test('código é exibido agrupado 4-4-4', () {
    expect(PairingCode('AB7K9M2XQ4T3', DateTime.now()).grouped, 'AB7K 9M2X Q4T3');
  });

  testWidgets('código inválido mostra erro e não pareia', (t) async {
    final (p, c) = await boot(t);
    await t.enterText(find.byType(TextField), 'ZZZZ ZZZZ ZZZZ');
    await t.tap(find.text('Parear')); await t.pumpAndSettle();
    expect(find.text('Código inválido ou expirado'), findsOneWidget);
    expect(c.snapshot.paired, isFalse);
  });

  testWidgets('CT12: relógio em 200 px não estoura o layout (3 botões + status)', (t) async {
    final (p, c) = await boot(t);
    await p.pair('AB7K9M2XQ4T3'); await p.startTracking(); await t.pumpAndSettle();
    expect(find.text('Preciso de ajuda'), findsOneWidget);
    expect(find.text('Estou bem'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('CT11: sem resposta na contagem envia quedaPossivel', (t) async {
    final (p, c) = await boot(t);
    await p.pair('AB7K9M2XQ4T3'); await p.startTracking();
    p.simulateFall(seconds: 3);
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Você está bem?'), findsOneWidget);
    await t.pump(const Duration(seconds: 4));
    expect(p.sent, [WatchEventType.quedaPossivel]);
  });

  testWidgets('RN09: "Estou bem" na contagem cancela e não envia nada', (t) async {
    final (p, c) = await boot(t);
    await p.pair('AB7K9M2XQ4T3'); await p.startTracking();
    p.simulateFall(seconds: 30);
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(find.text('Estou bem')); await t.pump();
    await t.pump(const Duration(seconds: 31));
    expect(p.sent, isEmpty);
    expect(find.text('Cancelado'), findsOneWidget);
  });

  testWidgets('CT18/RF24: sem rede mostra aviso esperando conexão', (t) async {
    final (p, c) = await boot(t);
    await p.pair('AB7K9M2XQ4T3'); await p.startTracking();
    p.online = false;
    await c.sos(); await t.pumpAndSettle();
    expect(find.textContaining('esperando conexão'), findsOneWidget);
  });

  testWidgets('RN08/RN10: cartão separa horários e não diz "socorrido"', (t) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: FallEventCard(
      elderName: 'Lúcia', occurredAt: DateTime(2026, 11, 30, 14, 2), receivedAt: DateTime(2026, 11, 30, 14, 3),
      status: 'recebido', bpm: 88, canVerify: true, onVerify: () {}))));
    expect(find.textContaining('No relógio: 14:02 · Recebido: 14:03'), findsOneWidget);
    expect(find.textContaining('Ainda ninguém confirmou'), findsOneWidget);
    expect(find.text('Verifiquei'), findsOneWidget);
    expect(find.textContaining('socorr'), findsNothing);
  });

  testWidgets('relógio: agenda de hoje abre, mostra o remédio e o Tomei marca', (t) async {
    final (p, c) = await boot(t);
    p.seedAgenda(const [AgendaItem(id: 'm1', kind: 'med', title: 'Losartana', detail: '50 mg', time: '00:00')]);
    await p.pair('AB7K9M2XQ4T3'); await p.startTracking();
    await t.pump(const Duration(milliseconds: 100));
    await t.scrollUntilVisible(find.byKey(const Key('abrir-agenda')), 100, scrollable: find.byType(Scrollable).first);
    await t.tap(find.byKey(const Key('abrir-agenda'))); await t.pumpAndSettle();
    expect(find.text('Losartana'), findsOneWidget);
    await t.tap(find.byKey(const Key('feito-m1'))); await t.pumpAndSettle();
    expect(p.done, ['m1']);
  });
}
