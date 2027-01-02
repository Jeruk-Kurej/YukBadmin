import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/core/widgets/yb_brand.dart' show YbNewDot;
import 'package:yukbadmin/features/admin/state/admin_pb_news.dart';
import 'package:yukbadmin/features/admin/state/admin_providers.dart';
import 'package:yukbadmin/features/admin/state/admin_seen.dart';
import 'package:yukbadmin/features/admin/state/admin_shops.dart';
import 'package:yukbadmin/features/admin/state/admin_waiting.dart';
import 'package:yukbadmin/features/admin/widgets/admin_widgets.dart';
import 'package:yukbadmin/features/gear/data/gear_models.dart';
import 'package:yukbadmin/features/gear/state/gear_providers.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/moderation/data/moderation.dart';
import 'package:yukbadmin/features/payment/payment.dart';
import 'package:yukbadmin/features/payment/payment_log.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/features/shop/data/shop_offer.dart';
import 'package:yukbadmin/main.dart';

final _now = DateTime(2027, 1, 1, 15);

AdminPb _pb({DateTime? createdAt}) => AdminPb(
  id: 'garuda',
  name: 'PB Garuda Muda',
  venue: 'GOR Sukolilo',
  district: 'Sukolilo',
  area: 'Surabaya',
  managerName: 'Pak Hendra',
  managerWhatsapp: '6281234567890',
  members: 28,
  createdAt: createdAt ?? DateTime(2026, 8, 12),
);

PaymentRecord _plus(
  String id,
  DateTime at, {
  PaymentStatus status = PaymentStatus.lunas,
}) => PaymentRecord(
  orderId: id,
  kind: PaymentKind.pbPlusBulan,
  refId: 'garuda',
  amount: 49000,
  status: status,
  createdAt: at,
  paidAt: status == PaymentStatus.lunas ? at : null,
);

Shop _shop(
  String id,
  String name, {
  ShopStatus status = ShopStatus.aktif,
  DateTime? until,
  ShopPlan? asks,
  bool hidden = false,
}) => Shop(
  id: id,
  name: name,
  address: 'Jl. Raya Nginden No. 12, Surabaya',
  district: 'Sukolilo',
  whatsapp: '6282155550101',
  hours: 'Setiap hari',
  description: '',
  status: status,
  subscribedUntil: until,
  planRequest: asks,
  hidden: hidden,
  createdAt: _now.subtract(const Duration(hours: 2)),
);

final _shops = [
  _shop('baru', 'Kertajaya Sport', status: ShopStatus.menungguTinjauan),
  _shop('habis', 'Toko Gesit Sport', until: DateTime(2027, 1, 5, 20)),
  _shop('aman', 'Mega Sport', until: DateTime(2027, 1, 28)),
  _shop(
    'ganti',
    'Rungkut Sport',
    until: DateTime(2027, 1, 28),
    asks: ShopPlan.pro,
  ),
];

class _Log extends PaymentLogNotifier {
  @override
  Future<List<PaymentRecord>> build() async => [
    _plus('1', DateTime(2027, 1, 1, 11, 20)),
  ];
}

