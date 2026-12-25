import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/core/data/supabase_config.dart';
import 'package:yukbadmin/features/account/data/account_deletion.dart';
import 'package:yukbadmin/features/account/state/account_deletion.dart';
import 'package:yukbadmin/features/auth/state/auth_providers.dart';
import 'package:yukbadmin/features/manage/data/ask_server.dart';
import 'package:yukbadmin/features/manage/data/manage_codec.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/data/manage_sync.dart';
import 'package:yukbadmin/features/manage/data/manager_invite.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/manage/state/manager_invites.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';

import 'fake_server.dart';

const _sari = 'sari@contoh.id';
const _dimas = 'dimas@contoh.id';
const _password = 'latihan-123';

final _today = DateTime(2026, 12, 25, 10);

Future<Pb> _pb(String name) async => copyPb(
  (await const SeedPbRepository().fetchAll()).first,
  id: 'pb-milikku',
  name: name,
  manager: const PbManager(name: 'Pak Hendra', whatsapp: '6281200000009'),
);

/// Memuat baru selesai kalau disuruh.
class _SlowInvites implements ManagerInvites {
  final waiting = <Completer<ManagerNews>>[];
  final news = ManagerNews(
    invites: [(pbId: 'pb-a', pbName: 'PB A', from: '', at: _today)],
  );

  @override
  Future<ManagerNews> fetch() {
    waiting.add(Completer());
    return waiting.last.future;
  }

  @override
  Future<String?> answer(String pbId, {required bool accept}) async => null;

  @override
  Future<String?> invite(String pbId, String memberId) async => null;

  @override
  Future<void> leave(String pbId) async {}
}

