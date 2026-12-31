import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/notifications/phone_notifications.dart';
import 'package:yukbadmin/features/admin/state/admin_providers.dart';
import 'package:yukbadmin/features/gear/data/gear_models.dart';
import 'package:yukbadmin/features/gear/state/gear_providers.dart';
import 'package:yukbadmin/features/shop/data/shop_offer.dart';
import 'package:yukbadmin/features/account/data/activity_feed.dart';
import 'package:yukbadmin/features/account/state/notices.dart';
import 'package:yukbadmin/features/account/state/phone_alerts.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart'
    show nowProvider;
import 'package:yukbadmin/features/pb/state/providers.dart';

class _FakePhone implements PhoneNotifier {
  final sent = <String>[];

  @override
  Future<void> show({
    required int id,
    required String title,
    String? body,
    String? topic,
  }) async => sent.add(title);
}

class _Alerts extends Notifier<List<PhoneAlert>> {
  @override
  List<PhoneAlert> build() => const [];
  void set(List<PhoneAlert> v) => state = v;
}

final _alerts = NotifierProvider<_Alerts, List<PhoneAlert>>(_Alerts.new);

PhoneAlert _a(String k) => (key: k, title: 'Judul $k', body: 'Isi $k');

Shop _shop(String id, {ShopPlan? request}) => Shop(
  id: id,
  name: 'Toko $id',
  address: 'Jl. Uji',
  district: 'Gubeng',
  whatsapp: '6282199990000',
  hours: '',
  description: '',
  planRequest: request,
  planRequestedAt: request == null ? null : DateTime(2026, 12, 10, 9),
);

void main() {
  group('permintaan ganti paket untuk admin', () {
    ProviderContainer make({required bool admin}) {
      final c = ProviderContainer(
        overrides: [
          isAdminProvider.overrideWith((ref) async => admin),
          allShopsProvider.overrideWith(
            (ref) async => [_shop('a', request: ShopPlan.plus), _shop('b')],
          ),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('admin mendapat satu notifikasi per permintaan', () async {
      final c = make(admin: true);
      await c.read(isAdminProvider.future);
      await c.read(allShopsProvider.future);
      final alerts = c.read(planRequestAlertsProvider);
      expect(alerts, hasLength(1));
      expect(alerts.single.key, 'ganti-paket|a|2026-12-10T09:00:00.000');
      expect(alerts.single.title, 'Toko minta ganti paket');
      expect(alerts.single.body, 'Toko a ingin ganti ke Plus.');
    });

    test('bukan admin: tidak ada notifikasi ganti paket', () async {
      final c = make(admin: false);
      await c.read(isAdminProvider.future);
      await c.read(allShopsProvider.future);
      expect(c.read(planRequestAlertsProvider), isEmpty);
    });
  });

  test(
    'pertama kali dicek tidak ada yang dikirim; berikutnya hanya yang baru',
    () {
      expect(newPhoneAlerts(null, [_a('1')]), isEmpty);
      expect(newPhoneAlerts({'1'}, [_a('1'), _a('2')]).map((a) => a.key), [
        '2',
      ]);
    },
  );

  test('notifikasi baru dikirim ke HP sekali saja', () async {
    final phone = _FakePhone();
    final c = ProviderContainer(
      overrides: [
        phoneNotifierProvider.overrideWithValue(phone),
        phoneAlertsProvider.overrideWith((ref) => ref.watch(_alerts)),
      ],
    );
    addTearDown(c.dispose);
    c.read(sessionProvider.notifier).signInDemo();
    c.listen(phoneAlertDeliveryProvider, (_, _) {});
    Future<void> settle() => Future<void>.delayed(Duration.zero);

    // Daftar kosong saat data belum termuat tidak dijadikan patokan.
    await settle();
    expect(c.read(shownAlertsProvider), isNull);

    // Isi pertama dianggap sudah terlihat di app.
    c.read(_alerts.notifier).set([_a('lama')]);
    await settle();
    expect(phone.sent, isEmpty);

    c.read(_alerts.notifier).set([_a('lama'), _a('baru')]);
    await settle();
    expect(phone.sent, ['Judul baru']);

    c.read(_alerts.notifier).set([_a('baru'), _a('lama')]);
    await settle();
    expect(phone.sent, ['Judul baru']);
  });

  test('tagihan yang baru dibuat tidak langsung masuk ke HP', () {
    final now = DateTime(2026, 12, 22, 10);
    PlayerNotice notice(NoticeKind kind, DateTime time) => PlayerNotice(
      pbId: 'pb',
      title: '${kind.name} ${time.day}',
      message: 'Isi',
      time: time,
      kind: kind,
    );
    final c = ProviderContainer(
      overrides: [
        nowProvider.overrideWithValue(() => now),
        promotionNoticesProvider.overrideWithValue(const []),
        planRequestAlertsProvider.overrideWithValue(const []),
        shopReportAlertsProvider.overrideWithValue(const []),
        pbPlusAlertsProvider.overrideWithValue(const []),
        managerAlertsProvider.overrideWithValue(const []),
        playerNoticesProvider.overrideWithValue([
          notice(NoticeKind.unpaid, DateTime(2026, 12, 26, 8)),
          notice(NoticeKind.unpaid, DateTime(2026, 12, 20, 8)),
          notice(NoticeKind.session, DateTime(2026, 12, 23, 19)),
          notice(NoticeKind.reminder, now),
        ]),
      ],
    );
    addTearDown(c.dispose);
    // Sesi tanggal 26 belum main: tagihannya dibuat pemain sendiri.
    expect(c.read(phoneAlertsProvider).map((a) => a.title), [
      'unpaid 20',
      'session 23',
      'reminder 22',
    ]);
  });

  test('tanpa akun masuk tidak ada yang dikirim', () async {
    final phone = _FakePhone();
    final c = ProviderContainer(
      overrides: [
        phoneNotifierProvider.overrideWithValue(phone),
        phoneAlertsProvider.overrideWith((ref) => ref.watch(_alerts)),
      ],
    );
    addTearDown(c.dispose);
    c.listen(phoneAlertDeliveryProvider, (_, _) {});
    c.read(_alerts.notifier).set([_a('x')]);
    await Future<void>.delayed(Duration.zero);
    expect(phone.sent, isEmpty);
    expect(c.read(shownAlertsProvider), isNull);
  });
}
