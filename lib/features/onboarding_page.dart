import 'package:flutter/material.dart';
import '../data/care_repository.dart';

/// Primeira tela de uma conta nova: criar a família ou entrar com um convite.
class OnboardingPage extends StatefulWidget {
  final CareRepository repo;
  final VoidCallback onDone;
  const OnboardingPage({super.key, required this.repo, required this.onDone});
  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _name = TextEditingController();
  final _code = TextEditingController();
  String? _error;
  bool _busy = false;

  Future<void> _run(Future<void> Function() f) async {
    setState(() { _busy = true; _error = null; });
    try {
      await f();
      widget.onDone();
    } catch (e) {
      _error = _friendly(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  String _friendly(Object e) {
    final m = e.toString();
    if (m.contains('inválido ou expirado')) return 'Convite inválido ou expirado. Peça um novo ao responsável.';
    if (m.contains('já faz parte')) return 'Você já faz parte desta família.';
    return 'Não foi possível concluir. Verifique a conexão e tente de novo.';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Bem-vindo')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          const Text('Vamos começar', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          const Text('Sou eu quem cuida de alguém', style: TextStyle(fontWeight: FontWeight.w700)),
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nome da família (ex.: Família Silva)')),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy ? null : () => _run(() async => widget.repo.createFamily(_name.text)),
            child: const Text('Criar família'),
          ),
          const Divider(height: 40),
          const Text('Recebi um convite', style: TextStyle(fontWeight: FontWeight.w700)),
          TextField(controller: _code, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Código do convite')),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _busy ? null : () => _run(() => widget.repo.acceptInvite(_code.text)),
            child: const Text('Entrar na família'),
          ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: const TextStyle(color: Colors.red))),
        ]),
      );
}
