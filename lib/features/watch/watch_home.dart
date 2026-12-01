import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/cuida_tokens.dart';
import '../../data/watch_platform.dart';
import '../../state/watch_controller.dart';

/// Tela do relógio (T09). Fundo preto, alvos grandes, uma ação por vez.
class WatchHome extends StatelessWidget {
  const WatchHome({super.key});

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
      body = const _Message('Cancelado', 'Nenhum aviso foi enviado.', Cuida.ok);
    } else if (!s.tracking) {
      body = _Start(c);
    } else {
      body = _Home(c);
    }
    return Scaffold(backgroundColor: Cuida.watchBg, body: SafeArea(child: Center(child: body)));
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
  Widget build(BuildContext context) {
    final c = widget.c;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Digite o código do celular', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 14)),
        const SizedBox(height: 6),
        TextField(
          controller: _t,
          textCapitalization: TextCapitalization.characters,
          textAlign: TextAlign.center,
          maxLength: 14,
          style: const TextStyle(color: Colors.white, fontSize: 16, letterSpacing: 2),
          decoration: const InputDecoration(counterText: '', hintText: 'XXXX XXXX XXXX', hintStyle: TextStyle(color: Colors.white38)),
        ),
        if (c.error != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(c.error!, style: const TextStyle(color: Cuida.danger, fontSize: 12), textAlign: TextAlign.center)),
        const SizedBox(height: 6),
        SizedBox(
          height: 48, width: double.infinity,
          child: FilledButton(
            onPressed: c.busy ? null : () => c.pair(_t.text),
            child: c.busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Parear'),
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
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Pareado com ${c.snapshot.elderName ?? ''}', style: const TextStyle(color: Colors.white, fontSize: 14), textAlign: TextAlign.center),
          const SizedBox(height: 4),
          const Text('Vamos vigiar quedas neste relógio.', style: TextStyle(color: Colors.white70, fontSize: 12), textAlign: TextAlign.center),
          const SizedBox(height: 8),
          SizedBox(height: 48, width: double.infinity, child: FilledButton(onPressed: c.startTracking, child: const Text('Começar'))),
        ]),
      );
}

class _Home extends StatelessWidget {
  final WatchController c;
  const _Home(this.c);

  @override
  Widget build(BuildContext context) {
    final s = c.snapshot;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        _Big('Preciso de ajuda', Cuida.danger, c.sos),
        const SizedBox(height: 6),
        _Big('Estou perdido', Cuida.warn, c.lost),
        const SizedBox(height: 6),
        _Big('Estou bem', Cuida.ok, c.imOk),
        const SizedBox(height: 6),
        // RN10: "recebido" não significa que alguém foi socorrer. Dizemos só o que é verdade.
        Text(
          s.queued > 0
              ? '${s.queued} aviso(s) esperando conexão'
              : s.lastDeliveredAt != null ? 'Último aviso entregue' : 'Vigiando quedas',
          style: const TextStyle(color: Colors.white70, fontSize: 11),
          textAlign: TextAlign.center,
        ),
      ]),
    );
  }
}

class _Big extends StatelessWidget {
  final String label; final Color color; final VoidCallback onTap;
  const _Big(this.label, this.color, this.onTap);
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 52, width: double.infinity,
        child: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: color, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26))),
          onPressed: onTap,
          child: Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
      );
}

/// S29–S30: "Você está bem?" com contagem. Sem resposta, o serviço envia quedaPossivel.
class _Countdown extends StatelessWidget {
  final WatchController c;
  const _Countdown(this.c);
  @override
  Widget build(BuildContext context) {
    final left = c.snapshot.secondsLeft;
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Você está bem?', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text('$left s', key: const Key('countdown'), style: const TextStyle(color: Cuida.warn, fontSize: 30, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        SizedBox(
          height: 56, width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Cuida.ok, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28))),
            onPressed: c.cancelCountdown,
            child: const Text('Estou bem', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ),
        ),
      ]),
    );
  }
}

class _Message extends StatelessWidget {
  final String title, sub; final Color color;
  const _Message(this.title, this.sub, this.color);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(title, style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 12), textAlign: TextAlign.center),
        ]),
      );
}
