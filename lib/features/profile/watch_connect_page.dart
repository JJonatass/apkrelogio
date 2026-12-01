import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/cuida_tokens.dart';
import '../../data/pairing_repository.dart';

/// Telas S09 / S10 / S36 (celular): gerar código, esperar 10 min, desvincular.
/// Só o responsável chega aqui (o servidor também valida).
class WatchConnectPage extends StatefulWidget {
  final PairingRepository repo;
  final String elderId;
  final bool linked;
  const WatchConnectPage({super.key, required this.repo, required this.elderId, required this.linked});
  @override
  State<WatchConnectPage> createState() => _WatchConnectPageState();
}

class _WatchConnectPageState extends State<WatchConnectPage> {
  PairingCode? _code;
  String? _error;
  bool _busy = false;
  late bool _linked = widget.linked;
  Timer? _tick;
  Duration _left = Duration.zero;

  Future<void> _generate() async {
    setState(() { _busy = true; _error = null; });
    try {
      final c = await widget.repo.createCode(widget.elderId);
      _code = c;
      _tick?.cancel();
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        final left = c.expiresAt.difference(DateTime.now());
        setState(() => _left = left.isNegative ? Duration.zero : left);
      });
      _left = c.expiresAt.difference(DateTime.now());
    } catch (e) {
      _error = 'Não foi possível gerar o código. Tente de novo.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlink() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Desvincular relógio?'),
        content: const Text('O relógio para de enviar avisos. O histórico é mantido.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Desvincular')),
        ],
      ),
    );
    if (ok != true) return;
    await widget.repo.unlink(widget.elderId);
    if (mounted) setState(() { _linked = false; _code = null; });
  }

  @override
  void dispose() { _tick?.cancel(); super.dispose(); }

  String get _mmss =>
      '${_left.inMinutes.toString().padLeft(2, '0')}:${(_left.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final expired = _code != null && _left == Duration.zero;
    return Scaffold(
      appBar: AppBar(title: const Text('Relógio')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (_linked) ...[
          const ListTile(leading: Icon(Icons.watch, color: Cuida.ok), title: Text('Relógio vinculado'), subtitle: Text('Quedas e pedidos de ajuda chegam à família.')),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _unlink, child: const Text('Desvincular relógio')),
          const Divider(height: 32),
          const Text('Trocar de relógio', style: TextStyle(fontWeight: FontWeight.w700)),
          const Text('Ao parear um novo relógio, o anterior deixa de funcionar.', style: TextStyle(color: Cuida.inkSoft)),
        ] else
          const Text('No relógio, abra o CuidaTech e digite o código abaixo.', style: TextStyle(fontSize: 16)),
        const SizedBox(height: 16),
        if (_code != null && !expired) ...[
          Center(child: Semantics(
            label: 'Código de pareamento ${_code!.code.split('').join(' ')}',
            child: Text(_code!.grouped, key: const Key('code'), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: 3)),
          )),
          Center(child: Text('Vale por $_mmss · uso único', style: const TextStyle(color: Cuida.inkSoft))),
          const SizedBox(height: 12),
        ],
        if (expired) const Center(child: Text('Código expirado', style: TextStyle(color: Cuida.danger))),
        if (_error != null) Text(_error!, style: const TextStyle(color: Cuida.danger)),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _busy ? null : _generate,
          child: Text(_code == null ? 'Gerar código' : 'Gerar novo código'),
        ),
      ]),
    );
  }
}
