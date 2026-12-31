import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/realtime_sync.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/core/data/supabase_config.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/data/manage_sync.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/join_request_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';

import 'fake_server.dart';

/// Data PB diambil dan dikirim seperlunya: yang berubah saja, dan sekali
/// kirim. HP lama dan sinyal lemah tidak sanggup mengunduh seluruh riwayat
/// tiap ada satu tanda lunas.

final _now = DateTime.now();

class _Source implements RealtimeSource {
  final controller = StreamController<RealtimeChange>.broadcast();

  /// Mengabarkan sambungannya siap, seperti server.
  late void Function() connect;

  @override
  Stream<RealtimeChange> changes({required void Function() onConnected}) {
    connect = onConnected;
    return controller.stream;
  }

  void changed(String table, Map<String, Object?> row) =>
      controller.add(RealtimeChange(table, row));
  void deleted(String table, Map<String, Object?> row) =>
      controller.add(RealtimeChange(table, row, deleted: true));
}

Future<void> _wait([int ms = 60]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

/// Sesi seperti yang dikirim server, dengan 'm-1' milik akun ini.
Map<String, Object?> _session(
  String id, {
  String pb = 'pb-1',
  int day = 3,
  String revision = 'v1',
  int going = 0,
  int? wait,
  List<String> ikut = const [],
  List<String> tunggu = const [],
  Map<String, bool> dues = const {},
}) => {
  'id': id,
  'pb_id': pb,
  'title': 'Latihan $id',
  'start_at': _now.add(Duration(days: day)).toUtc().toIso8601String(),
  'duration_minutes': 120,
  'venue': 'GOR Uji',
  'courts': 2,
  'attendance_saved': false,
  'bills_sent': false,
  'quota': null,
  'usage': <String, Object?>{},
  'matches': <Object?>[],
  'created_at': '2026-12-01T00:00:00Z',
  'revision': revision,
  'going_count': going,
  'my_wait_position': wait,
  'attendance': <Object?>[],
  'rsvps': [
    for (final m in ikut) {'member_id': m, 'status': 'ikut'},
    for (final m in tunggu) {'member_id': m, 'status': 'tunggu'},
  ],
  'dues': [
    for (final d in dues.entries)
      {
        'event_id': id,
        'member_id': d.key,
        'amount': 50000,
        'paid': d.value,
        'part_proofs': <Object?>[],
      },
  ],
};

Map<String, Object?> _mine(String pb, {String member = 'm-1'}) => {
  'id': member,
  'pb_id': pb,
  'name': 'Bryan',
  'type': 'tetap',
  'user_id': 'akun-1',
  'archived_at': null,
  'pbs': {
    'fee_per_session': 50000,
    'dues_system': null,
    'pb_private': {'payment_info': 'BCA 123'},
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeServer server;
  late _Source source;
  late List<Pb> seed;
  setUpAll(() async => seed = await const SeedPbRepository().fetchAll());
  setUp(() {
    server = FakeServer();
    source = _Source();
  });

  /// Permintaan baca ke tabel sesi: sesi yang diminta, atau 'versi' dan
  /// 'semua' kalau untuk seluruh PB.
  List<String> sessionReads() => [
    for (final u in server.reads)
      if (u.path.endsWith('/session_events'))
        switch (u.queryParameters) {
          {'id': final id} => id.replaceAll('"', ''),
          {'select': final s} when !s.contains('dues') => 'versi',
          _ => 'semua',
        },
  ];

  Future<ProviderContainer> open() async {
    await server.signIn();
    final c = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(MemoryLocalStore()),
        supabaseClientProvider.overrideWithValue(server.client),
        realtimeSourceProvider.overrideWithValue(source),
      ],
    );
    addTearDown(c.dispose);
    c
      ..listen(realtimeSyncProvider, (_, _) {})
      ..listen(manageProvider, (_, _) {})
      ..listen(membershipProvider, (_, _) {});
    await _wait(250);
    return c;
  }

  void clear() {
    server.reads.clear();
    server.calls.clear();
    server.inserted.clear();
  }

  /// Menunggu kabar dari server selesai dikerjakan.
  Future<void> news() => _wait(realtimeDebounce.inMilliseconds + 200);

  /// Daftar semua permintaan baca selain sesi, untuk memastikan tidak ada yang
  /// ikut dimuat.
  Iterable<String> otherReads() => server.reads
      .map((u) => u.pathSegments.last)
      .where((t) => t != 'session_events');

  group('PB-ku', () {
    setUp(() {
      server.tables['members'] = [_mine('pb-1')];
      server.tables['session_events'] = [
        for (var i = 0; i < 9; i++)
          _session('e-$i', day: i + 1, going: 4, ikut: ['m-1', 'm-2']),
        _session('lama', day: -9, dues: {'m-1': false, 'm-2': false}),
      ];
    });

    SessionEvent event(ProviderContainer c, String id) =>
        c.read(membershipProvider).single.eventById(id)!;

    test('jumlah yang ikut datang bersama sesinya', () async {
      server.tables['session_events']!.add(
        _session('penuh', going: 20, wait: 3, tunggu: ['m-1', 'm-9']),
      );
      final c = await open();
      expect(event(c, 'e-0').goingCount, 4);
      expect(event(c, 'penuh').waitPosition('m-1'), 3);
      expect(event(c, 'penuh').goingCount, 20);
      expect(server.calls, isNot(contains('event_going_count')));
      expect(sessionReads(), ['semua']);
    });

    test('hanya baris milik sendiri yang diminta', () async {
      final c = await open();
      expect(event(c, 'lama').dues.keys, ['m-1']);
      final read = server.reads.firstWhere(
        (u) => u.path.endsWith('/session_events'),
      );
      for (final t in ['attendance', 'rsvps', 'dues']) {
        expect(read.queryParameters['$t.member_id'], 'eq.m-1');
      }
    });

    test('server lama: jumlahnya tetap ditanyakan per sesi', () async {
      server.unknownColumns.addAll([
        'going_count',
        'my_wait_position',
        'revision',
      ]);
      server.answers['event_going_count'] = 7;
      final c = await open();
      expect(event(c, 'e-3').goingCount, 7);
      expect(server.calls.where((x) => x == 'event_going_count'), hasLength(9));
    });

    test('dibuka lagi: hanya sesi yang berubah yang diunduh', () async {
      final c = await open();
      final before = event(c, 'e-1');
      server.tables['session_events']!
        ..removeWhere((e) => e['id'] == 'e-2' || e['id'] == 'e-3')
        ..add(_session('e-2', day: 3, revision: 'v2', going: 12))
        ..add(_session('baru', day: 40, going: 1));
      clear();
      await c.read(membershipProvider.notifier).reload();
      expect(sessionReads(), ['versi', 'in.(e-2,baru)']);
      expect(event(c, 'e-2').goingCount, 12);
      expect(identical(event(c, 'e-1'), before), isTrue);
      expect(
        [for (final e in c.read(membershipProvider).single.events) e.id],
        [
          'lama',
          'e-0',
          'e-1',
          'e-2',
          'e-4',
          'e-5',
          'e-6',
          'e-7',
          'e-8',
          'baru',
        ],
      );
    });

    test('kabar satu sesi: hanya sesi itu yang dimuat', () async {
      final c = await open();
      server.tables['session_events']![4] = _session(
        'e-4',
        day: 5,
        revision: 'v2',
        going: 5,
      );
      clear();
      source.changed('rsvps', {'event_id': 'e-4', 'member_id': 'm-1'});
      await news();
      expect(event(c, 'e-4').goingCount, 5);
      expect(sessionReads(), ['in.(e-4)']);
      expect(otherReads(), isEmpty);
    });

    test('tagihan baru: nomor rekening PB ikut dibaca ulang', () async {
      final c = await open();
      server.tables['members'] = [
        {
          ..._mine('pb-1'),
          'pbs': {
            'fee_per_session': 60000,
            'dues_system': null,
            'pb_private': {'payment_info': 'BCA 999'},
          },
        },
      ];
      server.tables['session_events']!.last['revision'] = 'v2';
      clear();
      source.changed('dues', {'event_id': 'lama', 'member_id': 'm-1'});
      await news();
      expect(c.read(membershipProvider).single.paymentInfo, 'BCA 999');
      expect(c.read(membershipProvider).single.fee, 60000);
      expect(sessionReads(), ['versi', 'in.(lama)']);
    });

    group('satu transfer untuk tiga sesi', () {
      late String photo;
      setUp(() {
        final dir = Directory.systemTemp.createTempSync('bukti');
        addTearDown(() => dir.deleteSync(recursive: true));
        photo = '${dir.path}/struk.jpg';
        File(photo).writeAsBytesSync(List.filled(64, 1));
      });

      Future<bool> send(ProviderContainer c) => Future.value(
        c.read(membershipProvider.notifier).submitProof('pb-1', [
          'e-1',
          'e-2',
          'e-3',
        ], photo),
      );

      List<String> count(String call) => [
        for (final x in server.calls)
          if (x == call) x,
      ];

      test('fotonya diunggah sekali, sisanya disalin di server', () async {
        final c = await open();
        clear();
        expect(await send(c), isTrue);
        expect(server.calls.take(3), [
          'unggah berkas',
          'salin berkas',
          'salin berkas',
        ]);
        expect(count('member_submit_proof'), hasLength(3));
      });

      test('tidak bisa disalin: diunggah seperti biasa', () async {
        final c = await open();
        clear();
        server.rejected['salin berkas'] = ('404', 'tidak ada');
        expect(await send(c), isTrue);
        expect(count('unggah berkas'), hasLength(3));
        expect(count('member_submit_proof'), hasLength(3));
      });

      test('foto gagal terkirim: tidak ada iuran yang tercatat', () async {
        final c = await open();
        clear();
        server.storageFails = true;
        expect(await send(c), isFalse);
        expect(count('member_submit_proof'), isEmpty);
      });
    });

    test('sesi yang dihapus pengurus langsung hilang', () async {
      final c = await open();
      server.tables['session_events']!.removeAt(0);
      source.deleted('session_events', {'id': 'e-0'});
      await news();
      expect(c.read(membershipProvider).single.eventById('e-0'), isNull);
      expect(c.read(membershipProvider).single.events, hasLength(9));
    });

    test('kabar hapus dari PB orang lain diabaikan', () async {
      await open();
      clear();
      source
        ..deleted('dues', {'event_id': 'e-orang', 'member_id': 'm-orang'})
        ..deleted('rsvps', {'event_id': 'e-orang', 'member_id': 'm-orang'})
        ..deleted('session_events', {'id': 'e-orang'})
        ..deleted('members', {'id': 'm-orang'});
      await news();
      expect(server.reads, isEmpty);
      expect(server.calls, isEmpty);
    });

    test('menjawab ikut hanya memuat ulang sesinya', () async {
      final c = await open();
      clear();
      final sent = await c
          .read(membershipProvider.notifier)
          .setRsvp('pb-1', 'e-5', Rsvp.ikut);
      expect(sent, isTrue);
      expect(sessionReads(), ['in.(e-5)']);
      expect(otherReads(), isEmpty);
    });

    test('jawaban ditolak karena sudah bukan member: PB-nya hilang', () async {
      final c = await open();
      server
        ..rejected['member_set_rsvp'] = ('42501', 'Kamu bukan member PB ini.')
        ..tables['members'] = [];
      final sent = await c
          .read(membershipProvider.notifier)
          .setRsvp('pb-1', 'e-5', Rsvp.ikut);
      expect(sent, isFalse);
      expect(c.read(membershipProvider), isEmpty);
    });

    test('diterima di PB lain: hanya PB itu yang diunduh penuh', () async {
      final c = await open();
      server.tables['members']!.add(_mine('pb-2', member: 'm-77'));
      server.tables['session_events']!.add(_session('x-1', pb: 'pb-2'));
      clear();
      source.changed('members', {'id': 'm-77', 'pb_id': 'pb-2'});
      await news();
      expect(
        [for (final m in c.read(membershipProvider)) (m.pbId, m.events.length)],
        [('pb-1', 10), ('pb-2', 1)],
      );
      expect(sessionReads(), unorderedEquals(['versi', 'semua']));
    });

    group('kabar yang terlewat', () {
      Map<String, Object?> request(String status) => {
        'id': 'r-1',
        'pb_id': 'pb-2',
        'user_id': 'akun-1',
        'name': 'Bryan',
        'whatsapp': '6281234567890',
        'level': null,
        'status': status,
        'member_id': null,
        'created_at': '2026-12-30T00:00:00Z',
      };

      setUp(() => server.tables['join_requests'] = [request('menunggu')]);

      Future<ProviderContainer> waiting() async {
        final c = await open();
        c.listen(joinRequestsProvider, (_, _) {});
        await _wait(100);
        clear();
        return c;
      }

      test('diterima sebelum tersambung: PB-nya langsung ada', () async {
        final c = await waiting();
        server.tables['join_requests'] = [request('diterima')];
        server.tables['members']!.add(_mine('pb-2', member: 'm-77'));
        server.tables['session_events']!.add(_session('x-1', pb: 'pb-2'));
        source.connect();
        await _wait(realtimeDebounce.inMilliseconds * 2 + 200);
        expect(
          [for (final m in c.read(membershipProvider)) m.pbId],
          ['pb-1', 'pb-2'],
        );
      });

      test('tidak ada yang berubah: hanya satu permintaan ringan', () async {
        await waiting();
        source.connect();
        await _wait(realtimeDebounce.inMilliseconds * 2 + 200);
        expect(
          [for (final u in server.reads) u.pathSegments.last],
          ['join_requests'],
        );
      });

      test('data PB tadi gagal dimuat: dimuat lagi', () async {
        server.rejected['GET members'] = ('57014', 'Terlalu lama.');
        final c = await open();
        expect(c.read(membershipLoadProvider), MembershipLoad.failed);
        server.rejected.clear();
        source.connect();
        await _wait(realtimeDebounce.inMilliseconds + 300);
        expect(c.read(membershipLoadProvider), MembershipLoad.ready);
        expect(c.read(membershipProvider).single.pbId, 'pb-1');
      });
    });

    test('keluar dari PB selagi memuat: PB itu tidak muncul lagi', () async {
      final c = await open();
      final club = c.read(membershipProvider.notifier);
      server.before = (r) => _wait(50);
      final loading = club.reload(events: {'e-1'});
      await _wait(10);
      server.tables['members'] = [];
      club.forget('pb-1');
      await loading;
      expect(c.read(membershipProvider), isEmpty);
      await _wait(200);
      expect(c.read(membershipProvider), isEmpty);
    });

    test('dimuat bersamaan: yang belakangan tidak ditimpa yang lama', () async {
      final c = await open();
      final club = c.read(membershipProvider.notifier);
      server.tables['session_events']!.add(
        _session('susulan', day: 50, going: 2),
      );
      // Yang pertama lambat sampai, dan hanya soal satu sesi.
      var slow = true;
      server.before = (r) async {
        if (slow && (r.url.queryParameters['id'] ?? '').contains('e-1')) {
          slow = false;
          await _wait(120);
        }
      };
      final first = club.reload(events: {'e-1'});
      final second = club.reload();
      await Future.wait([first, second]);
      expect(event(c, 'susulan').goingCount, 2);
      expect(c.read(membershipProvider).single.events, hasLength(11));
    });
  });

  test('akun berganti selagi memuat: jawaban lama tidak masuk', () async {
    server.pb = ManageState(pb: copyPb(seed.first, id: 'pb-1'));
    server.tables['members'] = [_mine('pb-1')];
    server.tables['session_events'] = [_session('s-1')];
    final c = await open();
    expect(c.read(manageProvider).hasPb, isTrue);
    // Jawaban untuk akun pertama tertahan sampai akunnya sudah berganti.
    final gate = Completer<void>();
    server.before = (r) => gate.future;
    unawaited(c.read(manageProvider.notifier).reloadFromServer());
    unawaited(c.read(membershipProvider.notifier).reload());
    await _wait();
    c
        .read(sessionProvider.notifier)
        .signInEmail(name: 'Rina', email: 'rina@contoh.id');
    await _wait();
    expect(c.read(manageProvider).hasPb, isFalse);
    // Akun baru belum punya apa-apa di server.
    server.before = null;
    server.pb = null;
    server.tables.clear();
    gate.complete();
    await _wait(300);
    expect(c.read(manageProvider).hasPb, isFalse);
    expect(c.read(managedPbsProvider), isEmpty);
    expect(c.read(membershipProvider), isEmpty);
  });

  group('PB yang diurus', () {
    /// 60 sesi, tiap sesi 3 iuran yang belum lunas.
    Future<ProviderContainer> manager({int sessions = 60}) async {
      final pb = copyPb(seed.first, id: 'pb-1');
      server.pb = ManageState(
        pb: pb,
        members: [
          for (var i = 1; i <= 30; i++)
            Member(id: 'm-$i', name: 'Member $i', type: MemberType.tetap),
        ],
      );
      server.tables['session_events'] = [
        for (var i = 0; i < sessions; i++)
          _session(
            's-$i',
            day: i - sessions,
            dues: {'m-1': false, 'm-2': false, 'm-3': false},
          ),
      ];
      server.tables['dues'] = [];
      server.tables['attendance'] = [];
      final c = await open();
      expect(c.read(manageProvider).events, hasLength(sessions));
      clear();
      return c;
    }

    SessionEvent event(ProviderContainer c, String id) =>
        c.read(manageProvider).eventById(id)!;

    test('memuat ulang tanpa perubahan tidak mengunduh riwayatnya', () async {
      final c = await manager();
      final before = c.read(manageProvider).events;
      await c.read(manageProvider.notifier).reloadFromServer();
      expect(sessionReads(), ['versi']);
      expect(c.read(manageProvider).events, before);
    });

    test('satu tanda lunas: satu kiriman, lalu satu sesi saja', () async {
      final c = await manager();
      c.read(manageProvider.notifier).setPaid('s-7', 'm-1', true);
      await _wait();
      server.tables['session_events']![7] = _session(
        's-7',
        day: 7 - 60,
        revision: 'v2',
        dues: {'m-1': true, 'm-2': false, 'm-3': false},
      );
      source.changed('dues', {'event_id': 's-7', 'member_id': 'm-1'});
      await _wait(realtimeOwnDebounce.inMilliseconds + 200);
      expect(server.calls, ['PATCH dues']);
      expect(sessionReads(), ['in.(s-7)']);
      expect(otherReads(), ['pbs']);
      expect(event(c, 's-7').dues['m-1']!.paid, isTrue);
      expect(event(c, 's-7').revision, 'v2');
    });

    test('tarif yang diubah pengurus lain ikut terbaca', () async {
      final c = await manager();
      final pb = server.pb!.pb!;
      server.pb = server.pb!.copyWith(pb: copyPb(pb, feePerSession: 61000));
      source.changed('rsvps', {'event_id': 's-7', 'member_id': 'm-2'});
      await news();
      expect(c.read(manageProvider).pb!.feePerSession, 61000);
      expect(sessionReads(), ['in.(s-7)']);
      expect(otherReads(), ['pbs']);
    });

    test(
      'PB yang dihapus hilang walau yang dikabarkan hanya sesinya',
      () async {
        final c = await manager(sessions: 3);
        server
          ..pb = null
          ..tables['session_events'] = [];
        source.deleted('session_events', {'id': 's-1'});
        await news();
        expect(c.read(manageProvider).hasPb, isFalse);
        expect(c.read(manageLoadErrorProvider), isNull);
      },
    );

    /// PB yang diurus akun ini, dan ia juga member di dalamnya.
    Future<ProviderContainer> playingManager() async {
      server
        ..pb = ManageState(
          pb: copyPb(seed.first, id: 'pb-1'),
          members: const [
            Member(
              id: 'm-1',
              name: 'Bryan',
              type: MemberType.tetap,
              account: 'akun-1',
            ),
            Member(id: 'm-2', name: 'Citra', type: MemberType.tetap),
          ],
        )
        ..tables['session_events'] = [
          _session('s-1', going: 1, ikut: ['m-2']),
        ];
      final c = await open();
      expect(c.read(membershipProvider).single.events, hasLength(1));
      expect(c.read(manageProvider).events, hasLength(1));
      return c;
    }

    test('pengurus yang juga member: sesi baru muncul di PB-ku', () async {
      final c = await playingManager();
      // Sesinya dibuat di HP ini, jadi data pengurusnya sudah tahu.
      server.tables['session_events']!.add(_session('s-2', day: 5));
      await c.read(manageProvider.notifier).reloadFromServer();
      expect(event(c, 's-2').id, 's-2');
      source.changed('session_events', {'id': 's-2', 'pb_id': 'pb-1'});
      await news();
      expect(c.read(membershipProvider).single.eventById('s-2'), isNotNull);
    });

    test(
      'pengurus yang juga member: iuran orang lain bukan urusan PB-ku',
      () async {
        final c = await playingManager();
        final before = c.read(membershipProvider);
        clear();
        source.changed('dues', {'event_id': 's-1', 'member_id': 'm-2'});
        await news();
        expect(sessionReads(), ['in.(s-1)']);
        expect(identical(c.read(membershipProvider), before), isTrue);
      },
    );

    test(
      'kabar dari PB lain yang tidak sedang dibuka tidak memuat apa pun',
      () async {
        await manager(sessions: 3);
        source.changed('session_events', {'id': 'x-1', 'pb_id': 'pb-lain'});
        await news();
        expect(server.reads, isEmpty);
      },
    );

    test('yang ditolak server kembali seperti di server', () async {
      final c = await manager();
      server.rejected['PATCH dues'] = ('42501', 'Ditolak.');
      c.read(manageProvider.notifier).setPaid('s-7', 'm-1', true);
      expect(event(c, 's-7').dues['m-1']!.paid, isTrue);
      await _wait(200);
      expect(event(c, 's-7').dues['m-1']!.paid, isFalse);
      expect(c.read(syncStatusProvider), SyncStatus.ditolak);
      expect(sessionReads(), ['versi', 'in.(s-7)']);
    });

    test('kabar selagi kiriman tertahan tidak hilang', () async {
      final c = await manager();
      server.offline = true;
      c.read(manageProvider.notifier).setPaid('s-7', 'm-1', true);
      await _wait();
      expect(c.read(syncStatusProvider), SyncStatus.tertunda);
      // Pengurus lain memindah tempat sesi 9 selagi sinyal di sini hilang.
      server.tables['session_events']![9] = {
        ..._session('s-9', day: 9 - 60, revision: 'v2'),
        'venue': 'GOR Baru',
      };
      source.changed('session_events', {'id': 's-9', 'pb_id': 'pb-1'});
      await _wait(realtimeOwnDebounce.inMilliseconds + 200);
      server.offline = false;
      await c.read(manageProvider.notifier).pushPending();
      // Yang dikabarkan sesudahnya hanya tanda lunas tadi.
      source.changed('dues', {'event_id': 's-7', 'member_id': 'm-1'});
      await _wait(realtimeOwnDebounce.inMilliseconds + 200);
      expect(event(c, 's-9').venue, 'GOR Baru');
    });

    test('banyak sesi berubah sekaligus: sekali unduh semuanya', () async {
      final c = await manager(sessions: 150);
      server.tables['session_events'] = [
        for (final e in server.tables['session_events']!)
          {...e, 'revision': 'v2', 'venue': 'GOR Baru'},
      ];
      await c.read(manageProvider.notifier).reloadFromServer();
      expect(sessionReads(), ['versi', 'semua']);
      expect(event(c, 's-9').venue, 'GOR Baru');
    });

    test('server lama: tetap dimuat, seluruhnya', () async {
      server.unknownColumns.add('revision');
      final c = await manager(sessions: 5);
      server.tables['session_events']![2] = _session(
        's-2',
        day: -3,
        dues: {'m-1': true},
      );
      await c.read(manageProvider.notifier).reloadFromServer();
      expect(event(c, 's-2').dues['m-1']!.paid, isTrue);
    });

    test('kabar member memuat daftar member, bukan riwayat iuran', () async {
      final c = await manager();
      server.pb = server.pb!.copyWith(
        members: [
          ...server.pb!.members,
          const Member(id: 'm-31', name: 'Baru', type: MemberType.tetap),
        ],
      );
      source.changed('members', {'id': 'm-31', 'pb_id': 'pb-1'});
      await news();
      expect(c.read(manageProvider).members, hasLength(31));
      expect(sessionReads(), ['versi']);
    });

    test(
      'gagal dimuat saat dibuka: kabar berikutnya memuat semuanya',
      () async {
        server
          ..pb = ManageState(pb: copyPb(seed.first, id: 'pb-1'))
          ..tables['session_events'] = [_session('s-1'), _session('s-2')]
          // Daftar PB yang diurus dijawab galat.
          ..unknownColumns.add('role');
        final c = await open();
        expect(c.read(manageLoadErrorProvider), isNotNull);
        server.unknownColumns.clear();
        source.changed('dues', {'event_id': 's-1', 'member_id': 'm-1'});
        await news();
        expect(c.read(manageLoadErrorProvider), isNull);
        expect(c.read(manageProvider).events, hasLength(2));
      },
    );

    group('kiriman', () {
      /// Sesi baru yang belum ada catatannya, sudah sampai ke server.
      Future<String> freshSession(ProviderContainer c) async {
        final id = c
            .read(manageProvider.notifier)
            .addEvent(
              title: 'Latihan',
              start: _now.subtract(const Duration(hours: 3)),
              durationMinutes: 120,
              venue: 'GOR Uji',
            )
            .id;
        await _wait();
        clear();
        return id;
      }

      final everyone = {for (var i = 1; i <= 27; i++) 'm-$i'};

      test('kehadiran 27 orang: tiga kiriman', () async {
        final c = await manager(sessions: 3);
        final id = await freshSession(c);
        c.read(manageProvider.notifier).saveAttendance(id, everyone);
        await _wait(200);
        expect(server.calls, [
          'PATCH session_events',
          'POST attendance',
          'POST dues',
        ]);
        expect(server.tables['attendance'], hasLength(27));
        expect(server.tables['dues'], hasLength(27));
        expect(c.read(syncStatusProvider), SyncStatus.tersimpan);
      });

      test('kehadiran yang dibatalkan dihapus sekaligus', () async {
        final c = await manager(sessions: 3);
        final id = await freshSession(c);
        final n = c.read(manageProvider.notifier);
        n.saveAttendance(id, everyone);
        await _wait(200);
        clear();
        n.saveAttendance(id, {'m-1', 'm-2'});
        await _wait(200);
        expect(server.calls, ['DELETE dues', 'DELETE attendance']);
        expect(server.tables['attendance'], hasLength(2));
        expect(server.tables['dues'], hasLength(2));
      });

      test('jadwal berulang 36 minggu: satu kiriman', () async {
        final c = await manager(sessions: 3);
        c
            .read(manageProvider.notifier)
            .addEvents(
              title: 'Latihan rutin',
              starts: [
                for (var i = 1; i <= 36; i++) _now.add(Duration(days: 7 * i)),
              ],
              durationMinutes: 120,
              venue: 'GOR Uji',
            );
        await _wait(200);
        expect(server.calls, ['POST session_events']);
        expect(server.tables['session_events'], hasLength(39));
      });

      test('lebih dari satu kiriman kalau barisnya banyak sekali', () async {
        final c = await manager(sessions: 3);
        c
            .read(manageProvider.notifier)
            .addEvents(
              title: 'Latihan rutin',
              starts: [
                for (var i = 1; i <= maxBatch + 5; i++)
                  _now.add(Duration(days: i)),
              ],
              durationMinutes: 120,
              venue: 'GOR Uji',
            );
        await _wait(200);
        expect(
          [for (final (_, rows) in server.inserted) rows.length],
          [maxBatch, 5],
        );
      });

      test('mengingatkan semua orang: satu kiriman', () async {
        final c = await manager(sessions: 1);
        // Hanya yang punya akun yang diingatkan lewat app.
        server.pb = server.pb!.copyWith(
          members: [
            for (final m in server.pb!.members)
              Member(
                id: m.id,
                name: m.name,
                type: m.type,
                account: 'akun-${m.id}',
              ),
          ],
        );
        await c.read(manageProvider.notifier).reloadFromServer();
        clear();
        final sent = c.read(manageProvider.notifier).remindAll('s-0').sent;
        expect(sent, hasLength(3));
        await _wait(200);
        expect(server.calls, ['PATCH dues']);
      });

      test('satu baris yang ditolak tidak menahan yang lain', () async {
        final c = await manager(sessions: 3);
        final id = await freshSession(c);
        server.badRows['attendance'] = (row) => row['member_id'] == 'm-5';
        c.read(manageProvider.notifier).saveAttendance(id, everyone);
        await _wait(300);
        expect([
          for (final r in server.tables['attendance']!) r['member_id'],
        ], unorderedEquals(everyone.difference({'m-5'})));
        expect(server.tables['dues'], hasLength(27));
        expect(c.read(syncStatusProvider), SyncStatus.ditolak);
      });

      test('tagihan yang sudah ada di server tidak tertimpa', () async {
        final c = await manager(sessions: 3);
        final id = await freshSession(c);
        // m-2 sudah menekan Ikut dan mengirim bukti; HP ini belum tahu.
        final sentProof = {
          'event_id': id,
          'member_id': 'm-2',
          'amount': 50000,
          'paid': false,
          'proof_path': 'pb-1/$id/bukti.jpg',
        };
        server.tables['dues']!.add({...sentProof});
        c.read(manageProvider.notifier).saveAttendance(id, everyone);
        await _wait(200);
        expect(server.calls, hasLength(3));
        expect(server.tables['dues'], hasLength(27));
        expect(server.tables['dues']!.first, sentProof);
      });

      test(
        'jawaban yang sudah ada di server diganti pilihan pengurus',
        () async {
          final c = await manager(sessions: 3);
          final id = await freshSession(c);
          server.tables['rsvps'] = [
            {'event_id': id, 'member_id': 'm-2', 'status': 'tidak'},
          ];
          final n = c.read(manageProvider.notifier);
          for (final m in ['m-1', 'm-2', 'm-3']) {
            n.setRsvp(id, m, Rsvp.ikut);
          }
          await _wait(200);
          expect(server.tables['rsvps'], hasLength(3));
          expect(server.calls, contains('PATCH rsvps'));
        },
      );

      test('koneksi putus di tengah: sisanya menyusul, tidak dobel', () async {
        final c = await manager(sessions: 3);
        final id = await freshSession(c);
        server.before = (r) async {
          if (r.url.path.endsWith('/dues')) server.offline = true;
        };
        final n = c.read(manageProvider.notifier);
        n.saveAttendance(id, everyone);
        await _wait(200);
        expect(c.read(syncStatusProvider), SyncStatus.tertunda);
        expect(server.tables['attendance'], hasLength(27));
        expect(server.tables['dues'], isEmpty);
        server
          ..before = null
          ..offline = false;
        clear();
        expect(await n.saved(), isTrue);
        expect(server.calls, ['POST dues']);
        expect(server.tables['dues'], hasLength(27));
      });
    });

    test('daftar tunggu dikirim satu per satu supaya urutannya tetap', () {
      SyncOp rsvp(String member, String status) => SyncOp(
        'rsvps',
        SyncKind.insert,
        {'event_id': 'e', 'member_id': member},
        {'event_id': 'e', 'member_id': member, 'status': status},
      );
      final queue = [
        rsvp('a', 'ikut'),
        rsvp('b', 'ikut'),
        rsvp('c', 'tunggu'),
        rsvp('d', 'tunggu'),
      ];
      expect(nextBatch(queue), hasLength(2));
      expect(nextBatch(queue.sublist(2)), hasLength(1));
    });

    test('yang digabung hanya perubahan yang sejenis dan berurutan', () {
      SyncOp due(String event, String member, Map<String, Object?> values) =>
          SyncOp('dues', SyncKind.update, {
            'event_id': event,
            'member_id': member,
          }, values);
      const paid = {'paid': true, 'paid_at': '2026-12-26T00:00:00Z'};
      int size(List<SyncOp> queue) => nextBatch(queue).length;
      expect(size([due('e', 'a', paid), due('e', 'b', paid)]), 2);
      expect(size([due('e', 'a', paid), due('f', 'a', paid)]), 2);
      // Sesi dan orangnya sama-sama berbeda: tidak bisa satu saringan.
      expect(size([due('e', 'a', paid), due('f', 'b', paid)]), 1);
      expect(
        size([due('e', 'a', paid), due('e', 'b', paid), due('f', 'a', paid)]),
        2,
      );
      expect(
        size([
          due('e', 'a', paid),
          due('e', 'b', {'paid': false}),
        ]),
        1,
      );
      // Baris yang sama dua kali harus tetap berurutan.
      expect(size([due('e', 'a', paid), due('e', 'a', paid)]), 1);
      SyncOp row(String table, String id, Map<String, Object?> values) =>
          SyncOp(table, SyncKind.insert, {'id': id}, {'id': id, ...values});
      expect(size([row('members', 'a', {}), row('members', 'b', {})]), 2);
      expect(
        size([
          row('members', 'a', {}),
          row('members', 'b', {'photo_url': null}),
        ]),
        1,
      );
      expect(size([row('pbs', 'a', {}), row('pbs', 'b', {})]), 1);
      expect(size([row('members', 'a', {}), due('e', 'a', paid)]), 1);
    });
  });
}
