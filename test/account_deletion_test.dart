import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/core/data/supabase_config.dart';
import 'package:yukbadmin/features/account/data/account_deletion.dart';
import 'package:yukbadmin/features/account/state/account_deletion.dart';
import 'package:yukbadmin/features/auth/state/auth_providers.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/competition/data/competition_models.dart';
import 'package:yukbadmin/features/competition/state/competition_providers.dart';
import 'package:yukbadmin/features/manage/data/ask_server.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/join_request_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';

import 'fake_server.dart';

const _bryan = 'bryan@contoh.id';
const _sari = 'sari@contoh.id';
const _dimas = 'dimas@contoh.id';
const _password = 'latihan-123';

final _now = DateTime(2026, 12, 25, 10);

Future<Pb> _pb(String name) async => copyPb(
  (await const SeedPbRepository().fetchAll()).first,
  id: 'pb-milikku',
  name: name,
  paymentInfo: 'BCA 1234567890 a.n. Bryan',
);

Future<void> _wait([int ms = 150]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  late MemoryLocalStore store;

  setUp(() => store = MemoryLocalStore());

  ProviderContainer open([FakeServer? server]) {
    final c = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        nowProvider.overrideWithValue(() => _now),
        if (server != null)
          supabaseClientProvider.overrideWithValue(server.client),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  group('tanpa server', () {
    /// PB milik Bryan. Sari member tetap, Dimas insidental, Andi tanpa akun.
    Future<ProviderContainer> bryansPb() async {
      final c = open();
      for (final (name, email) in [('Sari Dewi', _sari), ('Dimas', _dimas)]) {
        c
            .read(accountsProvider.notifier)
            .register(name: name, email: email, password: _password);
      }
      c.read(sessionProvider.notifier).signInDemo();
      c.read(manageProvider.notifier)
        ..registerPb(await _pb('PB Smash'))
        ..acceptJoin(
          account: _dimas,
          name: 'Dimas',
          whatsapp: '6281200000001',
          level: null,
          type: MemberType.insidental,
        )
        ..acceptJoin(
          account: _sari,
          name: 'Sari Dewi',
          whatsapp: '6281200000002',
          level: null,
          type: MemberType.tetap,
        )
        ..acceptJoin(
          account: _bryan,
          name: 'Bryan Carlie',
          whatsapp: '6281200000009',
          level: null,
          type: MemberType.tetap,
        )
        ..addMember(name: 'Andi', type: MemberType.tetap);
      return c;
    }

    AccountDeletion service(ProviderContainer c) =>
        c.read(accountDeletionProvider);

    void signIn(ProviderContainer c, String email) => c
        .read(accountsProvider.notifier)
        .signIn(email: email, password: _password);

    test('member tetap didahulukan, yang tanpa akun tidak ikut', () async {
      final c = await bryansPb();
      final pb = (await service(c).plan()).pbs.single;
      expect(pb.name, 'PB Smash');
      expect(pb.members, 4);
      expect(pb.successors.map((s) => s.name), ['Sari Dewi', 'Dimas']);
      expect(pb.closes, isFalse);
    });

    test('pengurus undangan mendahului member tetap', () async {
      final c = await bryansPb();
      final dimas = c
          .read(manageProvider)
          .members
          .firstWhere((m) => m.account == _dimas);
      c.read(manageProvider.notifier).recordInvite(dimas);
      final people = await service(c).successors(c.read(manageProvider).pb!.id);
      expect(people.map((s) => (s.name, s.role)), [
        ('Dimas', SuccessorRole.pengurus),
        ('Sari Dewi', SuccessorRole.tetap),
      ]);
    });

    test('hapus akun: PB pindah utuh ke pemilik baru', () async {
      final c = await bryansPb();
      final before = c.read(manageProvider);

      await service(c).delete();
      expect(c.read(sessionProvider), isNull);

      signIn(c, _sari);
      final after = c.read(manageProvider);
      expect(after.pb!.name, 'PB Smash');
      expect(
        after.members.map((m) => m.name),
        before.members.map((m) => m.name),
      );
      expect(
        after.events.map((e) => (e.id, e.start)),
        before.events.map((e) => (e.id, e.start)),
      );
      // Kontak dan rekening pemilik lama tidak ikut.
      expect(after.pb!.manager.whatsapp, isEmpty);
      expect(after.pb!.paymentInfo, isNull);
      final mine = c.read(myPbsProvider).single;
      expect((mine.owner, mine.newOwner), (true, true));
    });

    test('pilihan sendiri menggantikan urutan', () async {
      final c = await bryansPb();
      final id = c.read(manageProvider).pb!.id;
      await service(c).delete(successors: {id: _dimas});
      signIn(c, _sari);
      expect(c.read(manageProvider).hasPb, isFalse);
      signIn(c, _dimas);
      expect(c.read(manageProvider).pb!.name, 'PB Smash');
    });

    test('akun yang dihapus tidak bisa masuk dan mulai kosong lagi', () async {
      final c = await bryansPb();
      signIn(c, _sari);
      c.read(savedProvider.notifier).toggle('pb-smash-surabaya');
      expect(c.read(savedProvider), isNotEmpty);

      await service(c).delete();
      final accounts = c.read(accountsProvider.notifier);
      expect(
        accounts.signIn(email: _sari, password: _password),
        AuthError.notRegistered,
      );
      accounts.register(name: 'Sari', email: _sari, password: _password);
      expect(c.read(savedProvider), isEmpty);
    });

    test('tidak ada penerus: hanya PB itu yang hilang', () async {
      final c = open();
      c
          .read(accountsProvider.notifier)
          .register(name: 'Sari Dewi', email: _sari, password: _password);
      c.read(manageProvider.notifier).registerPb(await _pb('PB Sari'));
      c.read(sessionProvider.notifier).signInDemo();
      c.read(manageProvider.notifier)
        ..registerPb(await _pb('PB Sepi'))
        ..addMember(name: 'Andi', type: MemberType.tetap);
      expect((await service(c).plan()).pbs.single.closes, isTrue);

      await service(c).delete();
      signIn(c, _sari);
      expect(c.read(myPbsProvider).map((p) => p.name), ['PB Sari']);
    });

    test('lomba dan permintaan gabung orang lain tidak ikut hilang', () async {
      final c = await bryansPb();
      final repository = c.read(competitionRepositoryProvider);
      final seed = await repository.fetchAll();
      for (final by in [_bryan, _sari]) {
        await repository.save(
          competitionFromJson({
            ...competitionToJson(seed.first),
            'id': '',
            'createdBy': by,
            'title': 'Lomba $by',
          }),
        );
      }
      final requests = c.read(joinRequestRepositoryProvider);
      await requests.create(
        pbId: 'pb-smash-surabaya',
        name: 'Bryan',
        whatsapp: '081200000009',
      );

      await service(c).delete();
      final left = await c.read(competitionRepositoryProvider).fetchAll();
      expect(left.map((x) => x.title), contains('Lomba $_sari'));
      expect(left.map((x) => x.title), isNot(contains('Lomba $_bryan')));
      expect(left, hasLength(seed.length + 1));
      expect(await c.read(joinRequestRepositoryProvider).fetch(), isEmpty);
    });

    test('serahkan PB: PB lain yang diurus tetap terbuka', () async {
      final c = await bryansPb();
      final first = c.read(manageProvider).pb!.id;
      c.read(manageProvider.notifier).registerPb(await _pb('PB Kedua'));
      final second = c.read(manageProvider).pb!.id;
      await c.read(manageProvider.notifier).switchPb(first);

      await service(c).transfer(first, _sari);
      expect(c.read(sessionProvider)?.email, _bryan);
      expect(c.read(manageProvider).pb!.id, second);
      expect(c.read(myPbsProvider).map((p) => p.name), ['PB Kedua']);

      signIn(c, _sari);
      expect(c.read(myPbsProvider).map((p) => p.name), ['PB Smash']);
    });

    test('penerima yang sudah punya PB: keduanya ada', () async {
      final c = await bryansPb();
      final id = c.read(manageProvider).pb!.id;
      signIn(c, _sari);
      c.read(manageProvider.notifier).registerPb(await _pb('PB Sari'));
      c.read(sessionProvider.notifier).signInDemo();

      await service(c).transfer(id, _sari);
      signIn(c, _sari);
      expect(c.read(manageProvider).pb!.name, 'PB Sari');
      expect(c.read(myPbsProvider).map((p) => p.name).toSet(), {
        'PB Sari',
        'PB Smash',
      });
      final received = c
          .read(myPbsProvider)
          .firstWhere((p) => p.name == 'PB Smash')
          .id;
      expect(await c.read(manageProvider.notifier).switchPb(received), isNull);
      expect(c.read(manageProvider).members, hasLength(4));
    });
  });

  group('dengan server', () {
    late FakeServer server;
    setUp(() => server = FakeServer());

    /// PB dengan satu member berakun, sudah termuat dari server.
    Future<ProviderContainer> signedIn({bool withPb = true}) async {
      if (withPb) {
        server.pb = ManageState(
          pb: await _pb('PB Smash'),
          members: const [
            Member(
              id: 'm-1',
              name: 'Sari Dewi',
              type: MemberType.tetap,
              account: 'akun-2',
            ),
          ],
        );
      }
      await server.signIn();
      final c = open(server);
      c.listen(manageProvider, (_, _) {});
      await _wait();
      server.calls.clear();
      return c;
    }

    test('rencana dibaca lengkap, tanggalnya waktu setempat', () async {
      server.answers['account_deletion_plan'] = {
        'last_admin': true,
        'pbs': [
          {
            'id': 'pb-1',
            'name': 'PB Smash',
            'members': 24,
            'plan_until': '2027-01-03T12:00:00+00:00',
            'successors': [
              {
                'id': 'akun-2',
                'name': 'Sari Dewi',
                'photo_url': 'https://contoh.id/sari.jpg',
                'role': 'pengurus',
                'since': '2025-02-01T12:00:00+00:00',
              },
            ],
          },
          {
            'id': 'pb-2',
            'name': 'PB Sepi',
            'members': 0,
            'plan_until': null,
            'successors': <Object>[],
          },
        ],
      };
      final c = await signedIn(withPb: false);
      final plan = await c.read(accountDeletionProvider).plan();
      expect(plan.lastAdmin, isTrue);
      final [first, second] = plan.pbs;
      expect((first.members, first.closes), (24, false));
      expect(first.plusUntil!.isUtc, isFalse);
      expect(first.plusUntil!.year, 2027);
      final heir = first.successors.single;
      expect(heir.role, SuccessorRole.pengurus);
      expect(heir.photoPath, 'https://contoh.id/sari.jpg');
      expect(heir.since!.year, 2025);
      expect(second.closes, isTrue);
    });

    test('urutannya: kirim sisa, hapus, bersihkan berkas, keluar', () async {
      final c = await signedIn();
      server.answers['deleted_files_left'] = [
        {'bucket_id': 'profil-media', 'name': 'akun-1/foto.jpg'},
        {'bucket_id': 'bukti-transfer', 'name': 'pb/akun-1/a.jpg'},
        {'bucket_id': 'profil-media', 'name': 'akun-1/lama.jpg'},
      ];
      for (final base in CacheKeys.perAccount) {
        final key = accountKey(base, _bryan);
        if (store.read(key) == null) await store.write(key, '"sisa"');
      }
      // Ditulis ke HP dengan jeda, dan belum sempat tertulis.
      c
          .read(manageProvider.notifier)
          .addMember(name: 'Baru', type: MemberType.tetap);

      await c
          .read(accountDeletionProvider)
          .delete(successors: {'pb-milikku': 'akun-2'}, closing: {'pb-sepi'});

      final order = [
        for (final call in server.calls)
          if (!call.startsWith('PATCH')) call,
      ];
      expect(order.first, startsWith('POST'), reason: '$order');
      expect(order.sublist(order.indexOf('delete_my_account')), [
        'delete_my_account',
        'deleted_files_left',
        'berkas profil-media [akun-1/foto.jpg, akun-1/lama.jpg]',
        'berkas bukti-transfer [pb/akun-1/a.jpg]',
        'keluar',
      ]);
      expect(server.bodies['delete_my_account'], {
        'p_successors': {'pb-milikku': 'akun-2'},
        'p_closing': ['pb-sepi'],
      });
      expect(c.read(sessionProvider), isNull);
      expect(c.read(manageProvider).hasPb, isFalse);

      await _wait(manageSaveDelay.inMilliseconds + 200);
      for (final base in CacheKeys.perAccount) {
        expect(store.read(accountKey(base, _bryan)), isNull, reason: base);
      }
    });

    test('perubahan PB belum terkirim: akunnya belum dihapus', () async {
      final c = await signedIn();
      server.offline = true;
      c
          .read(manageProvider.notifier)
          .addMember(name: 'Tertahan', type: MemberType.tetap);
      await expectLater(
        c.read(accountDeletionProvider).delete(),
        throwsA(
          isA<RequestFailure>().having(
            (e) => e.message,
            'message',
            contains('belum terkirim'),
          ),
        ),
      );
      server.offline = false;
      expect(server.calls, isNot(contains('delete_my_account')));
      expect(c.read(sessionProvider), isNotNull);
      expect(c.read(manageProvider).hasPb, isTrue);
    });

    test(
      'ditolak server: pesannya diteruskan, tidak ada yang hilang',
      () async {
        final c = await signedIn();
        final before = store.read(accountKey(CacheKeys.managedPbs, _bryan));
        final service = c.read(accountDeletionProvider);
        Future<String> message(Future<void> Function() run) async {
          try {
            await run();
          } on RequestFailure catch (e) {
            return e.message;
          }
          return 'tidak ditolak';
        }

        server.rejected['delete_my_account'] = ('P0002', 'Pilih orang lain.');
        expect(await message(service.delete), 'Pilih orang lain.');
        server.rejected['delete_my_account'] = ('PGRST202', 'no function');
        expect(
          await message(service.delete),
          contains('belum aktif di server'),
        );
        server.rejected['delete_my_account'] = ('XX000', 'internal error');
        expect(await message(service.delete), contains('Server sedang'));

        expect(server.calls, isNot(contains('keluar')));
        expect(c.read(sessionProvider), isNotNull);
        expect(store.read(accountKey(CacheKeys.managedPbs, _bryan)), before);
      },
    );

    test('berkas gagal dibersihkan: akunnya tetap terhapus', () async {
      final c = await signedIn(withPb: false);
      server
        ..storageFails = true
        ..answers['deleted_files_left'] = [
          {'bucket_id': 'profil-media', 'name': 'akun-1/foto.jpg'},
        ];
      await c.read(accountDeletionProvider).delete();
      expect(server.calls.last, 'keluar');
      expect(c.read(sessionProvider), isNull);
    });

    test('serahkan PB: PB-nya dilepas dari HP ini', () async {
      final c = await signedIn();
      expect(c.read(myPbsProvider), hasLength(1));
      server.answers['transfer_pb'] = null;
      final moved = c
          .read(accountDeletionProvider)
          .transfer('pb-milikku', 'akun-2');
      server.pb = null;
      await moved;
      await _wait();
      expect(server.bodies['transfer_pb'], {
        'p_pb': 'pb-milikku',
        'p_to': 'akun-2',
      });
      expect(c.read(manageProvider).hasPb, isFalse);
      expect(c.read(myPbsProvider), isEmpty);
      expect(c.read(sessionProvider), isNotNull);
      // Melepas PB di HP tidak boleh terbaca sebagai menghapus isinya.
      expect(server.calls.where((x) => x.startsWith('DELETE')), isEmpty);
    });

    test('PB diserahkan dari HP lain: hilang juga di sini', () async {
      final c = await signedIn();
      server.pb = null;
      await c.read(manageProvider.notifier).reloadFromServer();
      expect(c.read(manageProvider).hasPb, isFalse);
      expect(c.read(myPbsProvider), isEmpty);
      expect(server.calls.where((x) => x.startsWith('DELETE')), isEmpty);
    });

    test('PB yang belum pernah sampai ke server tidak dibuang', () async {
      final c = await signedIn(withPb: false);
      c.read(manageProvider.notifier).registerPb(await _pb('PB Baru'));
      await _wait();
      await c.read(manageProvider.notifier).reloadFromServer();
      expect(c.read(manageProvider).pb!.name, 'PB Baru');
    });

    test('pemilik baru dikenali dari nomornya yang masih kosong', () async {
      final c = await signedIn();
      expect(c.read(myPbsProvider).single.newOwner, isFalse);
      server.pb = server.pb!.copyWith(
        pb: copyPb(
          server.pb!.pb!,
          manager: const PbManager(name: 'Pengurus baru', whatsapp: ''),
        ),
      );
      await c.read(manageProvider.notifier).reloadFromServer();
      expect(c.read(myPbsProvider).single.newOwner, isTrue);

      // Begitu nomornya diisi, tandanya hilang tanpa menunggu server.
      final manage = c.read(manageProvider.notifier);
      manage.updatePb(
        copyPb(
          c.read(manageProvider).pb!,
          manager: const PbManager(name: 'Sari', whatsapp: '6281200000002'),
        ),
      );
      expect(c.read(myPbsProvider).single.newOwner, isFalse);
    });

    test('email yang sama didaftarkan lagi: data akun lama dibuang', () async {
      final first = await signedIn(withPb: false);
      first.read(savedProvider.notifier).toggle('pb-smash-surabaya');
      expect(first.read(savedProvider), isNotEmpty);
      first.dispose();

      // Akun yang sama: tetap ada.
      final again = open(server);
      expect(again.read(savedProvider), isNotEmpty);
      again.dispose();

      // Akun baru dengan email itu, misalnya setelah dihapus dari dashboard.
      final other = FakeServer(userId: 'akun-baru');
      await other.signIn();
      expect(open(other).read(savedProvider), isEmpty);
    });
  });

  test('semua data per akun ikut dibuang', () {
    final used = <String>{};
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final text = file.readAsStringSync();
      for (final m in RegExp(
        r'accountCacheKey\(\s*ref,\s*([^,)]+?),?\s*\)',
      ).allMatches(text)) {
        used.add(m[1]!);
      }
    }
    expect(used.length, greaterThan(15));
    final listed = RegExp(r'static const perAccount = \[([^\]]*)\]').firstMatch(
      File('lib/core/data/local_store.dart').readAsStringSync(),
    )![1]!;
    for (final key in used) {
      if (key == 'String base') continue;
      expect(key, startsWith('CacheKeys.'));
      expect(
        listed,
        matches('\\b${key.substring('CacheKeys.'.length)}\\b'),
        reason: '$key tidak ikut dibuang saat akunnya dihapus',
      );
    }
  });

  test('catatan sebelum keluar dari PB', () {
    SessionEvent event(String id, DateTime start, {Due? due, Rsvp? rsvp}) =>
        SessionEvent(
          id: id,
          title: 'Latihan rutin',
          start: start,
          durationMinutes: 120,
          venue: 'GOR',
          dues: {'saya': ?due},
          rsvps: {'saya': ?rsvp},
        );
    List<LeavingNote> notes(List<SessionEvent> events) => leavingNotes(
      Membership(
        pbId: 'pb',
        memberId: 'saya',
        type: MemberType.tetap,
        events: events,
      ),
      _now,
    );
    final past = DateTime(2026, 12, 20, 19);
    expect(notes([]), isEmpty);
    expect(
      notes([
        event('a', past, due: const Due(amount: 50000)),
        event('b', past, due: const Due(amount: 50000, received: 20000)),
      ]),
      [(text: 'Iuran Rp80.000 belum dibayar', money: true)],
    );
    expect(
      notes([
        event(
          'c',
          past,
          due: Due(
            amount: 50000,
            proof: PaymentProof(path: 'x.jpg', sentAt: past),
          ),
        ),
      ]).single,
      (text: 'Bukti transfer Rp50.000 belum dicek', money: true),
    );
    expect(
      notes([
        event(
          'd',
          past,
          due: Due(
            amount: 50000,
            paid: true,
            refund: Refund(status: RefundStatus.perlu, cancelledAt: past),
          ),
        ),
      ]).single,
      (text: 'Pengembalian Rp50.000 belum selesai', money: true),
    );
    expect(
      notes([
        event('e', DateTime(2026, 12, 27, 19), rsvp: Rsvp.ikut),
        event('f', DateTime(2026, 12, 30, 19), rsvp: Rsvp.tidak),
        event('g', past, rsvp: Rsvp.ikut),
      ]),
      [(text: 'Batal ikut 1 sesi', money: false)],
    );
  });
}
