import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/widgets/yb_widgets.dart';
import '../pb/data/pb_models.dart';
import '../pb/pages/level_guide.dart';
import '../pb/state/providers.dart';
import 'state/auth_providers.dart';
import '../../core/widgets/pull_down.dart';

const areaOptions = [
  'Surabaya Timur',
  'Surabaya Barat',
  'Surabaya Pusat',
  'Surabaya Selatan',
  'Surabaya Utara',
];

/// Level dikelompokkan supaya pemain tahu rentangnya, tapi yang dipilih
/// tetap satu huruf. Tidak ada pilihan "Belum tahu": pemain yang belum tahu
/// levelnya atau benar-benar baru dimasukkan ke F.
const levelGroups = <(String, List<Level>)>[
  ('Baru mulai', [Level.f, Level.e]),
  ('Menengah', [Level.d, Level.c]),
  ('Mahir', [Level.b, Level.a, Level.s]),
];

/// P2 Preferensi. Dipakai saat pertama masuk dan saat mengubah dari Akun.
class PreferencesPage extends ConsumerStatefulWidget {
  const PreferencesPage({super.key, this.editing = false});

  /// True kalau dibuka dari Akun: tombol kembali, tanpa "Lewati".
  final bool editing;

  @override
  ConsumerState<PreferencesPage> createState() => _PreferencesPageState();
}

class _PreferencesPageState extends ConsumerState<PreferencesPage> {
  late PlayerPreferences _draft = ref.read(preferencesProvider);
  // Level kosong (dulu "Belum tahu" atau dilewati) dibuka sebagai F.
  late Level _level = _draft.playLevel;

  void _finish({required bool save}) {
    final prefs = ref.read(preferencesProvider.notifier);
    if (save) prefs.save(_draft.copyWith(level: _level));
    // Disimpan ke akun (Supabase: tabel profiles) supaya halaman ini hanya
    // muncul sekali, juga di HP lain. Kegagalan jaringan tidak menahan
    // pengguna; preferensi tetap tersimpan di HP.
    ref
        .read(authServiceProvider)
        .completePreferences(ref.read(preferencesProvider))
        .catchError((Object _) {});
    if (widget.editing) {
      context.pop();
    } else {
      context.go('/beranda');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        // Bar aksi putih di bawah diteruskan sampai tepi layar.
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                children: [
                  SizedBox(
                    height: 44,
                    child: Row(
                      children: [
                        if (widget.editing) const YbBackButton(),
                        const Spacer(),
                        if (!widget.editing)
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: YbColors.ink,
                            ),
                            onPressed: () => _finish(save: false),
                            child: const Text('Lewati'),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Semantics(
                    header: true,
                    child: Text(
                      widget.editing
                          ? 'Ubah preferensi main'
                          : 'Atur preferensi mainmu',
                      style: YbText.display(size: 32),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Untuk mengurutkan PB yang cocok.',
                    style: YbText.body(color: YbColors.muted),
                  ),
                  const SizedBox(height: 24),
                  const _Section('Level mainmu'),
                  for (final (i, (group, levels)) in levelGroups.indexed) ...[
                    if (i > 0) const SizedBox(height: 8),
                    Row(
                      children: [
                        SizedBox(
                          width: 104,
                          child: Text(
                            group,
                            style: YbText.body(
                              size: 14,
                              weight: FontWeight.w600,
                              color: YbColors.muted,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final level in levels)
                                YbChoiceChip(
                                  round: true,
                                  label: level.label,
                                  selected: _level == level,
                                  onTap: () => setState(() => _level = level),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  // Arti level yang sedang dipilih, supaya tidak menebak.
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: YbColors.primarySoft,
                      borderRadius: BorderRadius.circular(YbRadius.md),
                    ),
                    child: Text(
                      'Level ${_level.label}: ${levelDescriptions[_level]}',
                      style: YbText.body(size: 14, color: YbColors.primaryDark),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 16,
                        color: YbColors.muted,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Belum tahu levelmu? Pilih F.',
                        style: YbText.body(size: 13, color: YbColors.muted),
                      ),
                      const LevelHelpButton(),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const _Section('Area main'),
                  YbPullDown<String>(
                    value: _draft.area,
                    icon: Icons.place_outlined,
                    semanticLabel: 'Area main',
                    options: [for (final area in areaOptions) (area, area)],
                    onChanged: (area) =>
                        setState(() => _draft = _draft.copyWith(area: area)),
                  ),
                  const SizedBox(height: 24),
                  const _Section('Hari kamu bisa main'),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final day in dayShort.entries)
                        YbChoiceChip(
                          round: true,
                          label: day.value,
                          selected: _draft.weekdays.contains(day.key),
                          onTap: () => setState(() {
                            final days = {..._draft.weekdays};
                            if (!days.add(day.key)) days.remove(day.key);
                            _draft = _draft.copyWith(weekdays: days);
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Boleh lebih dari satu.',
                    style: YbText.body(size: 13, color: YbColors.muted),
                  ),
                ],
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(
                16,
                8,
                16,
                12 + MediaQuery.viewPaddingOf(context).bottom,
              ),
              color: YbColors.bg,
              child: FilledButton(
                onPressed: () => _finish(save: true),
                child: Text(widget.editing ? 'Simpan' : 'Lanjut'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Judul kecil tiap bagian preferensi.
class _Section extends StatelessWidget {
  const _Section(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Semantics(
      header: true,
      child: Text(text, style: YbText.body(size: 18, weight: FontWeight.w600)),
    ),
  );
}
