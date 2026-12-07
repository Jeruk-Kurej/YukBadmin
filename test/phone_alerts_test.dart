import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/notifications/phone_notifications.dart';
import 'package:yukbadmin/features/account/state/phone_alerts.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';

class _FakePhone implements PhoneNotifier {
  final sent = <String>[];

  @override
  Future<void> show({
    required int id,
    required String title,
    String? body,
  }) async => sent.add(title);
}

class _Alerts extends Notifier<List<PhoneAlert>> {
  @override
  List<PhoneAlert> build() => const [];
  void set(List<PhoneAlert> v) => state = v;
}

final _alerts = NotifierProvider<_Alerts, List<PhoneAlert>>(_Alerts.new);

PhoneAlert _a(String k) => (key: k, title: 'Judul $k', body: 'Isi $k');

void main() {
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
