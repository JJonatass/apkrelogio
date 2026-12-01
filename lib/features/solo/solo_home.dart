import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/cuida_tokens.dart';
import '../../data/watch_platform.dart';
import '../../state/watch_controller.dart';
import '../shared/agenda_list.dart';

/// Tela da versão "só celular". Letras grandes, uma ação por vez; mesmas regras do relógio:
/// RN09 ("Estou bem" só cancela a contagem), RN10 ("entregue" não é "socorro a caminho").
class SoloHome extends StatelessWidget {
  const SoloHome({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<WatchController>();
    final s = c.snapshot;
    final Widget body;
    if (!s.paired) {
      body = _Unpaired(c);
    } else if (s.phase == Phase.countdown) {
      body = _Countdown(c);
    } else if (s.phase == Phase.cancelled) {
      body = const _Notice('Cancelado', 'Nenhum aviso foi enviado.', Cuida.ok);
    } else if (!s.tracking) {
      body = _Start(c);
    } else {
      body = _Home(c);
    }
    return Scaffold(
      backgroundColor: s.phase == Phase.countdown ? const Color(0xFFFFF3E0) : Cuida.surface,
      body: SafeArea(child: Padding(padding: const EdgeInsets.all(20), child: Center(child: body))),
    );
  }
}

class _Unpaired extends StatefulWidget {
  final WatchController c;
  const _Unpaired(this.c);
  @override
  State<_Unpaired> createState() => _UnpairedState();
}

class _UnpairedState extends State<_Unpaired> {
  final _t = TextEditingController();
  @override
  void dispose() { _t.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return SingleChildScrollView(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Icon(Icons.shield_outlined, size: 56, color: Cuida.primary),
        const SizedBox(height: 12),
        const Text('Vigiar quedas neste celular', textAlign: TextAlign.center,
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Cuida.ink)),
        const SizedBox(height: 8),
        const Text('No app CuidaTech de quem cuida, abra o perfil do idoso, toque em conectar e digite aqui o código de 12 caracteres.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: Cuida.inkSoft)),
        const SizedBox(height: 20),
        TextField(
          controller: _t,
          textCapitalization: TextCapitalization.characters,
          textAlign: TextAlign.center,
          maxLength: 14,
          style: const TextStyle(fontSize: 24, letterSpacing: 3, fontWeight: FontWeight.w700),
          decoration: const InputDecoration(counterText: '', hintText: 'XXXX XXXX XXXX', border: OutlineInputBorder()),
        ),
        if (c.error != null)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text(c.error!, textAlign: TextAlign.center, style: const TextStyle(color: Cuida.danger, fontSize: 16))),
        const SizedBox(height: 16),
        SizedBox(
          height: 56,
          child: FilledButton(
            onPressed: c.busy ? null : () => c.pair(_t.text),
            child: c.busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Parear', style: TextStyle(fontSize: 18)),
          ),
        ),
      ]),
    );
  }
}

class _Start extends StatelessWidget {
  final WatchController c;
  const _Start(this.c);
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Pareado com ${c.snapshot.elderName ?? ''}', textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Cuida.ink)),
        const SizedBox(height: 8),
        const Text('Vamos vigiar quedas com os sensores deste celular. O celular precisa ficar com a pessoa (bolso ou cintura) e o app vai mostrar um aviso fixo na barra.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: Cuida.inkSoft)),
        const SizedBox(height: 20),
        SizedBox(height: 56, child: FilledButton(onPressed: c.startTracking, child: const Text('Começar', style: TextStyle(fontSize: 18)))),
      ]);
}

class _Home extends StatefulWidget {
  final WatchController c;
  const _Home(this.c);
  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  @override
  void initState() {
    super.initState();
    widget.c.refreshBattery();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final s = c.snapshot;
    return SingleChildScrollView(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Icon(Icons.shield, size: 48, color: Cuida.ok),
        const SizedBox(height: 8),
        Text('Vigiando quedas · ${s.elderName ?? ''}', textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Cuida.ink)),
        const SizedBox(height: 4),
        // RN10: dizemos só o que é verdade.
        Text(
          s.queued > 0
              ? '${s.queued} aviso(s) esperando conexão'
              : s.lastDeliveredAt != null ? 'Último aviso entregue' : 'Tudo certo por aqui',
          textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, color: Cuida.inkSoft),
        ),
        const SizedBox(height: 20),
        _Big('Preciso de ajuda', Cuida.danger, c.sos),
        const SizedBox(height: 12),
        _Big('Estou perdido', Cuida.warn, c.lost),
        const SizedBox(height: 12),
        _Big('Estou bem', Cuida.ok, c.imOk),
        const SizedBox(height: 24),
        const Text('Hoje', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Cuida.ink)),
        const SizedBox(height: 4),
        AgendaList(items: s.agenda, onDone: c.markDone),
        const SizedBox(height: 20),
        Card(
          margin: EdgeInsets.zero,
          child: Column(children: [
            SwitchListTile(
              key: const Key('segundo-plano'),
              title: const Text('Vigiar em segundo plano', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('Pode sair do app ou apagar a tela: continua vigiando e lembrando dos remédios. Um ícone fica na barra.'),
              value: s.tracking,
              onChanged: (v) => v ? c.startTracking() : _confirmOff(context, c),
            ),
            if (!c.batteryOk)
              ListTile(
                key: const Key('bateria'),
                leading: const Icon(Icons.battery_alert, color: Cuida.warn),
                title: const Text('Economia de bateria pode parar a vigilância'),
                subtitle: const Text('Toque para permitir que o app rode sem limite.'),
                onTap: c.allowBattery,
              ),
          ]),
        ),
      ]),
    );
  }

  Future<void> _confirmOff(BuildContext context, WatchController c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Desligar a vigilância?'),
        content: const Text('Este celular deixa de detectar quedas e de lembrar dos remédios até você ligar de novo.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Continuar vigiando')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Desligar')),
        ],
      ),
    );
    if (ok == true) c.stopTracking();
  }
}

class _Big extends StatelessWidget {
  final String label; final Color color; final VoidCallback onTap;
  const _Big(this.label, this.color, this.onTap);
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 64,
        child: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: color, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32))),
          onPressed: onTap,
          child: Text(label, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        ),
      );
}

/// "Você está bem?" com contagem. Sem resposta, o serviço envia quedaPossivel.
class _Countdown extends StatelessWidget {
  final WatchController c;
  const _Countdown(this.c);
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Você está bem?', textAlign: TextAlign.center, style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: Cuida.ink)),
        const SizedBox(height: 12),
        Text('${c.snapshot.secondsLeft} s', key: const Key('countdown'), textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 72, fontWeight: FontWeight.w800, color: Cuida.warn)),
        const SizedBox(height: 8),
        const Text('Se não responder, vamos avisar quem cuida de você.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: Cuida.inkSoft)),
        const SizedBox(height: 24),
        SizedBox(
          height: 88,
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Cuida.ok, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(44))),
            onPressed: c.cancelCountdown,
            child: const Text('Estou bem', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
          ),
        ),
      ]);
}

class _Notice extends StatelessWidget {
  final String title, sub; final Color color;
  const _Notice(this.title, this.sub, this.color);
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        Text(title, style: TextStyle(color: color, fontSize: 32, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Text(sub, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, color: Cuida.inkSoft)),
      ]);
}
