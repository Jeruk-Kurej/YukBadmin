import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/widgets/delete_button.dart';
import '../../core/widgets/discard_guard.dart';
import '../../core/widgets/level_bar.dart';
import '../../core/widgets/yb_widgets.dart';
import '../location/data/player_location.dart';
import '../location/state/location_providers.dart';
import '../manage/pages/manage_widgets.dart'
    show BottomActionBar, YbFormHeader, YbGlassBottomLayout;
import '../pb/data/pb_models.dart';
import '../pb/pages/level_guide.dart';
import '../pb/state/providers.dart';
import 'state/auth_providers.dart';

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
    final back = widget.editing || context.canPop();
    return Scaffold(
      body: YbGlassBottomLayout(
        bar: BottomActionBar(
          children: [
            Expanded(
              child: FilledButton(
                onPressed: () => _finish(save: true),
                child: Text(widget.editing ? 'Simpan' : 'Lanjut'),
              ),
            ),
          ],
        ),
        body: Builder(
          builder: (context) => ListView(
            padding: EdgeInsets.fromLTRB(
              20,
              8 + MediaQuery.paddingOf(context).top,
              20,
              ybScrollBottom(context),
            ),
            children: [
              YbFormHeader(
                title: widget.editing
                    ? 'Ubah preferensi main'
                    : 'Atur preferensi main',
                subtitle: 'Untuk mengurutkan PB yang cocok.',
                back: back,
                trailing: widget.editing
                    ? null
                    : TextButton(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(48, 44),
                          textStyle: YbText.body(
                            size: 14,
                            weight: FontWeight.w600,
                          ),
                        ),
                        onPressed: () => _finish(save: false),
                        child: const Text('Lewati'),
                      ),
              ),
              const SizedBox(height: 12),
              YbSectionTitle(
                'Level mainmu',
                action: 'Apa arti level?',
                onAction: () => showLevelGuide(context, highlight: _level),
              ),
              YbLevelBar(
                selected: {_level},
                onTap: (level) => setState(() => _level = level),
              ),
              Row(
                children: [
                  Expanded(child: Text('Baru mulai', style: _caption)),
                  Expanded(
                    child: Text(
                      'Atlet klub',
                      textAlign: TextAlign.end,
                      style: _caption,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Arti level yang sedang dipilih, supaya tidak menebak.
              Semantics(
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Level ${_level.label}',
                      style: YbText.score(size: 34),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      levelMeanings[_level]!.$2,
                      style: YbText.body(size: 14, color: YbColors.muted),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Divider(height: 1),
              ),
              const YbSectionTitle('Lokasimu'),
              const SizedBox(height: 10),
              YbGroup(
                children: [
                  YbListRow(
                    icon: Icons.place_outlined,
                    title: place ?? 'Pilih lokasimu',
                    subtitle: 'Di profil hanya tampil kecamatan dan kota.',
                    trailing: place == null
                        ? null
                        : YbDeleteButton(
                            tooltip: 'Hapus lokasi',
                            onPressed: () => _setLocation(null),
                          ),
                    onTap: _pickLocation,
                  ),
                ],
              ),
              const SizedBox(height: 22),
              OverflowBar(
                alignment: MainAxisAlignment.spaceBetween,
                children: [
                  const YbSectionTitle('Hari kamu bisa main'),
                  Text('Boleh lebih dari satu', style: YbText.label()),
                ],
              ),
              const SizedBox(height: 8),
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
            ],
          ),
        ),
      ),
    );
  }

  static TextStyle get _caption => YbText.body(size: 12, color: YbColors.muted);
}
