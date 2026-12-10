import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/payment/payment.dart';
import 'package:yukbadmin/features/payment/purchase_channel.dart';

void main() {
  test('Android selalu bayar di app', () {
    for (final kind in PaymentKind.values) {
      expect(
        purchaseChannelFor(
          kind: kind,
          platform: TargetPlatform.android,
          appStoreRelease: true,
        ),
        PurchaseChannel.inApp,
      );
    }
  });

  test('iOS masa tugas kuliah tetap bayar di app', () {
    expect(
      purchaseChannelFor(
        kind: PaymentKind.penawaranToko,
        platform: TargetPlatform.iOS,
        appStoreRelease: false,
      ),
      PurchaseChannel.inApp,
    );
  });

  test('iOS saat rilis: barang digital hanya status', () {
    for (final kind in PaymentKind.values) {
      expect(kind.isDigital, isTrue);
      expect(
        purchaseChannelFor(
          kind: kind,
          platform: TargetPlatform.iOS,
          appStoreRelease: true,
        ),
        PurchaseChannel.statusOnly,
      );
    }
  });

  test('provider membaca sakelar dan platform', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final c = ProviderContainer(
      overrides: [appStoreReleaseProvider.overrideWithValue(true)],
    );
    addTearDown(c.dispose);
    expect(
      c.read(purchaseChannelProvider(PaymentKind.promosiLomba)),
      PurchaseChannel.statusOnly,
    );
  });
}
