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
