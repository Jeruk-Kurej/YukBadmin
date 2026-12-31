import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/core/notifications/phone_notifications.dart';
import 'package:yukbadmin/core/notifications/push_notifications.dart';
import 'package:yukbadmin/features/account/data/activity_feed.dart'
    show NoticeKind;
import 'package:yukbadmin/features/account/state/phone_alerts.dart';
import 'package:yukbadmin/features/account/state/push_registration.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart' show MemberType;
import 'package:yukbadmin/features/pb/state/providers.dart';

class _FakePush implements PushService {
  final log = <String>[];
  final changes = StreamController<String>.broadcast();
  final open = StreamController<PushMessage>.broadcast();
  var offline = false;

  /// Firebase mengirim ulang alamat yang sama tiap kali didaftarkan.
  var repeats = false;
  var given = false;

  @override
  String get platform => 'android';
  @override
  Future<void> askPermission() async => log.add('izin');
  @override
  Future<void> register() async {
    if (repeats || !given) changes.add('hp-1');
    given = true;
  }

  @override
  Stream<String> get addresses => changes.stream;
  @override
  Stream<PushMessage> get whileOpen => open.stream;
  @override
  Future<void> forget() async {
    if (offline) throw Exception('tanpa internet');
    log.add('lupakan');
    given = false;
  }
}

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

class _Memberships extends MembershipNotifier {
  @override
  List<Membership> build() => const [];
  void join() => state = const [
    Membership(pbId: 'pb', memberId: 'm', type: MemberType.tetap),
  ];
}

class _Alerts extends Notifier<List<PhoneAlert>> {
  @override
  List<PhoneAlert> build() => const [];
  void set(List<PhoneAlert> v) => state = v;
}

