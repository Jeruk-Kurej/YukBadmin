import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/notifications/app_icon.dart';
import 'package:yukbadmin/features/account/state/app_icon_sync.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart'
    show nowProvider;
import 'package:yukbadmin/features/pb/data/pb_models.dart' show MemberType;
import 'package:yukbadmin/features/pb/state/providers.dart';

final _now = DateTime(2026, 12, 23, 12);

/// Sesi 2 jam yang selesai [daysAgo] hari lalu. PB-nya dibayar sebelum main,
/// jadi batas bayarnya hari sesi itu.
SessionEvent _event(double daysAgo, Due? due) {
  final end = _now.subtract(Duration(minutes: (daysAgo * 24 * 60).round()));
  return SessionEvent(
    id: 'e$daysAgo',
    title: 'Latihan',
    start: end.subtract(const Duration(hours: 2)),
    durationMinutes: 120,
    venue: 'GOR',
    dues: {'m': ?due, 'orang-lain': const Due(amount: 30000)},
  );
}

/// Tanggal [daysAgo] hari lalu, pukul 00.00.
DateTime _day(int daysAgo) => DateTime(2026, 12, 23 - daysAgo);

Membership _pb(String id, List<SessionEvent> events) => Membership(
  pbId: id,
  memberId: 'm',
  type: MemberType.tetap,
  events: events,
  // Ikon yang ikut mengingatkan hanya untuk PB Plus.
  plusUntil: DateTime(2028),
);

class _FakeIcon implements AppIcon {
  final log = <Object?>[];
  @override
  Future<void> setAccount(String? account) async => log.add('akun $account');
  @override
  Future<void> setUnpaidSince(DateTime? since) async => log.add(since);
}

/// Seperti mode Supabase: isi awal dari cache, lalu data dari server datang.
class _Memberships extends MembershipNotifier {
  _Memberships(this.cached);
  final List<Membership> cached;
  @override
  List<Membership> build() =>
      ref.watch(sessionProvider) == null ? const [] : [...cached];
  void fromServer(List<Membership> list) => state = list;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const unpaid = Due(amount: 30000);

  group('tahap ekspresi', () {
    test('mengikuti jumlah hari penuh', () {
      AppMood after(Duration d) => AppMood.of(_now.subtract(d), _now);
      expect(AppMood.of(null, _now), AppMood.normal);
      for (final (hours, mood) in [
        (-5, AppMood.normal),
        (0, AppMood.normal),
        (23, AppMood.normal),
        (24, AppMood.mohon),
        (71, AppMood.mohon),
        (72, AppMood.curiga),
        (167, AppMood.curiga),
        (168, AppMood.marah),
        (335, AppMood.marah),
        (336, AppMood.retak),
        (719, AppMood.retak),
        (720, AppMood.beku),
        (5000, AppMood.beku),
      ]) {
        expect(after(Duration(hours: hours)), mood, reason: '$hours jam');
      }
    });

    test('Android memakai aturan yang sama, dengan ikon dan gambarnya', () {
      const root = 'android/app/src/main';
      final kotlin = File('$root/kotlin/com/oheb/yukbadmin/Mood.kt')
          .readAsStringSync();
      final moods = [
        for (final m in RegExp(
          r'([A-Z]+)\((\d+), "(\w+)", "(\w+)"\)',
        ).allMatches(kotlin))
          (m[1]!.toLowerCase(), int.parse(m[2]!), m[3]!, m[4]!),
      ];
      expect(
        [for (final m in moods) (m.$1, m.$2)],
        [for (final m in AppMood.values) (m.name, m.fromDay)],
      );
      final manifest = File('$root/AndroidManifest.xml').readAsStringSync();
      for (final (name, _, alias, picture) in moods) {
        expect(picture, 'notif_$name');
        final block = RegExp(
          '<activity-alias\\s+android:name="\\.$alias"[^>]*>',
        ).firstMatch(manifest)?[0];
        expect(block, contains('android:targetActivity=".AppActivity"'));
        expect(block, contains('android:enabled="${name == 'normal'}"'));
        expect(
          block,
          contains(
            name == 'normal'
                ? '@mipmap/ic_launcher"'
                : '@mipmap/ic_mood_$name"',
          ),
        );
      }
    });
  });

