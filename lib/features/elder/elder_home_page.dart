import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/cuida_tokens.dart';
import '../../data/care_repository.dart';
import '../../state/family_controller.dart';

/// T08 · Modo idoso: poucos botões, grandes (≥ 64 px), fonte 125% (doc 9.5).
/// SOS pede confirmação para evitar toque acidental.
class ElderHomePage extends StatefulWidget {
  const ElderHomePage({super.key});
  @override
  State<ElderHomePage> createState() => _ElderHomePageState();
}

class _ElderHomePageState extends State<ElderHomePage> {
  List<ContactInfo> _contacts = [];
  String? _notice;
  bool _noticeOk = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final c = context.read<FamilyController>();
      try {
        final l = await c.repo.contacts(c.elder!.id);
        if (mounted) setState(() => _contacts = l.take(3).toList());
      } catch (_) {}
      c.refreshAll();
    });
  }

  Future<void> _send(String type, String okMsg) async {
    setState(() { _busy = true; _notice = null; });
    final ok = await context.read<FamilyController>().sendEvent(type);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _noticeOk = ok;
      _notice = ok ? okMsg : 'Não deu para enviar. Veja a internet ou ligue para alguém abaixo.';
    });
  }

  Future<void> _sos() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Chamar a família agora?', style: TextStyle(fontSize: 22)),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actions: [
          SizedBox(height: 64, child: TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Não', style: TextStyle(fontSize: 20)))),
          SizedBox(height: 64, child: FilledButton(style: FilledButton.styleFrom(backgroundColor: Cuida.danger), onPressed: () => Navigator.pop(ctx, true), child: const Text('Sim, chamar', style: TextStyle(fontSize: 20)))),
        ],
      ),
    );
    if (yes == true) await _send('sos', 'Pronto. A família foi avisada.');
  }

  Future<void> _call(String phone) => launchUrl(Uri(scheme: 'tel', path: phone));

  Widget _big(String label, IconData icon, Color color, VoidCallback? onTap, {Key? key}) => SizedBox(
        height: 88,
        child: FilledButton.icon(
          key: key,
          style: FilledButton.styleFrom(backgroundColor: color, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
          onPressed: _busy ? null : onTap,
          icon: Icon(icon, size: 34),
          label: Text(label, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.watch<FamilyController>();
    final mq = MediaQuery.of(context);
    final pending = c.meds.where((m) => !m.takenToday).toList();
    return MediaQuery(
      data: mq.copyWith(textScaler: TextScaler.linear(mq.textScaler.scale(1) * 1.25)),
      child: Scaffold(
        appBar: AppBar(title: Text('Olá, ${c.elder!.name.split(' ').first}')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          if (_notice != null)
            Container(
              key: const Key('aviso'),
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: _noticeOk ? const Color(0xFFE3F2E5) : const Color(0xFFFDE7E7), borderRadius: BorderRadius.circular(14)),
              child: Text(_notice!, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            ),
          _big('Preciso de ajuda', Icons.sos, Cuida.danger, _sos, key: const Key('sos')),
          const SizedBox(height: 12),
          _big('Estou bem', Icons.check_circle, Cuida.ok, () => _send('estouBem', 'Obrigado! A família foi avisada que você está bem.'), key: const Key('bem')),
          const SizedBox(height: 12),
          _big('Estou perdido', Icons.location_off, Cuida.warn, () => _send('perdido', 'A família foi avisada e vai te achar.'), key: const Key('perdido')),
          if (pending.isNotEmpty) ...[
            const SizedBox(height: 24),
            const Text('Remédios de hoje', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            for (final m in pending)
              Card(
                child: ListTile(
                  minVerticalPadding: 16,
                  title: Text('${m.name} · ${m.time}', style: const TextStyle(fontSize: 20)),
                  subtitle: Text(m.dose, style: const TextStyle(fontSize: 16)),
                  trailing: SizedBox(height: 56, child: FilledButton(key: Key('tomei-${m.id}'), onPressed: c.canWrite ? () => c.markMed(m, true) : null, child: const Text('Tomei', style: TextStyle(fontSize: 18)))),
                ),
              ),
          ],
          if (c.routine.any((r) => !r.doneToday)) ...[
            const SizedBox(height: 24),
            const Text('Para hoje', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            for (final r in c.routine.where((r) => !r.doneToday))
              Card(
                child: ListTile(
                  minVerticalPadding: 16,
                  title: Text(r.title, style: const TextStyle(fontSize: 20)),
                  subtitle: Text(r.time, style: const TextStyle(fontSize: 16)),
                  trailing: SizedBox(height: 56, child: FilledButton(key: Key('fiz-${r.id}'), onPressed: c.canWrite ? () => c.markRoutine(r, true) : null, child: const Text('Fiz', style: TextStyle(fontSize: 18)))),
                ),
              ),
          ],
          if (_contacts.isNotEmpty) ...[
            const SizedBox(height: 24),
            const Text('Ligar para', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            for (final x in _contacts)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SizedBox(
                  height: 72,
                  child: OutlinedButton.icon(
                    onPressed: () => _call(x.phone),
                    icon: const Icon(Icons.phone, size: 30),
                    label: Text('${x.name} (${x.relation})', style: const TextStyle(fontSize: 20)),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 32),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Sair do modo idoso')),
        ]),
      ),
    );
  }
}
