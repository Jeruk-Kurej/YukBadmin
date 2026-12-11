import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/data/supabase_config.dart';
import 'payment_log.dart';

/// Yang dibayar ke YukBadmin. Nilai [db] sama dengan kolom `payments.kind`
/// dan isian `kind` Edge Function `buat-pembayaran`.
enum PaymentKind {
  promosiLomba('promosi_lomba'),
  langgananToko('langganan_toko'),
  penawaranToko('penawaran_toko'),
  pbPlusBulan('pb_plus_bulan'),
  pbPlusTahun('pb_plus_tahun');

  const PaymentKind(this.db);
  final String db;

  /// Barang atau layanan digital yang dipakai di dalam app. Semua yang
  /// dijual sekarang termasuk di sini. Iuran sesi main nanti bernilai false,
  /// karena layanan yang dinikmati di dunia nyata boleh memakai Midtrans di
  /// iOS (App Review Guidelines 3.1.5).
  bool get isDigital => true;
}

/// Harga yang ditampilkan app. Harga yang ditagih ditentukan Edge Function
/// `buat-pembayaran` (app tidak pernah mengirim nominal); samakan keduanya
/// kalau harga berubah. Angka sementara, ditentukan tim.
abstract final class Pricing {
  static const competitionPromo = 25000;
  static const shopMonthly = 49000;

  static int of(PaymentKind kind) => switch (kind) {
    PaymentKind.promosiLomba => competitionPromo,
    PaymentKind.langgananToko => shopMonthly,
    // Nominal penawaran berbeda per toko; ditentukan server dari baris
    // penawaran.
    PaymentKind.penawaranToko => 0,
    // Harga PB Plus dibaca dari `pb_plus_config` di server; yang tampil di
    // app berasal dari status paket, bukan dari angka ini.
    PaymentKind.pbPlusBulan || PaymentKind.pbPlusTahun => 0,
  };
}

/// Hasil memulai pembayaran.
sealed class PaymentOutcome {
  const PaymentOutcome();
}

/// Sudah lunas (mode demo).
class PaymentPaid extends PaymentOutcome {
  const PaymentPaid();
}

/// Halaman Midtrans sudah dibuka; lunas atau tidaknya baru diketahui setelah
/// server menerima notifikasi Midtrans.
class PaymentPending extends PaymentOutcome {
  const PaymentPending(this.orderId);
  final String orderId;
}

class PaymentFailed extends PaymentOutcome {
  const PaymentFailed(this.message);
  final String message;
}

abstract interface class PaymentGateway {
  /// True untuk pembayaran simulasi (mode lokal dan tes).
  bool get isDemo;

  Future<PaymentOutcome> start(PaymentKind kind, String refId);

  /// Meminta server menanyakan status pembayaran [refId] ke Midtrans dan
  /// menandai lunas kalau sudah dibayar. Dipanggil tombol "Cek status",
  /// supaya pembayaran tetap tercatat walau notifikasi Midtrans tidak
  /// sampai. Setelah ini, baca ulang data dari server.
  Future<void> check(PaymentKind kind, String refId);
}

/// Mode lokal: langsung lunas, tanpa uang dan tanpa jaringan. [onPaid]
/// mencatat pembayaran demo supaya Ringkasan admin memakai data sungguhan
/// dari app, bukan angka karangan.
class DemoPaymentGateway implements PaymentGateway {
  const DemoPaymentGateway({this.onPaid});

  final Future<void> Function(PaymentKind kind, String refId)? onPaid;

  @override
  bool get isDemo => true;

  @override
  Future<PaymentOutcome> start(PaymentKind kind, String refId) async {
    await onPaid?.call(kind, refId);
    return const PaymentPaid();
  }

  /// Mode demo langsung lunas saat [start], jadi tidak ada yang dicek.
  @override
  Future<void> check(PaymentKind kind, String refId) async {}
}

/// Gerbang demo yang mencatat ke [paymentLogProvider].
DemoPaymentGateway demoGatewayFor(Ref ref) => DemoPaymentGateway(
  onPaid: (kind, refId) =>
      ref.read(paymentLogProvider.notifier).recordDemo(kind, refId),
);

/// Midtrans Snap (Sandbox) lewat Edge Function `buat-pembayaran`. Server key
/// hanya ada di server; app menerima tautan halaman bayar lalu membukanya.
class MidtransPaymentGateway implements PaymentGateway {
  MidtransPaymentGateway(this.client, {Future<bool> Function(Uri)? open})
    : _open = open ?? _openInApp;

  final SupabaseClient client;
  final Future<bool> Function(Uri) _open;

  static Future<bool> _openInApp(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.inAppBrowserView);

  @override
  bool get isDemo => false;

  @override
  Future<PaymentOutcome> start(PaymentKind kind, String refId) async {
    final FunctionResponse response;
    try {
      response = await client.functions.invoke(
        'buat-pembayaran',
        body: {'kind': kind.db, 'ref_id': refId},
      );
    } on FunctionException catch (e) {
      final details = e.details;
      final message = details is Map ? details['error'] : null;
      return PaymentFailed(
        message is String ? message : 'Pembayaran gagal dimulai. Coba lagi.',
      );
    } on SocketException {
      return const PaymentFailed(
        'Tidak ada koneksi internet. Sambungkan dulu, lalu coba lagi.',
      );
    }
    final data = response.data;
    final orderId = data is Map ? data['order_id'] : null;
    final url = data is Map ? data['redirect_url'] : null;
    if (orderId is! String || url is! String) {
      return const PaymentFailed('Pembayaran gagal dimulai. Coba lagi.');
    }
    final opened = await _open(Uri.parse(url));
    if (!opened) {
      return const PaymentFailed('Halaman pembayaran tidak bisa dibuka.');
    }
    return PaymentPending(orderId);
  }

  @override
  Future<void> check(PaymentKind kind, String refId) async {
    try {
      await client.functions.invoke(
        'cek-pembayaran',
        body: {'kind': kind.db, 'ref_id': refId},
      );
    } on FunctionException catch (e) {
      // 404: fungsi belum di-deploy. Tetap baca ulang data dari server,
      // yang mungkin sudah lunas lewat notifikasi Midtrans.
      if (e.status != 404) rethrow;
    }
  }
}

final paymentGatewayProvider = Provider<PaymentGateway>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? demoGatewayFor(ref) : MidtransPaymentGateway(client);
});
