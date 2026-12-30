import 'dart:math' as math;

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/widgets/delete_button.dart';
import '../../core/widgets/discard_guard.dart';
import '../../core/widgets/fit_text.dart' show ybWordWidth;
import '../../core/widgets/yb_widgets.dart';
import '../location/data/player_location.dart';
import '../location/state/location_providers.dart';
import '../manage/pages/manage_widgets.dart' show PickerField, YbFormHeader;
import '../pb/data/pb_models.dart';
import '../pb/pages/level_guide.dart';
import '../pb/state/providers.dart';
import 'state/auth_providers.dart';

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
  late final _initial = ref.read(preferencesProvider);
  late PlayerPreferences _draft = _initialDraft();

  /// Lokasi yang sudah diisi lewat Cari PB tidak perlu diisi lagi di sini.
  PlayerPreferences _initialDraft() {
    final area = ref.read(playerLocationProvider)?.area ?? '';
    return _initial.area == null && area.isNotEmpty
        ? _initial.copyWith(area: area)
        : _initial;
  }

  /// Lokasi baru yang dipilih di sini, dipakai setelah disimpan.
  /// [_locationChanged] tanpa lokasi berarti lokasinya dihapus.
  PlayerLocation? _location;
  bool _locationChanged = false;
  // Level kosong (dulu "Belum tahu" atau dilewati) dibuka sebagai F.
  late Level _level = _draft.playLevel;

  void _finish({required bool save}) {
    final prefs = ref.read(preferencesProvider.notifier);
    if (save) {
      prefs.save(_draft.copyWith(level: _level));
      if (_locationChanged) {
        ref.read(playerLocationProvider.notifier).set(_location);
      }
    }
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

  /// Hanya saat mengubah dari Akun: di alur pertama masuk tidak ada halaman
  /// sebelumnya, dan "Lewati" memang membuang pilihan.
  bool get _dirty =>
      widget.editing &&
      (_level != _initial.playLevel ||
          _locationChanged ||
          !setEquals(_draft.weekdays, _initial.weekdays));

  Future<void> _pickLocation() async {
    final picked = await context.push<PlayerLocation>(
      '/lokasi?untuk=preferensi',
    );
    if (picked != null && mounted) _setLocation(picked);
  }

  void _setLocation(PlayerLocation? location) => setState(() {
    _location = location;
    _locationChanged = true;
    final area = location?.area ?? '';
    _draft = _draft.copyWith(area: area, clearArea: area.isEmpty);
  });

  @override
  Widget build(BuildContext context) =>
      DiscardGuard(dirty: _dirty, child: _page(context));

  Widget _page(BuildContext context) {
    final place = _draft.area ?? _location?.name;
    final groupStyle = YbText.body(
      size: 14,
      weight: FontWeight.w600,
      color: YbColors.muted,
    );
    final groupWidth = math.max(
      104.0,
      ybWordWidth(context, [for (final g in levelGroups) g.$1], groupStyle) + 8,
    );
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
                  YbFormHeader(
                    title: widget.editing
                        ? 'Ubah preferensi main'
                        : 'Atur preferensi mainmu',
                    subtitle: 'Untuk mengurutkan PB yang cocok.',
                    back: widget.editing,
                    trailing: widget.editing
                        ? null
                        : TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: YbColors.ink,
                            ),
                            onPressed: () => _finish(save: false),
                            child: const Text('Lewati'),
                          ),
                  ),
                  const SizedBox(height: 24),
                  const _Section('Level mainmu'),
                  for (final (i, (group, levels)) in levelGroups.indexed) ...[
                    if (i > 0) const SizedBox(height: 8),
                    Row(
                      children: [
                        SizedBox(
                          width: groupWidth,
                          child: Text(group, style: groupStyle),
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
                                  semanticLabel: 'Level ${level.label}',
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
                      'Level ${_level.label}: ${levelDescription(_level)}',
                      style: YbText.body(size: 14, color: YbColors.primaryDark),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const SizedBox(width: 6),
                      Text(
                        'Belum tahu levelmu? Pilih F.',
                        style: YbText.body(size: 13, color: YbColors.muted),
                      ),
                      const LevelHelpButton(),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const _Section('Lokasimu'),
                  Row(
                    children: [
                      Expanded(
                        child: PickerField(
                          icon: Icons.place_outlined,
                          text: place ?? 'Pilih lokasimu',
                          empty: place == null,
                          onTap: _pickLocation,
                        ),
                      ),
                      if (place != null)
                        YbDeleteButton(
                          tooltip: 'Hapus lokasi',
                          onPressed: () => _setLocation(null),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Yang tampil di profilmu hanya kecamatan dan kotanya.',
                    style: YbText.body(size: 13, color: YbColors.muted),
                  ),
                  const SizedBox(height: 24),
                  const _Section('Hari kamu bisa main'),
                  YbEqualChips(
                    children: [
                      for (final day in dayShort.entries)
                        YbChoiceChip(
                          round: true,
                          label: day.value,
                          semanticLabel: dayNames[day.key],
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
