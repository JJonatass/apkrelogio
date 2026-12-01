import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _name = TextEditingController();
  bool _signup = false;
  bool _agree = false;
  String? _info;
  final _email = TextEditingController();
  final _pass = TextEditingController();
  String? _error;
  bool _busy = false;

  Future<void> _forgot() async {
    if (_email.text.trim().isEmpty) { setState(() => _error = 'Digite seu e-mail e toque em "Esqueci a senha".'); return; }
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(_email.text.trim());
      setState(() { _error = null; _info = 'Se o e-mail existir, enviamos um link para criar uma nova senha.'; });
    } catch (_) {
      setState(() => _error = 'Não foi possível enviar. Tente de novo.');
    }
  }

  Future<void> _go() async {
    setState(() { _busy = true; _error = null; });
    try {
      final auth = Supabase.instance.client.auth;
      if (_signup) {
        final r = await auth.signUp(email: _email.text.trim(), password: _pass.text, data: {'name': _name.text.trim()});
        if (r.session == null) _info = 'Enviamos um e-mail de confirmação. Confirme e depois entre.';
      } else {
        await auth.signInWithPassword(email: _email.text.trim(), password: _pass.text);
      }
    } on AuthException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Sem conexão. Tente de novo.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            const SizedBox(height: 40),
            const Text('CuidaTech', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
            const SizedBox(height: 24),
            if (_signup) TextField(controller: _name, onChanged: (_) => setState(() {}), textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Seu nome')),
            TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'E-mail')),
            TextField(controller: _pass, obscureText: true, decoration: const InputDecoration(labelText: 'Senha')),
            if (_signup)
              CheckboxListTile(
                value: _agree,
                onChanged: (v) => setState(() => _agree = v ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                title: const Text('Concordo com o uso dos meus dados para o cuidado da minha família (LGPD).'),
              ),
            if (_info != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_info!)),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: Colors.red))),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: (_busy || (_signup && (!_agree || _name.text.trim().isEmpty))) ? null : _go,
              child: Text(_signup ? 'Criar conta' : 'Entrar'),
            ),
            if (!_signup) TextButton(onPressed: _forgot, child: const Text('Esqueci a senha')),
            TextButton(
              onPressed: () => setState(() { _signup = !_signup; _error = null; _info = null; }),
              child: Text(_signup ? 'Já tenho conta' : 'Criar conta'),
            ),
          ]),
        ),
      );
}
