import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/cuida_tokens.dart';
import 'data/watch_platform.dart';
import 'data/care_repository.dart';
import 'features/solo/solo_home.dart';
import 'main.dart' show CuidaApp;
import 'state/watch_controller.dart';

/// APK de TESTE da versão "só celular": usa os sensores REAIS (acelerômetro, giroscópio), o serviço
/// e as notificações de verdade, mas sem servidor: o pareamento aceita qualquer código de 12 caracteres
/// e os avisos aparecem num registro na própria tela, em vez de serem enviados.
///   flutter run --flavor solo -t lib/main_solo_demo.dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final platform = MethodChannelWatchPlatform();
  await platform.configureDemo();
  final controller = WatchController(platform);
  await controller.init();
  runApp(MultiProvider(
    providers: [
      Provider<MethodChannelWatchPlatform>.value(value: platform),
      ChangeNotifierProvider.value(value: controller),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'CuidaTech Queda (teste)',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Cuida.primary, scaffoldBackgroundColor: Cuida.surface),
      home: const DemoTabs(),
    ),
  ));
}

/// Duas abas: a detecção de queda com sensores reais e o app completo da família com dados simulados
/// (painel, alertas, saúde, remédios, perfil, rotina, áreas, relatório).
class DemoTabs extends StatefulWidget {
  const DemoTabs({super.key});
  @override
  State<DemoTabs> createState() => _DemoTabsState();
}

class _DemoTabsState extends State<DemoTabs> {
  int _i = 0;
  final _repo = MockCareRepository();

  @override
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(index: _i, children: [
          const DemoShell(),
          CuidaApp(repo: _repo, live: false),
        ]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _i,
          onDestinationSelected: (v) => setState(() => _i = v),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.sensors), label: 'Queda (sensores)'),
            NavigationDestination(icon: Icon(Icons.family_restroom), label: 'App da família'),
          ],
        ),
      );
}

class DemoShell extends StatelessWidget {
  const DemoShell({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.read<MethodChannelWatchPlatform>();
    final s = context.watch<WatchController>().snapshot;
    return Column(children: [
      const Expanded(child: SoloHome()),
      Material(
        color: const Color(0xFF263238),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('MODO TESTE · sensores reais, nada é enviado',
                  style: TextStyle(color: Colors.amber, fontSize: 12, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(
                'Aceleração ${s.accel.toStringAsFixed(1)} m/s² (parado ≈ 9,8)   ·   Giro ${s.gyro.toStringAsFixed(1)} rad/s',
                key: const Key('live'),
                style: const TextStyle(color: Colors.white, fontSize: 13, fontFeatures: [FontFeature.tabularFigures()]),
              ),
              const SizedBox(height: 4),
              if (s.events.isEmpty)
                const Text('Avisos "enviados" aparecem aqui.', style: TextStyle(color: Colors.white54, fontSize: 12))
              else
                for (final e in s.events.take(4)) Text(e, style: const TextStyle(color: Colors.white70, fontSize: 12)),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: s.tracking && s.phase != Phase.countdown ? p.simulateFall : null,
                  icon: const Icon(Icons.personal_injury_outlined, size: 18),
                  label: const Text('Simular queda'),
                ),
              ),
            ]),
          ),
        ),
      ),
    ]);
  }
}
