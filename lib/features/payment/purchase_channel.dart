import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'payment.dart';

/// Cara pembelian ditawarkan di app.
enum PurchaseChannel {
  /// Tombol Bayar membuka Midtrans di dalam app.
  inApp,

  /// Hanya status pembayaran yang tampil, tanpa tombol beli.
  statusOnly,
}

/// Aturan cara bayar per platform. Aturan peninjauan App Store (3.1.1)
/// mewajibkan barang atau layanan digital yang dipakai di dalam app memakai
/// In-App Purchase, dan melarang tautan ke halaman bayar di luar app. Jadi
/// saat app dirilis ke App Store, iOS hanya menampilkan status untuk
/// pembelian digital. Selama tugas kuliah (app dipasang lewat Xcode atau
/// TestFlight), iOS tetap memakai Midtrans.
///
/// Layar tidak boleh memeriksa platform sendiri; selalu lewat
/// [purchaseChannelProvider].
PurchaseChannel purchaseChannelFor({
  required PaymentKind kind,
  required TargetPlatform platform,
  required bool appStoreRelease,
}) {
  if (appStoreRelease && platform == TargetPlatform.iOS && kind.isDigital) {
    return PurchaseChannel.statusOnly;
  }
  return PurchaseChannel.inApp;
}

/// Sakelar rilis App Store. Nyalakan saat membangun untuk App Store:
/// `flutter build ipa --dart-define=APP_STORE_RELEASE=true`.
final appStoreReleaseProvider = Provider<bool>(
  (ref) => const bool.fromEnvironment('APP_STORE_RELEASE'),
);

/// Cara bayar untuk [PaymentKind] di platform yang sedang berjalan.
final purchaseChannelProvider = Provider.family<PurchaseChannel, PaymentKind>(
  (ref, kind) => purchaseChannelFor(
    kind: kind,
    platform: defaultTargetPlatform,
    appStoreRelease: ref.watch(appStoreReleaseProvider),
  ),
);