  group('batas bayar terlama yang sudah lewat', () {
    test('dicari di semua PB', () {
      expect(
        oldestMissedDeadline([
          _pb('a', [_event(2, unpaid)]),
          _pb('b', [_event(9, unpaid), _event(4, unpaid)]),
        ], _now),
        _day(9),
      );
    });

    test('tiap PB memakai aturannya sendiri', () {
      Membership after(int payDays) => Membership(
        pbId: 'b',
        memberId: 'm',
        type: MemberType.tetap,
        plusUntil: DateTime(2028),
        events: [_event(9, unpaid)],
        duesSystem: DuesSystem(
          timing: DuesTiming.setelahTetap,
          payDays: payDays,
        ),
      );
      expect(oldestMissedDeadline([after(3)], _now), _day(6));
      expect(
        oldestMissedDeadline([
          after(7),
          _pb('a', [_event(1, unpaid)]),
        ], _now),
        _day(2),
      );
    });

    test('yang tidak perlu dibayar sendiri dilewati', () {
      final sent = _now.subtract(const Duration(days: 1));
      expect(
        oldestMissedDeadline([
          _pb('a', [
            _event(20, null),
            _event(19, const Due(amount: 30000, paid: true)),
            _event(18, const Due(amount: 0)),
            _event(17, Due(amount: 30000, cancelledAt: sent)),
            _event(
              16,
              Due(
                amount: 30000,
                proof: PaymentProof(path: 'x', sentAt: sent),
              ),
            ),
            // Sesinya besok.
            _event(-1, unpaid),
          ]),
        ], _now),
        isNull,
      );
    });

    test('sesi yang baru mulai: ikonnya baru berubah besok', () {
      final since = oldestMissedDeadline([
        _pb('a', [_event(-1 / 24, unpaid)]),
      ], _now);
      expect(since, _day(0));
      expect(AppMood.of(since, _now), AppMood.normal);
      expect(AppMood.of(since, DateTime(2026, 12, 24)), AppMood.mohon);
    });

    test('bukti yang ditolak kembali perlu dibayar', () {
      final due = Due(
        amount: 30000,
        proof: PaymentProof(
          path: 'x',
          sentAt: _now,
          status: ProofStatus.ditolak,
        ),
      );
      expect(
        oldestMissedDeadline([
          _pb('a', [_event(5, due)]),
        ], _now),
        _day(5),
      );
    });
  });

  group('kabar ke HP', () {
    late _FakeIcon icon;
    late _Memberships club;

    Future<void> settle() => Future<void>.delayed(Duration.zero);

    ProviderContainer open({List<Membership> cached = const []}) {
      icon = _FakeIcon();
      club = _Memberships(cached);
      final c = ProviderContainer(
        overrides: [
          nowProvider.overrideWithValue(() => _now),
          appIconProvider.overrideWithValue(icon),
          membershipProvider.overrideWith(() => club),
        ],
      );
      addTearDown(c.dispose);
      c.listen(appIconSyncProvider, (_, _) {});
      return c;
    }

    void signIn(ProviderContainer c, String email) =>
        c.read(sessionProvider.notifier).signInEmail(name: 'A', email: email);

    test('data yang belum termuat tidak dianggap tanpa tagihan', () async {
      final c = open();
      signIn(c, 'a@contoh.id');
      await settle();
      expect(icon.log, ['akun null', 'akun a@contoh.id']);
      club.fromServer([
        _pb('a', [_event(3, unpaid)]),
      ]);
      await settle();
      expect(icon.log.last, _day(3));
    });

    test('isi cache tidak dikirim sebelum server menjawab', () async {
      final c = open(
        cached: [
          _pb('a', [_event(3, const Due(amount: 30000, paid: true))]),
        ],
      );
      signIn(c, 'a@contoh.id');
      await settle();
      expect(icon.log.last, 'akun a@contoh.id');
    });

    test(
      'server menjawab tanpa PB atau sudah lunas: tidak ada tagihan',
      () async {
        final c = open();
        signIn(c, 'a@contoh.id');
        await settle();
        club.fromServer([]);
        await settle();
        expect(icon.log.last, isNull);
      },
    );

    test('hasil yang sama tetap dikirim ulang', () async {
      final c = open();
      signIn(c, 'a@contoh.id');
      await settle();
      for (var i = 0; i < 2; i++) {
        club.fromServer([
          _pb('a', [_event(3, unpaid)]),
        ]);
        await settle();
      }
      expect(icon.log.skip(2), [_day(3), _day(3)]);
    });

    test('keluar dan ganti akun', () async {
      final c = open(
        cached: [
          _pb('a', [_event(8, unpaid)]),
        ],
      );
      signIn(c, 'a@contoh.id');
      await settle();
      signIn(c, 'b@contoh.id');
      await settle();
      c.read(sessionProvider.notifier).signOut();
      await settle();
      expect(icon.log, [
        'akun null',
        'akun a@contoh.id',
        'akun b@contoh.id',
        'akun null',
      ]);
    });
  });

  group('jalur ke Android', () {
    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(phoneChannel, null);
    });

    test('mengirim akun dan waktu dalam milidetik', () async {
      final calls = <(String, Object?)>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(phoneChannel, (call) async {
            calls.add((call.method, call.arguments));
            return null;
          });
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final icon = AndroidAppIcon.create()!;
      await icon.setAccount('a@contoh.id');
      await icon.setUnpaidSince(_now);
      await icon.setUnpaidSince(null);
      expect(calls, [
        ('account', 'a@contoh.id'),
        ('unpaid', _now.millisecondsSinceEpoch),
        ('unpaid', null),
      ]);
    });

    test('Android tidak menjawab: tidak galat', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await AndroidAppIcon.create()!.setUnpaidSince(_now);
    });

    test('iPhone tidak melakukan apa pun', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(AndroidAppIcon.create(), isNull);
    });
  });
}