final _alerts = NotifierProvider<_Alerts, List<PhoneAlert>>(_Alerts.new);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakePush push;
  late _FakePhone phone;
  late MemoryLocalStore store;
  late List<String> registered;
  late bool serverDown;

  setUp(() {
    push = _FakePush();
    phone = _FakePhone();
    store = MemoryLocalStore();
    registered = [];
    serverDown = false;
  });

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 5));

  ProviderContainer open({bool server = true, bool available = true}) {
    final c = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        phoneNotifierProvider.overrideWithValue(phone),
        pushServiceProvider.overrideWithValue(available ? push : null),
        membershipProvider.overrideWith(_Memberships.new),
        phoneAlertsProvider.overrideWith((ref) => ref.watch(_alerts)),
        pushRegistrarProvider.overrideWithValue(
          server
              ? (address, platform) async {
                  if (serverDown) throw Exception('server mati');
                  registered.add('$address $platform');
                }
              : null,
        ),
      ],
    );
    addTearDown(c.dispose);
    c.listen(pushRegistrationProvider, (_, _) {});
    return c;
  }

  void signIn(ProviderContainer c, [String email = 'a@contoh.id']) =>
      c.read(sessionProvider.notifier).signInEmail(name: 'A', email: email);

  test('HP didaftarkan setelah masuk, bukan sebelumnya', () async {
    final c = open();
    await settle();
    expect(registered, isEmpty);
    signIn(c);
    await settle();
    expect(registered, ['hp-1 android']);
    expect(c.read(pushRegistrationProvider), isTrue);
  });

  test('alamat yang sama tidak dikirim berulang', () async {
    push.repeats = true;
    final c = open();
    signIn(c);
    await settle();
    push.changes.add('hp-1');
    await settle();
    expect(registered, ['hp-1 android']);
  });

  test('server gagal lalu pulih: didaftarkan saat app dibuka lagi', () async {
    serverDown = true;
    final c = open();
    signIn(c);
    await settle();
    expect(c.read(pushRegistrationProvider), isFalse);
    serverDown = false;
    TestWidgetsFlutterBinding.instance
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle();
    expect(registered, ['hp-1 android']);
    expect(c.read(pushRegistrationProvider), isTrue);
  });

  test(
    'HP dari versi app lama didaftarkan ulang, juga setelah gagal',
    () async {
      // Versi lama sudah mencatat akun dan alamat HP ini.
      final old = open();
      signIn(old);
      await settle();
      old.dispose();
      registered.clear();

      serverDown = true;
      final c = open();
      signIn(c);
      await settle();
      expect(registered, isEmpty);
      // Server tetap mengirim ke pendaftaran lama.
      expect(c.read(pushRegistrationProvider), isTrue);

      serverDown = false;
      void reopen() => TestWidgetsFlutterBinding.instance
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      reopen();
      await settle();
      reopen();
      await settle();
      expect(registered, ['hp-1 android']);
    },
  );

  group('pendaftaran ke server', () {
    late List<Map<String, Object?>> calls;
    setUp(() => calls = []);

    Future<void> register(String platform, {String? errorCode}) =>
        registerPushDevice(
          (params) async {
            calls.add(params);
            if (errorCode != null && calls.length == 1) {
              throw PostgrestException(message: 'galat', code: errorCode);
            }
          },
          'hp-1',
          platform,
        );

    test('Android meminta pengingat bergambar', () async {
      await register('android');
      expect(calls, [
        {'p_fid': 'hp-1', 'p_platform': 'android', 'p_mascot': true},
      ]);
    });

    test('iPhone tetap memakai notifikasi biasa', () async {
      await register('ios');
      expect(calls.single['p_mascot'], isFalse);
    });

    test('server lama: dicoba lagi tanpa p_mascot', () async {
      await register('android', errorCode: 'PGRST202');
      expect(calls.last, {'p_fid': 'hp-1', 'p_platform': 'android'});
    });

    test('galat lain tidak ditutupi', () async {
      await expectLater(
        register('android', errorCode: '42501'),
        throwsA(isA<PostgrestException>()),
      );
      expect(calls, hasLength(1));
    });
  });

  test('alamat baru dari Firebase didaftarkan lagi', () async {
    final c = open();
    signIn(c);
    await settle();
    push.changes.add('hp-2');
    await settle();
    expect(registered.last, 'hp-2 android');
  });

  test('keluar memutus HP dari akun', () async {
    final c = open();
    signIn(c);
    await settle();
    c.read(sessionProvider.notifier).signOut();
    await settle();
    expect(push.log, ['lupakan']);
    expect(c.read(pushRegistrationProvider), isFalse);
  });

  test('keluar tanpa internet: diputus saat app dibuka lagi', () async {
    final c = open();
    signIn(c);
    await settle();
    push.offline = true;
    c.read(sessionProvider.notifier).signOut();
    await settle();
    expect(push.log, isEmpty);
    c.dispose();

    push.offline = false;
    open();
    await settle();
    expect(push.log, ['lupakan']);
  });

  test(
    'ganti akun cepat: HP berakhir di akun baru dan tidak diputus',
    () async {
      final c = open();
      signIn(c);
      await settle();
      c.read(sessionProvider.notifier).signOut();
      signIn(c, 'b@contoh.id');
      await settle();
      expect(push.log, isEmpty);
      expect(registered, hasLength(2));
      expect(c.read(pushRegistrationProvider), isTrue);
    },
  );

  test('server gagal: notifikasi buatan app tetap jadi cadangan', () async {
    serverDown = true;
    final c = open();
    signIn(c);
    await settle();
    expect(c.read(pushRegistrationProvider), isFalse);
  });

  test('mode lokal atau tanpa Firebase tidak melakukan apa pun', () async {
    for (final c in [open(server: false), open(available: false)]) {
      signIn(c);
      await settle();
      expect(c.read(pushRegistrationProvider), isFalse);
    }
    expect(registered, isEmpty);
    expect(push.log, isEmpty);
  });

  test('izin diminta sekali, setelah punya PB', () async {
    final c = open();
    signIn(c);
    await settle();
    expect(push.log, isEmpty);
    (c.read(membershipProvider.notifier) as _Memberships).join();
    await settle();
    expect(push.log, ['izin']);
  });

  group('pengingat iuran tidak muncul dua kali', () {
    const reminder = (key: 'reminder|pb|x', title: 'Pengingat', body: '');
    const paid = (key: 'paid|pb|x', title: 'Lunas', body: '');

    Future<ProviderContainer> run({required bool server}) async {
      final c = open(server: server);
      signIn(c);
      await settle();
      c.listen(phoneAlertDeliveryProvider, (_, _) {});
      c.read(_alerts.notifier).set([(key: 'lama', title: 'Lama', body: '')]);
      await settle();
      c.read(_alerts.notifier).set([reminder, paid]);
      await settle();
      return c;
    }

    test('semua kabar dari server hanya muncul sekali', () async {
      final c = await run(server: true);
      phone.sent.clear();
      c.read(_alerts.notifier).set([
        for (final kind in NoticeKind.values)
          (key: '${kind.name}|pb-2|x', title: kind.name, body: ''),
      ]);
      await settle();
      expect(
        NoticeKind.values.map((k) => k.name).toSet().difference({
          ...phone.sent,
        }),
        {
          'reminder',
          'short',
          'newOwner',
          'managerInvite',
          'managerAnswer',
          'enrolled',
          'reschedule',
          'pbClosing',
          'pbSuspended',
          'joinAccepted',
          'joinDeclined',
        },
      );
    });

    test('kabar pengurus dari server juga hanya sekali', () async {
      final c = await run(server: true);
      phone.sent.clear();
      c.read(_alerts.notifier).set([
        for (final topic in ['gabung', 'bukti', 'batal', 'iuran'])
          (key: '$topic|pb-2|x|y', title: topic, body: ''),
      ]);
      await settle();
      // Iuran yang belum lunas hanya dihitung app.
      expect(phone.sent, ['iuran']);
    });

    test('dikirim server: app hanya menampilkan yang lain', () async {
      await run(server: true);
      expect(phone.sent, ['Lunas']);
      push.open.add((topic: 'iuran|e|m', title: 'Dari server', body: ''));
      await settle();
      expect(phone.sent, ['Lunas', 'Dari server']);
    });

    test('tanpa server: app menampilkan semuanya', () async {
      await run(server: false);
      expect(phone.sent, ['Pengingat', 'Lunas']);
    });
  });
}