void main() {
  group('titik biru', () {
    test('baru sampai dibuka, dan paling lama tujuh hari', () {
      final at = _now.subtract(const Duration(hours: 3));
      expect(isAdminNews(const {}, 'k', at, _now), isTrue);
      expect(isAdminNews({'k': _now}, 'k', at, _now), isFalse);
      // Dibuka sebelum kejadiannya: tetap baru.
      expect(
        isAdminNews(
          {'k': at.subtract(const Duration(hours: 1))},
          'k',
          at,
          _now,
        ),
        isTrue,
      );
      final old = _now.subtract(const Duration(days: 8));
      expect(isAdminNews(const {}, 'k', old, _now), isFalse);
      expect(isAdminNews(const {}, 'k', null, _now), isFalse);
    });

    test('tersimpan di HP, dan yang lama dibuang', () {
      final store = MemoryLocalStore();
      ProviderContainer open(DateTime now) {
        final c = ProviderContainer(
          overrides: [
            localStoreProvider.overrideWithValue(store),
            nowProvider.overrideWithValue(() => now),
          ],
        );
        addTearDown(c.dispose);
        return c;
      }

      open(_now).read(adminSeenProvider.notifier).mark(AdminSeen.pb('a'));
      expect(open(_now).read(adminSeenProvider), {'pb|a': _now});
      final later = open(_now.add(const Duration(days: 61)));
      later.read(adminSeenProvider.notifier).mark(AdminSeen.payments);
      expect(later.read(adminSeenProvider).keys, [AdminSeen.payments]);
    });
  });

  group('kabar PB', () {
    test('pembayaran pertama naik ke Plus, berikutnya perpanjangan', () {
      final history = pbHistory(_pb(), [
        _plus('2', DateTime(2027, 1, 1, 11)),
        _plus('1', DateTime(2026, 12, 1, 9)),
        _plus('x', DateTime(2026, 12, 20), status: PaymentStatus.gagal),
      ]);
      expect(history.map((e) => e.kind), [
        PbNewsKind.renewed,
        PbNewsKind.upgraded,
        PbNewsKind.registered,
      ]);
    });

    test('yang baru terjadi didahulukan dari Plus yang mau habis', () {
      final soon = DateTime(2027, 1, 6, 15);
      expect(pbNews(_pb(), const [], null, _now), isNull);
      final ending = pbNews(_pb(), const [], soon, _now)!;
      expect(ending.label(_now), 'Plus habis 5 hari lagi');
      expect(ending.isNews, isFalse);
      expect(
        pbNews(
          _pb(createdAt: _now.subtract(const Duration(days: 1))),
          const [],
          soon,
          _now,
        )!.kind,
        PbNewsKind.registered,
      );
      expect(pbNews(_pb(), const [], DateTime(2027, 2, 1), _now), isNull);
    });
  });

  test('waktu lalu dan sisa hari', () {
    String ago(DateTime at) => agoText(at, _now);
    expect(ago(DateTime(2027, 1, 1, 14, 30)), 'Baru saja');
    expect(ago(DateTime(2027, 1, 1, 11)), '4 jam lalu');
    expect(ago(DateTime(2026, 12, 31, 14)), 'Kemarin');
    expect(ago(DateTime(2026, 12, 29)), '3 hari lalu');
    expect(ago(DateTime(2026, 12, 20)), '20 Desember 2026');
    expect(inDaysText(DateTime(2027, 1, 5, 1), _now), '4 hari lagi');
    expect(inDaysText(DateTime(2027, 1, 2, 1), _now), 'besok');
  });

  test('toko yang perlu ditindak', () {
    bool needs(Shop s) => shopNeedsWork(s, _now);
    expect(_shops.map(needs), [false, true, false, true]);
    expect(
      needs(_shop('x', 'X', until: DateTime(2027, 1, 5), hidden: true)),
      isFalse,
    );
    // Yang sudah lewat tidak dihitung "mau habis".
    expect(needs(_shop('y', 'Y', until: DateTime(2026, 12, 30))), isFalse);
  });

  Future<ProviderContainer> open(
    WidgetTester tester,
    String route, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          nowProvider.overrideWithValue(() => _now),
          adminEmailsProvider.overrideWithValue({'bryan@contoh.id'}),
          allShopsProvider.overrideWith((ref) async => _shops),
          allProductsProvider.overrideWith((ref) async => const <Product>[]),
          paymentLogProvider.overrideWith(_Log.new),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    await tester.pumpAndSettle();
    c.read(routerProvider).go(route);
    await tester.pumpAndSettle();
    return c;
  }

  testWidgets('tab Toko: pengajuan, yang perlu ditindak, lalu detailnya', (
    tester,
  ) async {
    final c = await open(tester, '/admin/toko');
    expect(c.read(adminWaitingProvider).shops, 3);
    expect(find.text('Kertajaya Sport'), findsOneWidget);
    expect(find.text('Belum dihubungi'), findsOneWidget);
    expect(find.text('2 jam lalu'), findsOneWidget);

    await tester.tap(find.text('Aktif'));
    await tester.pumpAndSettle();
    expect(find.text('Perlu ditindak'), findsOneWidget);
    expect(find.text('Minta ganti ke Pro'), findsOneWidget);
    expect(find.text('Aktif sampai 28 Januari 2027'), findsNWidgets(2));
    await tester.tap(find.text('Paket habis 4 hari lagi, 5 Januari 2027'));
    await tester.pumpAndSettle();
    expect(find.text('Paket habis 4 hari lagi'), findsOneWidget);
    expect(find.text('Kirim penawaran perpanjangan'), findsOneWidget);
  });

  testWidgets('toko yang sudah dichat tidak lagi "Belum dihubungi"', (
    tester,
  ) async {
    final c = await open(tester, '/admin/toko');
    c.read(adminSeenProvider.notifier).mark(AdminSeen.chatted('baru'));
    await tester.pumpAndSettle();
    expect(find.text('Belum dihubungi'), findsNothing);
    expect(find.text('Sudah dihubungi'), findsOneWidget);
  });

  testWidgets('titik biru Riwayat pembayaran hilang setelah dibuka', (
    tester,
  ) async {
    await open(tester, '/admin/akun');
    expect(find.byType(YbNewDot), findsOneWidget);
    await tester.ensureVisible(find.text('Riwayat pembayaran'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Riwayat pembayaran'));
    await tester.pumpAndSettle();
    // Selama dibaca titiknya masih menandai yang baru.
    expect(find.byType(YbNewDot), findsOneWidget);
    await tester.tap(find.byTooltip('Kembali'));
    await tester.pumpAndSettle();
    expect(find.byType(YbNewDot), findsNothing);
  });
}
