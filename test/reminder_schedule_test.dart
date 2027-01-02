import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yukbadmin/app/realtime_sync.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/core/data/supabase_config.dart';
import 'package:yukbadmin/core/notifications/app_icon.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/manage/data/manage_codec.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/data/manage_sync.dart';
import 'package:yukbadmin/features/manage/pages/reminder_sheet.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Pengingat lewat app hanya untuk PB Plus.
final _pb = Pb(
  id: 'pb-uji',
  name: 'PB Uji',
  venue: 'GOR Uji',
  district: 'Gubeng',
  area: 'Surabaya Timur',
  memberCount: 0,
  quota: 30,
  minLevel: Level.d,
  maxLevel: Level.b,
  memberTypes: const {MemberType.tetap, MemberType.insidental},
  feePerSession: 30000,
  plusUntil: DateTime(2028),
  sessions: const [],
  about: '',
  rules: const [],
  manager: const PbManager(name: 'Bryan Carlie', whatsapp: '6281234567890'),
  openForNewMembers: true,
  artSeed: 0,
);

class _Session extends SessionNotifier {
  @override
  SessionUser? build() =>
      const SessionUser(name: 'Pengurus', email: 'pengurus@contoh.id');
}

class _Realtime implements RealtimeSource {
  final events = StreamController<RealtimeChange>.broadcast();

  @override
  Stream<RealtimeChange> changes({required void Function() onConnected}) =>
      events.stream;
}

/// Server tiruan: memberi [data] saat dimuat dan mencatat perubahan iuran.
class _Server {
  late ManageState data;
  var putus = false;
  String? tolak;
  final dues = <Map<String, Object?>>[];

  late final client = SupabaseClient(
    'https://contoh.supabase.co',
    'kunci',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient((r) async {
      if (putus) throw http.ClientException('putus');
      final table = r.url.path.split('/').last;
      if (r.method == 'GET') {
        return http.Response(jsonEncode(_rows(r, table)), 200, request: r);
      }
      if (tolak != null) {
        return http.Response(
          jsonEncode({'code': tolak, 'message': 'ditolak'}),
          400,
          request: r,
        );
      }
      if (table == 'dues') {
        dues.add((jsonDecode(r.body) as Map).cast<String, Object?>());
      }
      return http.Response('[]', 200, request: r);
    }),
  );

  Object _rows(http.Request r, String table) {
    final rows = manageRows(data);
    List<Map<String, Object?>> of(String t) => rows[t]!.values.toList();
    return switch (table) {
      'pbs' when r.headers['Accept']?.contains('object') ?? false => {
        ...of('pbs').single,
        'member_count': data.members.length,
        'plan_until': data.pb!.plusUntil?.toUtc().toIso8601String(),
        'pb_sessions': <Object>[],
        'pb_private': {'payment_info': null},
      },
      'pb_managers' when r.url.query.contains('user_id') => [
        {
          'pb_id': data.pb!.id,
          'role': 'pemilik',
          'pbs': {'name': data.pb!.name},
        },
      ],
      'members' => [
        for (final m in data.members)
          {...rows['members']![m.id]!, 'user_id': m.account},
      ],
      'session_events' => [
        for (final e in of('session_events'))
          {
            ...e,
            'attendance': <Object>[],
            'rsvps': <Object>[],
            'dues': [
              for (final d in of('dues'))
                if (d['event_id'] == e['id']) d,
            ],
          },
      ],
      _ => <Object>[],
    };
  }
}

