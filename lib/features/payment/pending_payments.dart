import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/local_store.dart';
import '../manage/state/manage_providers.dart' show nowProvider;
import '../pb/state/providers.dart' show accountCacheKey;
import 'payment.dart';

/// Pembayaran yang halaman Midtrans-nya sudah dibuka tetapi belum tercatat
/// lunas. [until] adalah masa berlaku sebelum membayar, untuk mengenali
/// perpanjangan yang sudah masuk.
typedef PendingPayment = ({DateTime startedAt, DateTime? until});

/// Pembayaran yang sedang ditunggu, disimpan di HP supaya tombol "Cek status"
/// tetap ada setelah halaman atau app ditutup.
class PendingPaymentsNotifier extends Notifier<Map<String, PendingPayment>> {
  /// Halaman bayar Midtrans kedaluwarsa setelah sehari.
  static const _lifetime = Duration(days: 1);

  static String _key(PaymentKind kind, String refId) => '${kind.db}:$refId';

  @override
  Map<String, PendingPayment> build() {
    final store = ref.watch(localStoreProvider);
    final key = accountCacheKey(ref, CacheKeys.pendingPayments);
    listenSelf(
      (_, next) => writeCached(store, key, {
        for (final MapEntry(:key, :value) in next.entries)
          key: {
            'startedAt': value.startedAt.toIso8601String(),
            'until': value.until?.toIso8601String(),
          },
      }),
    );
    final now = ref.read(nowProvider)();
    final saved = readCached<Map<String, PendingPayment>>(store, key, (json) {
      DateTime? date(Object? v) => v == null ? null : DateTime.parse('$v');
      return {
        for (final MapEntry(:key, :value) in (json! as Map).entries)
          '$key': (
            startedAt: date((value as Map)['startedAt'])!,
            until: date(value['until']),
          ),
      };
    }, const {});
    return {
      for (final MapEntry(:key, :value) in saved.entries)
        if (now.difference(value.startedAt) < _lifetime) key: value,
    };
  }

  /// Membuka lagi halaman bayar yang sama tidak mengganti [until] pertama.
  void start(PaymentKind kind, String refId, {DateTime? until}) {
    final old = of(kind, refId);
    state = {
      ...state,
      _key(kind, refId): (
        startedAt: ref.read(nowProvider)(),
        until: old == null ? until : old.until,
      ),
    };
  }

  PendingPayment? of(PaymentKind kind, String refId) =>
      state[_key(kind, refId)];

  bool has(PaymentKind kind, String refId) => of(kind, refId) != null;

  void done(PaymentKind kind, String refId) =>
      state = {...state}..remove(_key(kind, refId));
}

final pendingPaymentsProvider =
    NotifierProvider<PendingPaymentsNotifier, Map<String, PendingPayment>>(
      PendingPaymentsNotifier.new,
    );
