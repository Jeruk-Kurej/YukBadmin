import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/data/local_store.dart';
import '../../core/data/supabase_config.dart';
import '../manage/state/manage_providers.dart' show nowProvider;
import 'payment.dart';

/// Status pembayaran. Nilai [db] sama dengan kolom `payments.status`.
enum PaymentStatus {
  menunggu('Menunggu', 'menunggu'),
  lunas('Lunas', 'lunas'),
  gagal('Gagal', 'gagal'),
  kedaluwarsa('Kedaluwarsa', 'kedaluwarsa');

  const PaymentStatus(this.label, this.db);
  final String label;
  final String db;

  static PaymentStatus fromDb(String v) =>
      values.firstWhere((s) => s.db == v, orElse: () => menunggu);
}

extension PaymentKindLabel on PaymentKind {
  String get label => switch (this) {
    PaymentKind.promosiLomba => 'Promosi lomba',
    PaymentKind.langgananToko => 'Langganan toko',
    PaymentKind.penawaranToko => 'Kerja sama toko',
    PaymentKind.pbPlusBulan => 'PB Plus 1 bulan',
    PaymentKind.pbPlusTahun => 'PB Plus 1 tahun',
  };

  static PaymentKind fromDb(String v) =>
      PaymentKind.values.firstWhere((k) => k.db == v);
}

/// Satu pembayaran ke YukBadmin.
class PaymentRecord {
  const PaymentRecord({
    required this.orderId,
    required this.kind,
    required this.refId,
    required this.amount,
    required this.status,
    required this.createdAt,
    this.paidAt,
  });

  final String orderId;
  final PaymentKind kind;

  /// Id lomba atau toko yang dibayar.
  final String refId;
  final int amount;
  final PaymentStatus status;
  final DateTime createdAt;
  final DateTime? paidAt;

  /// Order demo dibuat app di mode lokal, bukan Midtrans.
  bool get isDemo => orderId.startsWith('DEMO-');
}

Map<String, Object?> paymentToJson(PaymentRecord p) => {
  'orderId': p.orderId,
  'kind': p.kind.db,
  'refId': p.refId,
  'amount': p.amount,
  'status': p.status.db,
  'createdAt': p.createdAt.toIso8601String(),
  'paidAt': p.paidAt?.toIso8601String(),
};

PaymentRecord paymentFromJson(Object? json) {
  final m = json! as Map<String, Object?>;
  return PaymentRecord(
    orderId: m['orderId']! as String,
    kind: PaymentKindLabel.fromDb(m['kind']! as String),
    refId: m['refId']! as String,
    amount: m['amount']! as int,
    status: PaymentStatus.fromDb(m['status']! as String),
    createdAt: DateTime.parse(m['createdAt']! as String),
    paidAt: m['paidAt'] == null ? null : DateTime.parse(m['paidAt']! as String),
  );
}

PaymentRecord paymentFromRow(Map<String, dynamic> r) => PaymentRecord(
  orderId: r['order_id'] as String,
  kind: PaymentKindLabel.fromDb(r['kind'] as String),
  refId: r['ref_id'] as String,
  amount: r['amount'] as int,
  status: PaymentStatus.fromDb(r['status'] as String),
  createdAt: DateTime.parse(r['created_at'] as String).toLocal(),
  paidAt: r['paid_at'] == null
      ? null
      : DateTime.parse(r['paid_at'] as String).toLocal(),
);

/// Catatan pembayaran. Mode lokal mencatat pembayaran demo di perangkat;
/// dengan Supabase membaca tabel `payments` (ditulis Edge Function, admin
/// bisa membaca semuanya lewat RLS).
class PaymentLogNotifier extends AsyncNotifier<List<PaymentRecord>> {
  @override
  Future<List<PaymentRecord>> build() async {
    final client = ref.watch(supabaseClientProvider);
    if (client != null) return _fetchRemote(client);
    final store = ref.watch(localStoreProvider);
    return readCached<List<PaymentRecord>>(
      store,
      CacheKeys.payments,
      (json) => [for (final p in json! as List) paymentFromJson(p)],
      const [],
    );
  }

  Future<List<PaymentRecord>> _fetchRemote(SupabaseClient client) async {
    final rows = await client
        .from('payments')
        .select()
        .order('created_at', ascending: false)
        .limit(200);
    return [for (final r in rows) paymentFromRow(r)];
  }

  /// Mencatat pembayaran demo yang langsung lunas (mode lokal).
  Future<void> recordDemo(PaymentKind kind, String refId, {int? amount}) async {
    final now = ref.read(nowProvider)();
    final record = PaymentRecord(
      orderId: 'DEMO-${now.microsecondsSinceEpoch}',
      kind: kind,
      refId: refId,
      amount: amount ?? Pricing.of(kind),
      status: PaymentStatus.lunas,
      createdAt: now,
      paidAt: now,
    );
    await add(record);
  }

  /// Menambah catatan di mode lokal. Dengan Supabase, catatan ditulis
  /// server, jadi cukup dibaca ulang.
  Future<void> add(PaymentRecord record) async {
    if (ref.read(supabaseClientProvider) != null) {
      ref.invalidateSelf();
      return;
    }
    final list = [record, ...(await future)];
    writeCached(ref.read(localStoreProvider), CacheKeys.payments, [
      for (final p in list) paymentToJson(p),
    ]);
    state = AsyncData(list);
  }
}

final paymentLogProvider =
    AsyncNotifierProvider<PaymentLogNotifier, List<PaymentRecord>>(
      PaymentLogNotifier.new,
    );
