import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../main.dart';
import '../models.dart';

/// Zakładanie profilu (pierwsze logowanie) i jego edycja.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.existing, required this.onSaved});

  final Profile? existing;
  final Future<void> Function() onSaved;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final TextEditingController _nick =
      TextEditingController(text: widget.existing?.nick ?? '');
  List<Club> _clubs = [];
  int? _clubId;
  bool _loading = true;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    _clubId = widget.existing?.clubId;
    _loadClubs();
  }

  @override
  void dispose() {
    _nick.dispose();
    super.dispose();
  }

  Future<void> _loadClubs() async {
    try {
      final rows =
          await supabase.from('clubs').select('id, name, city').order('name');
      if (!mounted) return;
      setState(() {
        _clubs = rows.map(Club.fromMap).toList();
        if (_clubId != null && !_clubs.any((c) => c.id == _clubId)) {
          _clubId = null;
        }
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      _show('Nie udało się wczytać klubów.');
    }
  }

  void _show(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _save() async {
    final nick = _nick.text.trim();
    if (nick.length < 3 || nick.length > 24) {
      _show('Nick musi mieć od 3 do 24 znaków.');
      return;
    }
    setState(() => _saving = true);
    try {
      await supabase.from('profiles').upsert({
        'id': supabase.auth.currentUser!.id,
        'nick': nick,
        'club_id': _clubId,
      });
      await widget.onSaved();
      if (_isEdit && mounted) Navigator.of(context).pop();
    } on PostgrestException catch (e) {
      _show(e.code == '23505' ? 'Ten nick jest już zajęty.' : e.message);
    } catch (_) {
      _show('Nie udało się zapisać. Sprawdź internet.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Twój profil' : 'Witaj, kibicu!'),
        actions: [
          if (!_isEdit)
            IconButton(
              tooltip: 'Wyloguj',
              icon: const Icon(Icons.logout),
              onPressed: () => supabase.auth.signOut(),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(24),
              children: [
                if (!_isEdit)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 20),
                    child: Text(
                        'Wybierz nick, pod którym inni zobaczą Twoje raporty, i swój klub.'),
                  ),
                TextField(
                  controller: _nick,
                  maxLength: 24,
                  decoration: const InputDecoration(
                      labelText: 'Nick', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  value: _clubId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                      labelText: 'Twój klub', border: OutlineInputBorder()),
                  items: [
                    const DropdownMenuItem<int?>(
                        value: null, child: Text('Bez klubu')),
                    ..._clubs.map((c) => DropdownMenuItem<int?>(
                          value: c.id,
                          child: Text('${c.name} (${c.city})',
                              overflow: TextOverflow.ellipsis),
                        )),
                  ],
                  onChanged: (v) => setState(() => _clubId = v),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(_saving ? 'Zapisuję…' : 'Zapisz'),
                  ),
                ),
              ],
            ),
    );
  }
}
