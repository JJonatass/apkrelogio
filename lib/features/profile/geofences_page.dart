import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/cuida_tokens.dart';
import '../../data/care_repository.dart';
import '../../state/family_controller.dart';

/// Áreas combinadas (cerca virtual). O relógio avisa a família quando a pessoa SAI da área.
/// Só vale com o consentimento da pessoa acompanhada (grava authorized_at).
class GeofencesPage extends StatefulWidget {
  const GeofencesPage({super.key});
  @override
  State<GeofencesPage> createState() => _GeofencesPageState();
}

class _GeofencesPageState extends State<GeofencesPage> {
  List<Geofence> _list = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final c = context.read<FamilyController>();
    try {
      _list = await c.repo.geofences(c.elder!.id);
      _error = null;
    } catch (_) {
      _error = 'Não foi possível carregar as áreas.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _edit([Geofence? g]) async {
    final c = context.read<FamilyController>();
    final name = TextEditingController(text: g?.name ?? '');
    final radius = TextEditingController(text: '${g?.radius ?? 300}');
    final grace = TextEditingController(text: '${g?.graceMin ?? 5}');
    final lat = TextEditingController(text: g == null ? '' : g.lat.toString());
    final lng = TextEditingController(text: g == null ? '' : g.lng.toString());
    var agreed = g?.agreed ?? false;
    String? err;
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(g == null ? 'Nova área' : 'Editar área'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Nome (ex.: Casa, Padaria)')),
              TextField(controller: radius, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Raio em metros (50 a 5000)')),
              TextField(controller: grace, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Avisar após ficar fora por (minutos, 1 a 120)', helperText: 'A conferência é a cada ~3 min; o aviso pode chegar um pouco depois.')),
              TextField(controller: lat, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: const InputDecoration(labelText: 'Latitude')),
              TextField(controller: lng, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: const InputDecoration(labelText: 'Longitude')),
              if (c.locate != null)
                TextButton.icon(
                  icon: const Icon(Icons.my_location),
                  label: const Text('Usar minha posição agora'),
                  onPressed: () async {
                    final p = await c.locate!();
                    if (p == null) { set(() => err = 'Não consegui obter a posição. Ligue o GPS e permita o acesso.'); return; }
                    set(() { lat.text = p.$1.toStringAsFixed(6); lng.text = p.$2.toStringAsFixed(6); err = null; });
                  },
                ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: agreed,
                onChanged: (v) => set(() => agreed = v ?? false),
                title: const Text('Combinei esta área com a pessoa acompanhada.'),
              ),
              if (err != null) Text(err!, style: const TextStyle(color: Colors.red)),
            ]),
          ),
          actions: [
            if (g != null) TextButton(onPressed: () => Navigator.pop(ctx, 'del'), child: const Text('Apagar', style: TextStyle(color: Colors.red))),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () {
                final r = int.tryParse(radius.text.trim());
                final gm = int.tryParse(grace.text.trim());
                final la = double.tryParse(lat.text.replaceAll(',', '.'));
                final lo = double.tryParse(lng.text.replaceAll(',', '.'));
                if (name.text.trim().isEmpty) { set(() => err = 'Dê um nome à área.'); return; }
                if (r == null || r < 50 || r > 5000) { set(() => err = 'O raio deve ficar entre 50 e 5000 metros.'); return; }
                if (gm == null || gm < 1 || gm > 120) { set(() => err = 'O tempo deve ficar entre 1 e 120 minutos.'); return; }
                if (la == null || lo == null || la < -90 || la > 90 || lo < -180 || lo > 180) { set(() => err = 'Informe uma posição válida.'); return; }
                if (!agreed) { set(() => err = 'A área só vale se a pessoa concordou.'); return; }
                Navigator.pop(ctx, 'ok');
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    try {
      if (action == 'del') await c.repo.deleteGeofence(g!.id);
      if (action == 'ok') {
        await c.repo.saveGeofence(c.elder!.id, Geofence(
          id: g?.id ?? '', name: name.text, radius: int.parse(radius.text.trim()), graceMin: int.parse(grace.text.trim()),
          lat: double.parse(lat.text.replaceAll(',', '.')), lng: double.parse(lng.text.replaceAll(',', '.')),
          active: g?.active ?? true, agreed: true,
        ));
      }
      if (action != null) await _load();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Não foi possível salvar.')));
    }
  }

  Future<void> _toggle(Geofence g, bool on) async {
    final c = context.read<FamilyController>();
    try {
      await c.repo.saveGeofence(c.elder!.id, g.copyWith(active: on));
      await _load();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Não foi possível alterar.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<FamilyController>();
    final can = c.canWrite;
    return Scaffold(
      appBar: AppBar(title: const Text('Áreas combinadas')),
      floatingActionButton: can ? FloatingActionButton.extended(onPressed: _edit, icon: const Icon(Icons.add_location_alt), label: const Text('Área')) : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 88), children: [
              const Card(child: Padding(
                padding: EdgeInsets.all(12),
                child: Text('O relógio confere a posição a cada poucos minutos e avisa a família quando a pessoa sai de uma área ativa. '
                    'Precisa do relógio vinculado, GPS ligado e da concordância da pessoa. O relógio baixa as áreas a cada 30 minutos.'),
              )),
              if (!c.elder!.watchLinked)
                const Padding(padding: EdgeInsets.all(8), child: Text('Esta pessoa ainda não tem relógio vinculado.', style: TextStyle(color: Cuida.warn))),
              if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
              if (_list.isEmpty) const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('Nenhuma área combinada.'))),
              for (final g in _list)
                Card(
                  child: ListTile(
                    leading: Icon(Icons.location_on, color: g.active ? Cuida.primary : Cuida.inkSoft),
                    title: Text(g.name),
                    subtitle: Text('Raio de ${g.radius} m · avisa após ${g.graceMin} min fora · ${g.active ? 'ativa' : 'desligada'}'),
                    trailing: Switch(key: Key('area-${g.id}'), value: g.active, onChanged: can ? (v) => _toggle(g, v) : null),
                    onTap: can ? () => _edit(g) : null,
                  ),
                ),
            ]),
    );
  }
}
