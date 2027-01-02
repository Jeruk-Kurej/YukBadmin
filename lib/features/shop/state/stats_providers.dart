import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/supabase_config.dart';
import '../data/stats_models.dart';
import '../data/stats_repository.dart';

/// Null di mode lokal: tanpa server tidak ada yang dicatat.
final statsRepositoryProvider = Provider<StatsRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : SupabaseStatsRepository(client);
});

/// Ringkasan statistik satu toko (id toko).
final shopStatsProvider = FutureProvider.autoDispose.family<ShopStats, String>((
  ref,
  shopId,
) {
  final repo = ref.watch(statsRepositoryProvider);
  if (repo == null) throw StateError('Statistik butuh koneksi ke server.');
  return repo.stats(shopId);
});

/// Peminat satu toko (id toko): hanya pengguna yang mengizinkan.
final shopInterestedProvider = FutureProvider.autoDispose
    .family<List<Interested>, String>((ref, shopId) {
      final repo = ref.watch(statsRepositoryProvider);
      if (repo == null) throw StateError('Statistik butuh koneksi ke server.');
      return repo.interested(shopId);
    });

/// Mencatat kejadian produk tanpa pernah mengganggu layar pemain: semua
/// galat ditelan. Tayangan dikumpulkan (satu kali per produk dan sumber per
/// sesi) lalu dikirim berkelompok.
class StatsRecorder {
  StatsRecorder(this._repo, {this.flushDelay = const Duration(seconds: 5)});

  final StatsRepository? _repo;
  final Duration flushDelay;

  /// Batas baris per panggilan di server.
  static const batchSize = 50;

  final _seen = <String>{};
  final _pending = <({String productId, StatSource source})>[];
  Timer? _timer;

  void tap(String productId, StatSource source) =>
      _send(productId, StatKind.tekan, source);

  void contact(String productId, StatSource source) =>
      _send(productId, StatKind.kontak, source);

  /// Halaman toko dibuka.
  void visit(String shopId) {
    final repo = _repo;
    if (repo == null) return;
    unawaited(_quiet(() => repo.visit(shopId)));
  }

  void _send(String productId, StatKind kind, StatSource source) {
    final repo = _repo;
    if (repo == null) return;
    unawaited(_quiet(() => repo.record(productId, kind, source)));
  }

  /// Produk terlihat di layar. Pasangan produk dan sumber yang sama hanya
  /// dihitung sekali per sesi.
  void seen(String productId, StatSource source) {
    if (_repo == null || !_seen.add('$productId|${source.name}')) return;
    _pending.add((productId: productId, source: source));
    _timer ??= Timer(flushDelay, () => unawaited(flush()));
  }

  /// Mengirim tayangan yang menunggu, per 50 baris.
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    final repo = _repo;
    if (repo == null || _pending.isEmpty) return;
    final rows = List.of(_pending);
    _pending.clear();
    for (var i = 0; i < rows.length; i += batchSize) {
      final end = i + batchSize > rows.length ? rows.length : i + batchSize;
      await _quiet(() => repo.impressions(rows.sublist(i, end)));
    }
  }

  void dispose() {
    unawaited(flush());
  }

  Future<void> _quiet(Future<void> Function() action) async {
    try {
      await action();
    } on Object {
      // Statistik bukan alasan layar pemain gagal.
    }
  }
}

final statsRecorderProvider = Provider<StatsRecorder>((ref) {
  final recorder = StatsRecorder(ref.watch(statsRepositoryProvider));
  ref.onDispose(recorder.dispose);
  return recorder;
});
