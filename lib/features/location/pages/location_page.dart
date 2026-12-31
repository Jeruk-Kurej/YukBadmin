import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/night_search.dart';
import '../../../core/widgets/yb_brand.dart' show YbNightBar, YbSheetHeader;
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/geocoding.dart';
import '../../manage/pages/location_field.dart' show geocodingProvider;
import '../../pb/data/pb_models.dart' show Pb;
import '../../pb/state/providers.dart' show pbListProvider;
import '../data/device_location.dart';
import '../data/location_search.dart';
import '../data/place_name.dart';
import '../data/player_location.dart';
import '../data/venue_search.dart';
import '../state/location_providers.dart';

/// Memilih lokasi pemain: lokasi HP sekarang, nama tempat yang diketik, titik
/// di peta, atau yang terakhir dipakai. Ditutup dengan [PlayerLocation] yang
/// dipilih.
class LocationPage extends ConsumerStatefulWidget {
  const LocationPage({super.key, this.apply = true});

  /// Pilihannya langsung dipakai di seluruh app. False kalau halaman yang
  /// membukanya masih menunggu "Simpan", misalnya Preferensi.
  final bool apply;

  @override
  ConsumerState<LocationPage> createState() => _LocationPageState();
}

class _LocationPageState extends ConsumerState<LocationPage> {
  static const _minLetters = 3;
  static const _maxPlaces = 6;

  final _query = TextEditingController();
  late final AppLifecycleListener _lifecycle;
  Timer? _typing;

  /// Nomor pencarian dan permintaan GPS yang terakhir. Jawaban untuk nomor
  /// yang lebih lama datang terlambat, jadi diabaikan.
  int _search = 0;
  int _locate = 0;

  List<GeoPlace> _places = const [];

  /// [_places] baru saran, jadi alamatnya masih dibaca dari titiknya.
  bool _rough = false;
  bool _loading = false;
  bool _failed = false;
  GeoPlace? _picked;

  bool _locating = false;
  LocationProblem? _problem;
  bool _inSettings = false;