void main() {
  var now = DateTime(2026, 12, 23, 15, 42);
  late _Server server;
  late _Realtime realtime;
  late MemoryLocalStore store;

  Member member(String id, String name, {bool account = true}) => Member(
    id: id,
    name: name,
    type: MemberType.tetap,
    account: account ? 'akun-$id' : null,
  );

  SessionEvent event(Map<String, Due> dues) => SessionEvent(
    id: 'e',
    title: 'Latihan rutin',
    start: DateTime(2026, 12, 22, 19),
    durationMinutes: 120,
    venue: 'GOR Uji',
    attendanceSaved: true,
    attendees: dues.keys.toSet(),
    dues: dues,
  );

  const unpaid = Due(amount: 30000);

  setUp(() {
    now = DateTime(2026, 12, 23, 15, 42);
    server = _Server();
    server.data = ManageState(
      pb: _pb,
      members: [
        member('a', 'Andi Pratama'),
        member('b', 'Budi Santoso'),
        member('c', 'Cici Lestari', account: false),
      ],
      events: [
        event({'a': unpaid, 'b': unpaid, 'c': unpaid}),
      ],
    );
    realtime = _Realtime();
    store = MemoryLocalStore();
  });

  Due dueOf(ProviderContainer c, String id) =>
      c.read(manageProvider).eventById('e')!.dues[id]!;

  group('data jadwal', () {
    final at = DateTime(2026, 12, 24, 15, 45);
    final planned = unpaid.withReminder(at, 3);

    test('tersimpan di cache, dan cache lama tetap terbaca', () {
      final state = server.data.copyWith(
        events: [
          event({'a': planned, 'b': unpaid}),
        ],
      );
      final json = jsonDecode(
        jsonEncode(manageStateToJson(state)),
      ) as Map<String, Object?>;
      final dues = manageStateFromJson(json).events.single.dues;
      expect(dues['a']!.remindNextAt, at);
      expect(dues['a']!.remindEveryDays, 3);
      // Yang tidak diatur tidak punya kuncinya, sama seperti cache lama.
      expect(dues['b']!.remindNextAt, isNull);
      expect(dues['b']!.remindEveryDays, isNull);
    });

    test('dibaca dari server, juga yang belum punya kolomnya', () {
      final row = {'amount': 30000, 'paid': false};
      expect(dueFromRow(row).remindNextAt, isNull);
      final due = dueFromRow({
        ...row,
        'remind_next_at': '2026-12-24T08:45:00+00:00',
        'remind_every_days': 7,
      });
      expect(due.remindNextAt!.toUtc(), DateTime.utc(2026, 12, 24, 8, 45));
      expect(due.remindEveryDays, 7);
    });

    test('lunas, batal, dikembalikan, atau Rp0: jadwal kosong', () {
      final done = [
        planned.copyWith(paid: true),
        planned.copyWith(cancelledAt: now),
        planned.copyWith(
          refund: Refund(status: RefundStatus.perlu, cancelledAt: now),
        ),
        planned.copyWith(amount: 0),
      ];
      for (final due in done) {
        expect(due.remindNextAt, isNull);
        expect(due.remindEveryDays, isNull);
        expect(due.withReminder(at, 1).remindNextAt, isNull);
      }
    });

    test('bukti yang sedang dicek tidak menghapus jadwal', () {
      final due = planned.copyWith(
        proof: PaymentProof(path: '/b.jpg', sentAt: now),
      );
      expect(due.awaitingCheck, isTrue);
      expect(due.remindNextAt, at);
    });

    test('tulisan jadwal', () {
      String? label(DateTime? at, [int? days]) =>
          autoReminderLabel(unpaid.withReminder(at, days), now);
      expect(label(null), isNull);
      expect(label(at, 1), 'Otomatis besok 15.45, tiap hari');
      expect(
        label(DateTime(2026, 12, 23, 18)),
        'Otomatis hari ini 18.00, sekali',
      );
      expect(
        label(DateTime(2026, 12, 30, 9), 7),
        'Otomatis Rabu, 30 Des 09.00, tiap minggu',
      );
      expect(label(at, 3), endsWith('tiap 3 hari'));
      expect(label(now, 1), 'Otomatis sebentar lagi');
    });

    test('lewat 30 hari: yang berulang tertulis tiap minggu', () {
      String? label(int daysAgo, int? every) => autoReminderLabel(
        unpaid.withReminder(at, every),
        now,
        ended: now.subtract(Duration(days: daysAgo)),
      );
      expect(label(29, 1), endsWith('tiap hari'));
      expect(label(30, 1), endsWith('tiap minggu'));
      expect(label(30, 3), endsWith('tiap minggu'));
      expect(label(30, 7), endsWith('tiap minggu'));
      expect(label(30, null), endsWith('sekali'));
    });

    test('batas 30 hari sama dengan server dan ikon beku', () {
      final sql = File(
        'supabase/migrations/20261223120000_kalimat_pengingat.sql',
      ).readAsStringSync();
      expect(sql, contains("interval '$weeklyReminderAfterDays days'"));
      expect(sql, contains('v_n < $weeklyReminderAfterDays then'));
      expect(AppMood.beku.fromDay, weeklyReminderAfterDays);
    });

    test('bawaan: besok di jam yang sama, kelipatan 5 menit', () {
      expect(defaultReminderTime(now), at);
      expect(
        defaultReminderTime(DateTime(2026, 12, 31, 23, 58)),
        DateTime(2027, 1, 2),
      );
    });
  });

  group('dengan server', () {
    Future<ProviderContainer> buka() async {
      await server.client.auth.setInitialSession(
        jsonEncode({
          'access_token': 'token-uji',
          'token_type': 'bearer',
          'user': {
            'id': 'uji',
            'aud': 'authenticated',
            'app_metadata': <String, Object>{},
            'user_metadata': <String, Object>{},
            'created_at': '2026-01-01T00:00:00Z',
          },
        }),
      );
      final c = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          supabaseClientProvider.overrideWithValue(server.client),
          sessionProvider.overrideWith(_Session.new),
          realtimeSourceProvider.overrideWithValue(realtime),
          nowProvider.overrideWithValue(() => now),
        ],
      );
      addTearDown(c.dispose);
      c.listen(manageProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(c.read(manageLoadErrorProvider), isNull);
      expect(c.read(manageProvider).pb, isNotNull);
      return c;
    }

    void gantiDue(String id, Due due) => server.data = server.data.copyWith(
      events: [
        event({...server.data.events.single.dues, id: due}),
      ],
    );

    test('yang digeser server terbaca saat realtime, dan tidak dikirim balik '
        'oleh "Batalkan"', () async {
      final first = DateTime(2026, 12, 23, 15, 45);
      gantiDue('a', unpaid.withReminder(first, 1));
      final c = await buka();
      c.listen(realtimeSyncProvider, (_, _) {});
      final old = dueOf(c, 'a');
      expect(old.remindNextAt, first);

      // Server mengirim pengingatnya sendiri lalu memajukan jadwal.
      final sent = first.add(const Duration(minutes: 1));
      final next = first.add(const Duration(days: 1));
      gantiDue('a', unpaid.copyWith(remindedAt: sent).withReminder(next, 1));
      realtime.events.add(const RealtimeChange('dues', {}));
      await Future<void>.delayed(
        realtimeDebounce + const Duration(milliseconds: 200),
      );
      expect(dueOf(c, 'a').remindNextAt, next);
      expect(dueOf(c, 'a').remindedAt, sent);
      expect(server.dues, isEmpty, reason: 'data server tidak dikirim balik');

      final n = c.read(manageProvider.notifier);
      n.setAmount('e', 'a', 25000);
      expect(await n.saved(), isTrue);
      expect(server.dues.single, {'amount': 25000});
      server.dues.clear();

      // Salinan lama tidak memundurkan waktu pengingat terakhir.
      n.setDue('e', 'a', old.copyWith(amount: 25000));
      expect(dueOf(c, 'a').remindedAt, sent);
      await n.saved();
      expect([
        for (final d in server.dues) ...d.keys,
      ], isNot(contains('reminded_at')));
    });

    test(
      'kolomnya belum ada di server: belum tersimpan, antrean lanjut',
      () async {
        final c = await buka();
        final n = c.read(manageProvider.notifier);
        server.tolak = 'PGRST204';
        n.setReminder('e', ['a'], at: DateTime(2026, 12, 24, 9), everyDays: 1);
        expect(await n.saved(), isFalse);
        expect(c.read(syncStatusProvider), SyncStatus.ditolak);
        server.tolak = null;
        await Future<void>.delayed(const Duration(milliseconds: 150));
        // Layar kembali ke data server.
        expect(dueOf(c, 'a').remindNextAt, isNull);
        n.markCash('e', 'a');
        expect(await n.saved(), isTrue);
        expect(server.dues.single['paid'], isTrue);
      },
    );
  });

  group('lembar pengingat', () {
    Future<ProviderContainer> start(
      WidgetTester tester, {
      bool small = false,
      bool withServer = true,
      ManageState? data,
    }) async {
      tester.view.physicalSize = small
          ? const Size(320, 640)
          : const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = small ? 1.3 : 1;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      writeCached(
        store,
        '${CacheKeys.manage}:pengurus@contoh.id',
        manageStateToJson(data ?? server.data),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mapTilesEnabledProvider.overrideWithValue(false),
            localStoreProvider.overrideWithValue(store),
            if (withServer)
              supabaseClientProvider.overrideWithValue(server.client),
            realtimeSourceProvider.overrideWithValue(null),
            sessionProvider.overrideWith(_Session.new),
            nowProvider.overrideWithValue(() => now),
          ],
          child: const YukBadminApp(),
        ),
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
      await tester.pumpAndSettle();
      c.read(routerProvider).go('/sesi/e/iuran');
      await tester.pumpAndSettle();
      return c;
    }

    Future<void> tap(WidgetTester tester, Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      // ensureVisible hanya melipat kepala halaman, isinya digeser sendiri.
      for (var i = 0; i < 8 && f.hitTestable().evaluate().isEmpty; i++) {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -160));
        await tester.pumpAndSettle();
      }
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    final auto = find.text('Pengingat otomatis');
    final save = find.widgetWithText(FilledButton, 'Simpan');

    for (final small in [false, true]) {
      testWidgets('kirim, lalu atur otomatis dari baris yang sama '
          '(${small ? 'layar kecil teks besar' : 'layar biasa'})', (
        tester,
      ) async {
        final c = await start(tester, small: small);
        await tap(tester, find.byTooltip('Ingatkan Andi Pratama'));
        expect(find.text('Ingatkan Andi'), findsOneWidget);
        expect(find.text('Berhenti sendiri begitu lunas.'), findsOneWidget);
        expect(find.text('Tanggal'), findsNothing);
        expect(save, findsNothing);
        await tap(tester, find.text('Kirim sekarang'));
        expect(find.text('Pengingat dikirim ke Andi'), findsOneWidget);
        expect(server.dues.single.keys, ['reminded_at']);
        // Dibayar sebelum main, dan mainnya kemarin.
        expect(
          find.text('Telat\u00A01\u00A0hari · diingatkan baru saja'),
          findsOneWidget,
        );

        // Selama jeda barisnya tetap bisa ditekan.
        await tap(tester, find.byTooltip('Atur pengingat Andi Pratama'));
        final locked = find.widgetWithText(
          FilledButton,
          'Bisa dikirim lagi besok 15.42',
        );
        expect(tester.widget<FilledButton>(locked).onPressed, isNull);
        await tap(tester, auto);
        expect(find.text('Besok'), findsOneWidget);
        expect(find.text('15.45'), findsOneWidget);
        await tap(tester, find.text('Tiap 3 hari'));
        server.dues.clear();
        await tap(tester, save);
        expect(find.text('Pengingat otomatis tersimpan'), findsOneWidget);
        expect(server.dues.single, {
          'remind_next_at': DateTime(
            2026,
            12,
            24,
            15,
            45,
          ).toUtc().toIso8601String(),
          'remind_every_days': 3,
        });
        expect(find.text('Otomatis besok 15.45, tiap 3 hari'), findsOneWidget);

        // Sakelar dimatikan lalu disimpan: jadwalnya dihapus.
        await tap(tester, find.byTooltip('Atur pengingat Andi Pratama'));
        await tap(tester, auto);
        await tap(tester, save);
        expect(find.text('Pengingat otomatis dimatikan'), findsOneWidget);
        expect(dueOf(c, 'a').remindNextAt, isNull);
        expect(find.textContaining('Otomatis besok'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('pesan singkat muncul di atas bilah tombol', (tester) async {
      await start(tester);
      await tap(tester, find.byTooltip('Ingatkan Andi Pratama'));
      await tap(tester, find.text('Kirim sekarang'));
      final message = find.descendant(
        of: find.byType(SnackBar),
        matching: find.byType(Material),
      );
      final bar = find.widgetWithText(FilledButton, 'Ingatkan semua (3)');
      expect(
        tester.getBottomLeft(message.first).dy,
        lessThan(tester.getTopLeft(bar).dy),
      );
      // Tombolnya tetap bisa ditekan selama pesannya tampil.
      await tester.tap(bar);
      await tester.pumpAndSettle();
      expect(find.text('Ingatkan semua'), findsOneWidget);
    });

    testWidgets('waktu yang sudah lewat ditolak', (tester) async {
      await start(tester);
      await tap(tester, find.byTooltip('Ingatkan Andi Pratama'));
      await tap(tester, auto);
      now = DateTime(2026, 12, 24, 16);
      await tap(tester, save);
      expect(find.textContaining('Waktunya sudah lewat'), findsOneWidget);
      expect(server.dues, isEmpty);
      expect(find.textContaining('tersimpan'), findsNothing);
      // Mengubah pilihan menghapus pesannya.
      await tap(tester, find.text('Sekali'));
      expect(find.textContaining('Waktunya sudah lewat'), findsNothing);
    });

    testWidgets('gagal terkirim: tidak dibilang tersimpan', (tester) async {
      await start(tester);
      server.putus = true;
      await tap(tester, find.byTooltip('Ingatkan Andi Pratama'));
      await tap(tester, auto);
      await tap(tester, save);
      expect(
        find.textContaining('Pengingat otomatis belum tersimpan. Periksa'),
        findsOneWidget,
      );
      expect(find.text('Pengingat otomatis tersimpan'), findsNothing);
      await tap(tester, find.text('Kirim sekarang'));
      expect(
        find.textContaining('Pengingat belum terkirim. Periksa'),
        findsOneWidget,
      );
      expect(find.textContaining('Pengingat dikirim'), findsNothing);
      // Percobaan ulangnya dibuang bersama layarnya.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(syncRetryDelay);
    });

    testWidgets('ditolak server: dibilang ditolak, bukan soal koneksi', (
      tester,
    ) async {
      await start(tester);
      server.tolak = 'PGRST204';
      await tap(tester, find.byTooltip('Ingatkan Andi Pratama'));
      await tap(tester, auto);
      await tap(tester, save);
      expect(
        find.textContaining('belum tersimpan karena ditolak server'),
        findsOneWidget,
      );
    });

    testWidgets('Ingatkan semua: jeda dilewati, jadwal disamakan', (
      tester,
    ) async {
      final later = DateTime(2026, 12, 25, 9);
      final data = server.data.copyWith(
        events: [
          event({
            'a': unpaid
                .copyWith(remindedAt: now.subtract(const Duration(hours: 2)))
                .withReminder(later, 7),
            'b': unpaid,
            'c': unpaid,
          }),
        ],
      );
      final c = await start(tester, data: data);
      await tap(tester, find.text('Ingatkan semua (3)'));
      expect(find.text('Kirim sekarang (1)'), findsOneWidget);
      expect(
        find.text('1 orang baru diingatkan, jadi dilewati.'),
        findsOneWidget,
      );
      expect(find.text('1 orang belum punya akun'), findsOneWidget);
      expect(find.textContaining('Untuk 2 orang'), findsOneWidget);
      expect(find.textContaining('akan menyamakan semuanya'), findsOneWidget);
      await tap(tester, save);
      expect(find.text('Pengingat otomatis tersimpan'), findsOneWidget);
      for (final id in ['a', 'b']) {
        expect(dueOf(c, id).remindNextAt, later);
        expect(dueOf(c, id).remindEveryDays, 7);
      }
      expect(dueOf(c, 'c').remindNextAt, isNull);

      await tap(tester, find.text('Ingatkan semua (3)'));
      expect(find.textContaining('Jadwal tiap orang'), findsNothing);
      await tap(tester, find.text('Kirim sekarang (1)'));
      expect(find.text('1 pengingat terkirim'), findsOneWidget);
      expect(dueOf(c, 'b').remindedAt, now);

      // Semua dalam jeda: tombol bawah tetap bisa ditekan.
      await tap(tester, find.text('Ingatkan semua (3)'));
      expect(find.text('Bisa dikirim lagi besok 13.42'), findsOneWidget);
    });

    testWidgets('jadwal di lembar yang terbuka mengikuti server', (
      tester,
    ) async {
      final c = await start(tester);
      final n = c.read(manageProvider.notifier);
      n.setReminder('e', ['a'], at: DateTime(2026, 12, 23, 18), everyDays: 1);
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Atur pengingat Andi Pratama'));
      expect(find.text('Hari ini'), findsOneWidget);
      n.setReminder('e', ['a'], at: DateTime(2026, 12, 24, 18), everyDays: 1);
      await tester.pumpAndSettle();
      expect(find.text('Besok'), findsOneWidget);
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      n.markCash('e', 'a');
      await tester.pumpAndSettle();
      expect(find.text('Tidak perlu diingatkan'), findsOneWidget);
    });

    testWidgets('tanpa server tidak ada pengingat otomatis', (tester) async {
      await start(tester, withServer: false);
      await tap(tester, find.byTooltip('Ingatkan Andi Pratama'));
      expect(find.text('Kirim sekarang'), findsOneWidget);
      expect(find.byType(YbSwitchTile), findsNothing);
    });
  });
}