Future<void> _wait([int ms = 20]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  late MemoryLocalStore store;
  late DateTime now;

  setUp(() {
    store = MemoryLocalStore();
    now = _today;
  });

  ProviderContainer open([FakeServer? server]) {
    final c = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        nowProvider.overrideWithValue(() => now),
        if (server != null)
          supabaseClientProvider.overrideWithValue(server.client),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  ManagerNews news(ProviderContainer c) => c.read(managerNewsProvider);
  ManagerNewsNotifier desk(ProviderContainer c) =>
      c.read(managerNewsProvider.notifier);
  Member member(ProviderContainer c, String name) =>
      c.read(manageProvider).members.firstWhere((m) => m.name == name);
  List<(String, CoManagerStatus, bool)> managers(ProviderContainer c) => [
    for (final m in c.read(manageProvider).coManagers)
      (m.name, m.status, m.declined),
  ];

  /// Pesan penolakan dari [run].
  Future<String> refusal(Future<Object?> Function() run) async {
    try {
      await run();
    } on RequestFailure catch (error) {
      return error.message;
    }
    return 'tidak ditolak';
  }

  group('tanpa server', () {
    /// Masuk ke akun lain di HP yang sama. Null: akun contoh, pemilik PB-nya.
    Future<void> signIn(ProviderContainer c, [String? email]) async {
      email == null
          ? c.read(sessionProvider.notifier).signInDemo()
          : c
                .read(accountsProvider.notifier)
                .signIn(email: email, password: _password);
      news(c);
      await _wait();
    }

    /// PB milik Bryan dengan Sari dan Dimas sebagai member berakun.
    Future<ProviderContainer> bryansPb() async {
      final c = open()..listen(managerNewsProvider, (_, _) {});
      for (final (name, email) in [('Sari Dewi', _sari), ('Dimas', _dimas)]) {
        c
            .read(accountsProvider.notifier)
            .register(name: name, email: email, password: _password);
      }
      await signIn(c);
      final manage = c.read(manageProvider.notifier)
        ..registerPb(await _pb('PB Smash'));
      for (final (name, email) in [('Sari Dewi', _sari), ('Dimas', _dimas)]) {
        manage.acceptJoin(
          account: email,
          name: name,
          whatsapp: '62812000000${email.length}',
          level: null,
          type: MemberType.tetap,
        );
      }
      return c;
    }

    test('undangan sampai ke orangnya, bukan ke yang lain', () async {
      final c = await bryansPb();
      await desk(c).invite(member(c, 'Sari Dewi'));
      final sent = c.read(manageProvider).coManagers.single;
      expect(
        (sent.name, sent.account, sent.status, sent.invitedAt),
        ('Sari Dewi', _sari, CoManagerStatus.diundang, now),
      );
      expect(news(c).invites, isEmpty);

      await signIn(c, _dimas);
      expect(news(c).invites, isEmpty);
      await signIn(c, _sari);
      expect(news(c).invites, [
        (pbId: 'pb-milikku', pbName: 'PB Smash', from: 'Pak Hendra', at: now),
      ]);
    });

    test('mengundang dua kali tetap satu undangan', () async {
      final c = await bryansPb();
      await desk(c).invite(member(c, 'Sari Dewi'));
      await desk(c).invite(member(c, 'Sari Dewi'));
      expect(c.read(manageProvider).coManagers, hasLength(1));
    });

    test('diterima: PB-nya ikut terbuka, pemiliknya mendapat kabar', () async {
      final c = await bryansPb();
      await desk(c).invite(member(c, 'Sari Dewi'));
      await signIn(c, _sari);
      now = now.add(const Duration(hours: 2));
      final id = await desk(c).answer('pb-milikku', accept: true);

      expect(news(c).invites, isEmpty);
      final mine = c.read(myPbsProvider).single;
      expect((mine.id, mine.name, mine.owner), (id, 'PB Smash', false));
      expect(c.read(manageProvider).members, hasLength(2));

      await signIn(c);
      expect(managers(c), [('Sari Dewi', CoManagerStatus.aktif, false)]);
      expect(news(c).answers, [
        (
          pbId: 'pb-milikku',
          pbName: 'PB Smash',
          name: 'Sari Dewi',
          accepted: true,
          at: now,
        ),
      ]);
    });

    test('ditolak: pemiliknya tahu, lalu bisa mengajak lagi', () async {
      final c = await bryansPb();
      await desk(c).invite(member(c, 'Sari Dewi'));
      await signIn(c, _sari);
      expect(await desk(c).answer('pb-milikku', accept: false), isNull);
      expect(news(c).invites, isEmpty);
      expect(c.read(manageProvider).hasPb, isFalse);
      expect(
        await refusal(() => desk(c).answer('pb-milikku', accept: true)),
        'Undangan ini sudah tidak berlaku.',
      );

      await signIn(c);
      expect(managers(c), [('Sari Dewi', CoManagerStatus.diundang, true)]);
      expect(news(c).answers.single.accepted, isFalse);

      await desk(c).invite(member(c, 'Sari Dewi'));
      expect(managers(c), [('Sari Dewi', CoManagerStatus.diundang, false)]);
      await signIn(c, _sari);
      expect(news(c).invites, hasLength(1));
    });

    test('mengajak orang lain: yang menolak hilang dari daftar', () async {
      final c = await bryansPb();
      await desk(c).invite(member(c, 'Sari Dewi'));
      await signIn(c, _sari);
      await desk(c).answer('pb-milikku', accept: false);
      await signIn(c);
      await desk(c).invite(member(c, 'Dimas'));
      expect(managers(c), [('Dimas', CoManagerStatus.diundang, false)]);
    });

    test('jawaban lewat seminggu bukan kabar lagi', () async {
      final c = await bryansPb();
      await desk(c).invite(member(c, 'Sari Dewi'));
      await signIn(c, _sari);
      await desk(c).answer('pb-milikku', accept: true);
      now = now.add(const Duration(days: 8));
      await signIn(c);
      expect(news(c).answers, isEmpty);
      expect(managers(c), hasLength(1));
    });

    test('dibatalkan pemiliknya: undangannya hilang', () async {
      final c = await bryansPb();
      await desk(c).invite(member(c, 'Sari Dewi'));
      c
          .read(manageProvider.notifier)
          .removeCoManager(c.read(manageProvider).coManagers.single.id);
      await signIn(c, _sari);
      expect(news(c).invites, isEmpty);
    });

    test('member dikeluarkan: undangannya ikut hilang', () async {
      final c = await bryansPb();
      final manage = c.read(manageProvider.notifier);
      await desk(c).invite(member(c, 'Sari Dewi'));
      await desk(c).invite(member(c, 'Dimas'));
      await signIn(c, _dimas);
      await desk(c).answer('pb-milikku', accept: true);
      await signIn(c);
      manage
        ..removeMember(member(c, 'Sari Dewi').id)
        ..removeMember(member(c, 'Dimas').id);
      // Yang sudah jadi pengurus tetap pengurus.
      expect(managers(c), [('Dimas', CoManagerStatus.aktif, false)]);
    });

    test('sudah punya PB sendiri: keduanya bisa dibuka', () async {
      final c = await bryansPb();
      await desk(c).invite(member(c, 'Sari Dewi'));
      await signIn(c, _sari);
      c.read(manageProvider.notifier).registerPb(await _pb('PB Sari'));
      final id = await desk(c).answer('pb-milikku', accept: true);
      expect(c.read(manageProvider).pb!.name, 'PB Sari');
      expect(
        {for (final p in c.read(myPbsProvider)) p.name: p.owner},
        {'PB Sari': true, 'PB Smash': false},
      );
      expect(await c.read(manageProvider.notifier).switchPb(id!), isNull);
      expect(c.read(manageProvider).pb!.name, 'PB Smash');
    });

    test('berhenti: PB-nya dilepas dari dua sisi', () async {
      final c = await bryansPb();
      await desk(c).invite(member(c, 'Sari Dewi'));
      await signIn(c, _sari);
      final id = await desk(c).answer('pb-milikku', accept: true);
      await desk(c).leave(id!);
      expect(c.read(myPbsProvider), isEmpty);
      expect(c.read(manageProvider).hasPb, isFalse);
      await signIn(c);
      expect(managers(c), isEmpty);
      expect(c.read(manageProvider).members, hasLength(2));
    });

    test('salinan PB di pengurus lain tidak ikut mengundang', () async {
      final c = await bryansPb();
      await desk(c).invite(member(c, 'Dimas'));
      await desk(c).invite(member(c, 'Sari Dewi'));
      await signIn(c, _sari);
      await desk(c).answer('pb-milikku', accept: true);
      await signIn(c, _dimas);
      expect(news(c).invites, hasLength(1));
    });

    test('PB diserahkan ke pengurusnya: tetap satu PB', () async {
      final c = await bryansPb();
      await desk(c).invite(member(c, 'Sari Dewi'));
      await signIn(c, _sari);
      c.read(manageProvider.notifier).registerPb(await _pb('PB Sari'));
      await desk(c).answer('pb-milikku', accept: true);
      await signIn(c);
      await c.read(accountDeletionProvider).transfer('pb-milikku', _sari);
      await signIn(c, _sari);
      expect(
        {for (final p in c.read(myPbsProvider)) p.name: p.owner},
        {'PB Sari': true, 'PB Smash': true},
      );
      expect(c.read(myPbsProvider), hasLength(2));
    });

    test('pengurus yang bukan member lagi tetap bisa meneruskan PB', () async {
      final c = await bryansPb();
      await desk(c).invite(member(c, 'Dimas'));
      await signIn(c, _dimas);
      await desk(c).answer('pb-milikku', accept: true);
      await signIn(c);
      c.read(manageProvider.notifier).removeMember(member(c, 'Dimas').id);
      final service = c.read(accountDeletionProvider);
      final heirs = await service.successors('pb-milikku');
      expect(heirs.map((s) => s.name), ['Dimas', 'Sari Dewi']);
      await service.transfer('pb-milikku', _dimas);
      await signIn(c, _dimas);
      expect(c.read(myPbsProvider).single.owner, isTrue);
    });

    test('akunnya dihapus: pemilik tidak melihatnya lagi', () async {
      final c = await bryansPb();
      await desk(c).invite(member(c, 'Sari Dewi'));
      await desk(c).invite(member(c, 'Dimas'));
      await signIn(c, _sari);
      await desk(c).answer('pb-milikku', accept: true);
      await c.read(accountDeletionProvider).delete();
      await signIn(c, _dimas);
      await c.read(accountDeletionProvider).delete();
      await signIn(c);
      expect(managers(c), isEmpty);
      expect(
        [for (final m in c.read(manageProvider).members) (m.name, m.account)],
        [('Sari Dewi', null), ('Dimas', null)],
      );
    });

    test('calon pemilik: yang menolak kembali jadi member biasa', () async {
      final c = await bryansPb();
      Future<List<(String, SuccessorRole)>> heirs() async => [
        for (final s
            in await c.read(accountDeletionProvider).successors('pb-milikku'))
          (s.name, s.role),
      ];
      // Tanpa nomor WhatsApp pun undangannya dikenali dari akunnya.
      c.read(manageProvider.notifier)
        ..removeMember(member(c, 'Dimas').id)
        ..acceptJoin(
          account: _dimas,
          name: 'Dimas',
          whatsapp: null,
          level: null,
          type: MemberType.insidental,
        );
      await desk(c).invite(member(c, 'Dimas'));
      expect(await heirs(), [
        ('Dimas', SuccessorRole.pengurus),
        ('Sari Dewi', SuccessorRole.tetap),
      ]);
      await signIn(c, _dimas);
      await desk(c).answer('pb-milikku', accept: false);
      await signIn(c);
      expect(await heirs(), [
        ('Sari Dewi', SuccessorRole.tetap),
        ('Dimas', SuccessorRole.insidental),
      ]);
    });
  });

  test('kabar yang datang terlambat tidak menimpa jawaban', () async {
    final service = _SlowInvites();
    final c = ProviderContainer(
      overrides: [managerInvitesProvider.overrideWithValue(service)],
    );
    addTearDown(c.dispose);
    c.read(sessionProvider.notifier).signInDemo();
    c.listen(managerNewsProvider, (_, _) {});
    await _wait();
    service.waiting.removeAt(0).complete(service.news);
    await _wait();
    expect(news(c).invites, hasLength(1));

    // Mulai memuat, lalu dijawab sebelum hasilnya datang.
    final late = desk(c).refresh();
    await desk(c).answer('pb-a', accept: false);
    service.waiting.removeAt(0).complete(service.news);
    await late;
    expect(news(c).invites, isEmpty);
  });

  test('tersimpan lengkap di HP, dan catatan lama tetap terbaca', () {
    final full = CoManager(
      id: 'p-1',
      name: 'Sari Dewi',
      whatsapp: '6281200000002',
      account: _sari,
      invitedAt: DateTime(2026, 12, 20, 8),
      answeredAt: DateTime(2026, 12, 21, 9),
    );
    final json = manageStateToJson(ManageState(coManagers: [full]));
    CoManager restored(Object? json) =>
        manageStateFromJson(jsonDecode(jsonEncode(json))).coManagers.single;
    final again = restored(json);
    expect(
      (again.account, again.invitedAt, again.answeredAt, again.declined),
      (_sari, full.invitedAt, full.answeredAt, true),
    );

    (json['coManagers']! as List).cast<Map<String, Object?>>().single
      ..remove('account')
      ..remove('invitedAt')
      ..remove('answeredAt');
    final old = restored(json);
    expect((old.account, old.declined, old.name), (null, false, 'Sari Dewi'));
  });

  group('dengan server', () {
    late FakeServer server;
    setUp(() => server = FakeServer());

    Map<String, Object?> row(
      String pbId, {
      String user = 'akun-1',
      String owner = 'akun-9',
      String role = 'pengurus',
      String status = 'diundang',
      String name = 'Bryan Carlie',
      DateTime? answered,
      String whatsapp = '6281200000009',
    }) => {
      'id': 'undangan-$pbId-$user',
      'pb_id': pbId,
      'user_id': user,
      'role': role,
      'status': status,
      'name': name,
      'whatsapp': null,
      'created_at': DateTime(2026, 12, 24, 19).toUtc().toIso8601String(),
      'answered_at': answered?.toUtc().toIso8601String(),
      'pbs': {
        'name': 'PB $pbId',
        'owner_id': owner,
        'manager_name': 'Pak Hendra',
        'manager_whatsapp': whatsapp,
      },
    };

    /// PB Smash milik akun ini, dengan Sari sebagai member berakun.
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
              whatsapp: '6281200000002',
            ),
          ],
        );
      }
      await server.signIn();
      final c = open(server)
        ..listen(manageProvider, (_, _) {})
        ..listen(managerNewsProvider, (_, _) {});
      await _wait(150);
      server.calls.clear();
      return c;
    }

    test('hanya undangan dan jawaban yang menyangkut akun ini', () async {
      DateTime ago(Duration d) => now.subtract(d);
      server.tables['pb_managers'] = [
        row('a'),
        row('b', whatsapp: ''),
        row('ditolak', answered: ago(const Duration(hours: 1))),
        row('sudah', status: 'aktif'),
        row('orang-lain', user: 'akun-3'),
        for (final (user, status, name, days) in [
          ('akun-2', 'aktif', 'Sari Dewi', 1),
          ('akun-3', 'diundang', 'Dimas', 2),
          ('akun-4', 'aktif', 'Lama', 8),
        ])
          row(
            'smash',
            user: user,
            owner: 'akun-1',
            status: status,
            name: name,
            answered: ago(Duration(days: days)),
          ),
        row('smash', user: 'akun-5', owner: 'akun-1', name: 'Menunggu'),
        row(
          'pb-orang',
          user: 'akun-6',
          name: 'Bukan urusanku',
          status: 'aktif',
          answered: ago(const Duration(days: 1)),
        ),
      ];
      final c = await signedIn(withPb: false);
      expect(news(c).invites, [
        (
          pbId: 'a',
          pbName: 'PB a',
          from: 'Pak Hendra',
          at: DateTime(2026, 12, 24, 19),
        ),
        // Pemilik baru yang belum mengisi nomornya belum disebut namanya.
        (pbId: 'b', pbName: 'PB b', from: '', at: DateTime(2026, 12, 24, 19)),
      ]);
      expect(
        [for (final a in news(c).answers) (a.pbName, a.name, a.accepted)],
        [('PB smash', 'Sari Dewi', true), ('PB smash', 'Dimas', false)],
      );
    });

    test('server gagal dihubungi: undangan yang tampil tidak hilang', () async {
      server.tables['pb_managers'] = [row('a')];
      final c = await signedIn(withPb: false);
      server.offline = true;
      await desk(c).refresh();
      server.offline = false;
      expect(news(c).invites, hasLength(1));
    });

    test('ganti akun: undangan akun sebelumnya tidak ikut', () async {
      server.tables['pb_managers'] = [row('a')];
      final c = await signedIn(withPb: false);
      expect(news(c).invites, hasLength(1));
      c.read(sessionProvider.notifier).signOut();
      expect(news(c).invites, isEmpty);
    });

    test('mengundang lewat fungsi server, bukan menulis tabelnya', () async {
      final c = await signedIn();
      server.answers['invite_manager'] = 'undangan-7';
      await desk(c).invite(member(c, 'Sari Dewi'));
      expect(server.bodies['invite_manager'], {
        'p_pb': 'pb-milikku',
        'p_member': 'm-1',
      });
      final sent = c.read(manageProvider).coManagers.single;
      expect(
        (sent.id, sent.name, sent.account, sent.whatsapp),
        ('undangan-7', 'Sari Dewi', 'akun-2', '6281200000002'),
      );
      await _wait(150);
      expect(server.calls, ['invite_manager']);

      // Dibatalkan: barisnya dihapus lewat antrean seperti biasa.
      c.read(manageProvider.notifier).removeCoManager('undangan-7');
      await _wait(150);
      expect(server.deletes.single.query, 'id=eq.undangan-7');
    });

    test('undangan ditolak server: pesannya diteruskan', () async {
      final c = await signedIn();
      server.rejected['invite_manager'] = (
        'P0001',
        'PB Plus bisa punya sampai 5 pengurus.',
      );
      expect(
        await refusal(() => desk(c).invite(member(c, 'Sari Dewi'))),
        'PB Plus bisa punya sampai 5 pengurus.',
      );
      expect(c.read(manageProvider).coManagers, isEmpty);
    });

    test('menerima: PB-nya langsung dimuat dan bisa dibuka', () async {
      server.tables['pb_managers'] = [row('pb-milikku')];
      final c = await signedIn(withPb: false);
      expect(c.read(manageProvider).hasPb, isFalse);
      server
        ..answers['answer_manager_invite'] = null
        ..pb = ManageState(pb: await _pb('PB Smash'));
      final answered = desk(c).answer('pb-milikku', accept: true);
      server.tables['pb_managers'] = [
        row('pb-milikku', status: 'aktif', answered: now),
      ];
      expect(await answered, 'pb-milikku');
      expect(server.bodies['answer_manager_invite'], {
        'p_pb': 'pb-milikku',
        'p_accept': true,
      });
      expect(news(c).invites, isEmpty);
      expect(c.read(manageProvider).pb!.name, 'PB Smash');
      expect(c.read(myPbsProvider).single.owner, isFalse);
    });

    test('undangan sudah dibatalkan: diberi tahu, lalu hilang', () async {
      server.tables['pb_managers'] = [row('a')];
      final c = await signedIn(withPb: false);
      server.rejected['answer_manager_invite'] = (
        'P0002',
        'Undangan ini sudah tidak berlaku.',
      );
      server.tables['pb_managers'] = [];
      expect(
        await refusal(() => desk(c).answer('a', accept: true)),
        'Undangan ini sudah tidak berlaku.',
      );
      await _wait(150);
      expect(news(c).invites, isEmpty);
    });

    test('tidak ada internet: undangannya tetap ada', () async {
      server.tables['pb_managers'] = [row('a')];
      final c = await signedIn(withPb: false);
      server.offline = true;
      expect(
        await refusal(() => desk(c).answer('a', accept: true)),
        contains('Periksa internet'),
      );
      expect(news(c).invites, hasLength(1));
    });

    test('berhenti: hanya baris akun ini yang dihapus', () async {
      server.tables['pb_managers'] = [row('pb-milikku', status: 'aktif')];
      final c = await signedIn();
      expect(c.read(myPbsProvider).single.owner, isFalse);
      server.tables['pb_managers'] = [];
      await desk(c).leave('pb-milikku');
      expect(server.deletes.single.queryParameters, {
        'pb_id': 'eq.pb-milikku',
        'user_id': 'eq.akun-1',
      });
      expect(c.read(manageProvider).hasPb, isFalse);
      expect(c.read(myPbsProvider), isEmpty);
    });

    test('daftar pengurus dimuat dengan akun dan jawabannya', () async {
      server.pb = ManageState(pb: await _pb('PB Smash'));
      final answered = DateTime(2026, 12, 24, 20);
      server.tables['pb_managers'] = [
        row(
          'pb-milikku',
          user: 'akun-2',
          name: 'Sari Dewi',
          answered: answered,
        ),
      ];
      await server.signIn();
      final state = await loadManage(server.client, 'pb-milikku');
      final sari = state.coManagers.single;
      expect(
        (sari.account, sari.invitedAt, sari.answeredAt, sari.declined),
        ('akun-2', DateTime(2026, 12, 24, 19), answered, true),
      );
      // Tautan akun dan jawabannya hanya diubah server.
      expect(manageRows(state)['pb_managers']!.values.single.keys, [
        'id',
        'pb_id',
        'role',
        'status',
        'name',
        'whatsapp',
      ]);
    });
  });
}
