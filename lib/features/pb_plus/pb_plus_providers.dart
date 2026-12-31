import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/local_store.dart';
import '../../core/data/supabase_config.dart';
import '../manage/state/manage_providers.dart';
import '../payment/payment.dart';
import '../pb/state/providers.dart' show accountCacheKey;
import 'pb_plus_models.dart';

/// Harga dan batas PB Plus dari server. Tanpa server (mode lokal) atau saat
/// gagal dibaca, dipakai angka sementara di [PbPlusConfig.fallback].
final pbPlusConfigProvider = FutureProvider<PbPlusConfig>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return PbPlusConfig.fallback;
  try {
    final rows = await client.from('pb_plus_config').select('key, value');
    return PbPlusConfig.fromRows(rows);
  } on Object {
    return PbPlusConfig.fallback;
  }
});

/// Kapan PB mencapai batas member aktif, hanya untuk mode lokal. Di mode
/// Supabase server yang menyimpannya (`pbs.limit_since`).
class LimitSinceNotifier extends Notifier<DateTime?> {
  @override
  DateTime? build() {
    final store = ref.watch(localStoreProvider);
    final key = accountCacheKey(ref, CacheKeys.pbPlusLimitSince);
    listenSelf((_, next) => writeCached(store, key, next?.toIso8601String()));
    return readCached<DateTime?>(
      store,
      key,
      (json) => json == null ? null : DateTime.parse(json as String),
      null,
    );
  }

  void set(DateTime? value) => state = value;
}

final limitSinceProvider = NotifierProvider<LimitSinceNotifier, DateTime?>(
  LimitSinceNotifier.new,
);

/// Status paket PB yang sedang dikelola. Null kalau pengguna belum punya PB.
/// Di mode Supabase dibaca dari server (`pb_plus_status`), yang sekaligus
/// memulai atau mereset masa tenggang; di mode lokal dihitung dari data PB.
final pbPlusStatusProvider = FutureProvider.autoDispose<PbPlusStatus?>((
  ref,
) async {
  final client = ref.watch(supabaseClientProvider);
  final now = ref.watch(nowProvider)();
  final config = await ref.watch(pbPlusConfigProvider.future);
  if (client != null) {
    // Dibaca ulang saat PB, jumlah member, kehadiran, atau paketnya berubah.
    final key = ref.watch(
      manageProvider.select(
        (s) => (
          s.pb?.id,
          s.members.length,
          s.events.fold(0, (sum, e) => sum + e.attendees.length),
          s.pb?.plusUntil,
        ),
      ),
    );
    // Server baru menghitung member dan kehadiran setelah perubahannya sampai.
    ref.listen(syncStatusProvider, (before, now) {
      if (before != now && now == SyncStatus.tersimpan) ref.invalidateSelf();
    });
    final id = key.$1;
    if (id == null) return null;
    final json = await client.rpc('pb_plus_status', params: {'p_pb': id});
    return PbPlusStatus.fromJson(Map<String, dynamic>.from(json as Map));
  }
  final state = ref.watch(manageProvider);
  final pb = state.pb;
  if (pb == null) return null;
  final since = ref.watch(limitSinceProvider);
  final status = computePlusStatus(
    plusUntil: pb.plusUntil,
    members: state.members,
    events: state.events,
    config: config,
    now: now,
    limitSince: since,
  );
  // Memulai atau mereset masa tenggang, seperti yang dilakukan server.
  if (status.atLimit && since == null) {
    Future.microtask(() => ref.read(limitSinceProvider.notifier).set(now));
  } else if (!status.atLimit && since != null) {
    Future.microtask(() => ref.read(limitSinceProvider.notifier).set(null));
  }
  return status;
});

/// PB yang sedang dikelola memakai PB Plus. Selama jawaban server belum ada,
/// misalnya tanpa koneksi, dipakai tanggal yang tersimpan di HP.
final managedPlusProvider = Provider.autoDispose<bool>((ref) {
  final status = ref.watch(pbPlusStatusProvider).value;
  if (status != null) return status.plus;
  final now = ref.watch(nowProvider)();
  return ref.watch(manageProvider.select((s) => s.pb?.isPlus(now) ?? false));
});

/// Pengingat PB Plus yang sudah ditutup pengurus. Kuncinya memuat bulan atau
/// tanggal berakhir, jadi pengingat yang sama muncul lagi saat keadaannya
/// berubah.
class PlusHintsClosedNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    final store = ref.watch(localStoreProvider);
    final key = accountCacheKey(ref, CacheKeys.pbPlusHintsClosed);
    listenSelf((_, next) => writeCached(store, key, next.toList()));
    return readCached<Set<String>>(
      store,
      key,
      (json) => {for (final k in json! as List) k as String},
      const {},
    );
  }

  void close(String key) => state = {...state, key};
}

final plusHintsClosedProvider =
    NotifierProvider<PlusHintsClosedNotifier, Set<String>>(
      PlusHintsClosedNotifier.new,
    );

/// Jenis pembayaran untuk lama langganan.
enum PbPlusPeriod {
  bulan(PaymentKind.pbPlusBulan, 1),
  tahun(PaymentKind.pbPlusTahun, 12);

  const PbPlusPeriod(this.kind, this.months);
  final PaymentKind kind;
  final int months;

  int price(PbPlusConfig c) => this == bulan ? c.priceMonth : c.priceYear;
}