  String get _text => _query.text.trim();
  bool get _searching => _text.length >= _minLetters;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _backFromSettings);
  }

  @override
  void dispose() {
    _typing?.cancel();
    _lifecycle.dispose();
    _query.dispose();
    super.dispose();
  }

  void _use(PlayerLocation location, {bool remember = true}) {
    if (remember) ref.read(recentLocationsProvider.notifier).add(location);
    if (widget.apply) ref.read(playerLocationProvider.notifier).set(location);
    if (context.canPop()) {
      context.pop(location);
    } else {
      context.go('/cari');
    }
  }

  void _changed(String _) {
    _typing?.cancel();
    _search++;
    setState(() {
      _stopLocating();
      _failed = false;
      _loading = _searching;
      if (!_searching) _places = const [];
    });
    if (_searching) _typing = Timer(const Duration(milliseconds: 400), _find);
  }

  /// [thorough]: pemain menekan tombol cari, jadi layanan alamat ikut ditanya
  /// kalau sarannya kosong. Selagi mengetik, layanan itu tidak boleh dipakai.
  Future<void> _find({bool thorough = false}) async {
    if (!_searching) return;
    _typing?.cancel();
    final search = ++_search;
    final text = _text;
    final isLink = looksLikeUrl(text);
    setState(() {
      _failed = false;
      _loading = true;
    });
    final geo = ref.read(geocodingProvider);
    List<GeoPlace>? found;
    try {
      found = isLink
          ? [?await geo.fromMapsLink(text)]
          : await geo.findVenue(text, near: _near);
    } on Object {
      // Tetap null: tidak ada internet.
    }
    var rough = !isLink;
    if (thorough && !isLink && (found == null || found.isEmpty)) {
      try {
        found = await geo.search(text);
        rough = false;
      } on Object {
        // Hasil sarannya yang dipakai.
      }
    }
    if (!mounted || search != _search) return;
    setState(() {
      _loading = false;
      _failed = found == null;
      _places = found ?? const [];
      _rough = rough;
    });
  }

  /// Saran di sekitar pemain didahulukan. Cukup tahu kira-kira daerahnya.
  (double, double)? get _near {
    final from = ref.read(playerLocationProvider);
    if (from == null) return null;
    double coarse(double degrees) => double.parse(degrees.toStringAsFixed(1));
    return (coarse(from.latitude), coarse(from.longitude));
  }

  Future<void> _pick(GeoPlace place) async {
    if (_picked != null) return;
    if (!_rough) return _use(locationOf(place));
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _picked = place);
    final exact = await ref.read(geocodingProvider).exact(place);
    if (mounted) _use(locationOf(exact));
  }

  Future<void> _useDevice() async {
    if (_locating) return;
    final locate = ++_locate;
    setState(() {
      _locating = true;
      _problem = null;
    });
    PlayerLocation? here;
    LocationProblem? problem;
    try {
      final (latitude, longitude) = await ref
          .read(deviceLocationProvider)
          .now();
      if (!mounted || locate != _locate) return;
      here = pointLocation(
        latitude,
        longitude,
        await addressNear(ref.read(geocodingProvider), latitude, longitude),
        unnamed: 'Lokasi HP-mu',
      );
    } on LocationException catch (e) {
      problem = e.problem;
    }
    if (!mounted || locate != _locate) return;
    setState(() {
      _locating = false;
      _problem = problem;
    });
    // Selalu ada di baris teratas, jadi tidak perlu masuk "Terakhir dipakai".
    if (here != null) _use(here, remember: false);
  }

  /// Pemain memilih cara lain selagi GPS-nya masih mencari.
  void _stopLocating() {
    _locate++;
    _locating = false;
  }

  void _openSettings(LocationProblem problem) {
    _inSettings = true;
    ref.read(deviceLocationProvider).openSettings(problem);
  }

  void _backFromSettings() {
    if (!_inSettings) return;
    _inSettings = false;
    _useDevice();
  }

  Future<void> _openMap() async {
    setState(_stopLocating);
    final picked = await context.push<PlayerLocation>('/lokasi/peta');
    if (picked != null && mounted) _use(picked);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        YbSheetHeader(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const YbNightBar(title: 'Pilih lokasi'),
              const SizedBox(height: 14),
              YbNightSearch(
                controller: _query,
                hint: 'Cari tempat atau kota',
                busy: _loading,
                onChanged: _changed,
                onSubmitted: (_) => _find(thorough: true),
              ),
            ],
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
              children: _searching ? _results() : _choices(),
            ),
          ),
        ),
      ],
    ),
  );

  List<Widget> _choices() {
    final current = widget.apply ? ref.watch(playerLocationProvider) : null;
    final all = ref.watch(recentLocationsProvider);
    final recent = [
      for (final l in all)
        if (l != current) l,
    ];
    return [
      YbGroup(
        children: [
          YbListRow(
            icon: Icons.my_location_rounded,
            title: 'Lokasi saat ini',
            footer: _locating || _problem != null ? _deviceStatus() : null,
            trailing: _locating ? const YbLoading(radius: 10) : null,
            chevron: false,
            onTap: _useDevice,
          ),
          YbListRow(
            icon: Icons.map_outlined,
            title: 'Pilih di peta',
            onTap: _openMap,
          ),
        ],
      ),
      if (current != null) ...[
        const SizedBox(height: 24),
        const YbSectionTitle('Dipakai sekarang'),
        const SizedBox(height: 10),
        YbGroup(
          children: [
            _LocationRow(
              current,
              icon: Icons.place_outlined,
              trailing: YbDeleteButton(
                tooltip: 'Hapus lokasiku',
                quiet: true,
                onPressed: () {
                  final notifier = ref.read(playerLocationProvider.notifier);
                  notifier.set(null);
                  showYbUndo(
                    ScaffoldMessenger.of(context),
                    'Lokasimu dihapus.',
                    () => notifier.set(current),
                  );
                },
              ),
              onTap: () => _use(current, remember: false),
            ),
          ],
        ),
      ],
      if (recent.isNotEmpty) ...[
        const SizedBox(height: 24),
        Row(
          children: [
            const Expanded(child: YbSectionTitle('Terakhir dipakai')),
            YbDeleteButton(
              tooltip: 'Hapus lokasi terakhir',
              quiet: true,
              onPressed: () {
                final notifier = ref.read(recentLocationsProvider.notifier);
                notifier.set(const []);
                showYbUndo(
                  ScaffoldMessenger.of(context),
                  'Lokasi terakhir dihapus.',
                  () => notifier.set(all),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 4),
        YbGroup(
          children: [
            for (final l in recent)
              _LocationRow(
                l,
                icon: Icons.history_rounded,
                onTap: () => _use(l),
              ),
          ],
        ),
      ],
      const SizedBox(height: 16),
      Text(
        'Titik lokasimu hanya disimpan di HP ini.',
        style: YbText.body(size: 13, color: YbColors.muted),
      ),
    ];
  }

  /// Di bawah "Lokasi saat ini": masih dicari, atau kenapa tidak didapat.
  Widget _deviceStatus() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // Langsung dibacakan pembaca layar.
      Semantics(
        container: true,
        liveRegion: true,
        child: Text(
          _problem?.message ?? 'Mencari lokasimu…',
          style: YbText.body(size: 13, color: YbColors.muted),
        ),
      ),
      if (_problem case final problem? when problem.action != null)
        YbTextLink(
          label: problem.action!,
          onPressed: () => _openSettings(problem),
        ),
    ],
  );

  List<Widget> _results() {
    final isLink = looksLikeUrl(_text);
    final clubs = isLink
        ? const <ClubPlace>[]
        : clubPlaces(ref.watch(pbListProvider).value ?? const <Pb>[], _text);
    final places = [
      for (final p in _places)
        if (!clubs.any((c) => samePlace(c.location, p))) p,
    ].take(_maxPlaces);
    return [
      if (clubs.isNotEmpty || places.isNotEmpty) ...[
        YbGroup(
          children: [
            for (final c in clubs)
              YbListRow(
                icon: Icons.sports_tennis_rounded,
                title: c.location.name,
                subtitle: c.detail,
                chevron: false,
                onTap: () => _use(c.location),
              ),
            for (final p in places)
              YbListRow(
                icon: Icons.place_outlined,
                title: placeName(p),
                subtitle: p.detail.isNotEmpty
                    ? p.detail
                    : placeLabel(p.district, p.area),
                trailing: _picked == p ? const YbLoading(radius: 10) : null,
                chevron: false,
                onTap: () => _pick(p),
              ),
          ],
        ),
        const SizedBox(height: 16),
      ],
      if (_loading && places.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(child: YbLoading()),
        )
      else if (_failed)
        YbEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Pencarian butuh internet',
          message: 'Periksa koneksimu, lalu coba lagi.',
          actionLabel: 'Coba lagi',
          onAction: () => _find(thorough: true),
        )
      else if (clubs.isEmpty && places.isEmpty)
        YbEmptyState(
          icon: Icons.search_off_rounded,
          title: 'Tempatnya belum ketemu',
          message: isLink
              ? 'Ketik saja nama tempat atau kecamatannya.'
              : 'Salin link tempatnya dari Google Maps, lalu tempel di atas.',
          actionLabel: 'Pilih di peta',
          onAction: _openMap,
        )
      else if (!_loading && !isLink) ...[
        Text(
          'Belum ada yang cocok? Tempel link tempatnya dari Google Maps di '
          'atas.',
          style: YbText.label(),
        ),
        YbTextLink(label: 'Pilih di peta', onPressed: _openMap),
      ],
    ];
  }
}

/// Satu lokasi yang pernah dipilih.
class _LocationRow extends StatelessWidget {
  const _LocationRow(
    this.location, {
    required this.icon,
    required this.onTap,
    this.trailing,
  });

  final PlayerLocation location;
  final IconData icon;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => YbListRow(
    icon: icon,
    title: location.name,
    subtitle: location.area.isEmpty || location.area == location.name
        ? null
        : location.area,
    trailing: trailing,
    chevron: false,
    onTap: onTap,
  );
}
