import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../auth/state/auth_providers.dart';
import '../manage/pages/manage_widgets.dart' show LabeledField, PageHeader;
import '../pb/state/providers.dart';

/// Mengubah nama sendiri. Dibuka dari tombol pensil di kepala Akun, di semua
/// mode (pemain, pengurus, toko, admin).
class EditNamePage extends ConsumerStatefulWidget {
  const EditNamePage({super.key});

  @override
  ConsumerState<EditNamePage> createState() => _EditNamePageState();
}

class _EditNamePageState extends ConsumerState<EditNamePage> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: ref.read(sessionProvider)?.name ?? '',
  );
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final name = _name.text.trim();
    if (name == ref.read(sessionProvider)?.name) {
      context.pop();
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(authServiceProvider).updateName(name);
      if (mounted) context.pop();
    } on Object {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Nama gagal disimpan. Periksa koneksi, lalu coba lagi.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              PageHeader(
                title: 'Nama',
                trailing: TextButton(
                  onPressed: _saving ? null : _save,
                  child: const Text('Simpan'),
                ),
              ),
              const SizedBox(height: 20),
              LabeledField(
                label: 'Nama',
                helper:
                    'Tampil di Akun dan saat kamu minta gabung PB. Nama di '
                    'daftar member PB diatur pengurusnya.',
                child: TextFormField(
                  controller: _name,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  textInputAction: TextInputAction.done,
                  maxLength: 80,
                  style: YbText.body(size: 16),
                  validator: (v) => nameError(v ?? ''),
                  onFieldSubmitted: (_) => _save(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
