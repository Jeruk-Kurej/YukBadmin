import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/core/widgets/delete_button.dart';
import 'package:yukbadmin/features/account/data/activity_feed.dart';
import 'package:yukbadmin/features/account/manager_invite_card.dart';
import 'package:yukbadmin/features/account/state/notices.dart';
import 'package:yukbadmin/features/auth/data/local_accounts.dart'
    show demoEmail;
import 'package:yukbadmin/features/auth/state/auth_providers.dart';
import 'package:yukbadmin/features/manage/data/ask_server.dart';
import 'package:yukbadmin/features/manage/data/manage_codec.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/data/manage_sync.dart' show ManagedPb;
import 'package:yukbadmin/features/manage/data/manager_invite.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/manage/state/manager_invites.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

const _sari = 'sari@contoh.id';
const _dimas = 'dimas@contoh.id';
const _password = 'latihan-123';

final _now = DateTime(2026, 12, 25, 10);
DateTime _ago(Duration d) => _now.subtract(d);

final _invite = (
  pbId: 'pb-smash',
  pbName: 'PB Smash',
  from: 'Pak Hendra',
  at: _ago(const Duration(hours: 3)),
);

InviteAnswer _answer(String name, {required bool accepted, int hours = 2}) => (
  pbId: 'pb-smash',
  pbName: 'PB Smash',
  name: name,
  accepted: accepted,
  at: _ago(Duration(hours: hours)),
);

/// Layanan tiruan: kabarnya diatur, jawabannya dicatat.
class _Fake implements ManagerInvites {
  _Fake(this.news);

  ManagerNews news;
  RequestFailure? refuse;
  Completer<void>? wait;
  final answers = <(String, bool)>[];
  final invited = <String>[];
  final left = <String>[];

  Future<void> _reply() async {
    await wait?.future;
    if (refuse case final refusal?) throw refusal;
  }

  @override
  Future<ManagerNews> fetch() async => news;

  @override
  Future<String?> invite(String pbId, String memberId) async {
    invited.add(memberId);
    await _reply();
    return 'undangan-${invited.length}';
  }

  @override
  Future<String?> answer(String pbId, {required bool accept}) async {
    answers.add((pbId, accept));
    await _reply();
    return accept ? pbId : null;
  }

  @override
  Future<void> leave(String pbId) async {
    left.add(pbId);
    await _reply();
  }
}

void main() {
  late List<String> opened;

  /// App-nya, sudah masuk sebagai Bryan.
  Future<ProviderContainer> start(
    WidgetTester tester, {
    ManagerInvites? service,
    LocalStore? store,
    Size size = const Size(390, 1600),
    double text = 1,
  }) async {
    opened = [];
    for (final name in const [
      'plugins.flutter.io/url_launcher',
      'plugins.flutter.io/url_launcher_ios',
      'plugins.flutter.io/url_launcher_android',
    ]) {
      final channel = MethodChannel(name);
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        opened.add('${call.arguments}');
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          nowProvider.overrideWithValue(() => _now),
          if (store != null) localStoreProvider.overrideWithValue(store),
          if (service != null)
            managerInvitesProvider.overrideWithValue(service),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    final accounts = c.read(accountsProvider.notifier);
    for (final (name, email) in [('Sari Dewi', _sari), ('Dimas', _dimas)]) {
      accounts
        ..register(name: name, email: email, password: _password)
        ..markPreferencesDone(email);
    }
    c.read(sessionProvider.notifier).signInDemo();
    await tester.pumpAndSettle();
    return c;
  }

  /// PB Smash milik Bryan. Sari dan Dimas punya akun, Andi tidak.
  Future<void> ownPb(ProviderContainer c, {bool plus = true}) async {
    final seed = (await const SeedPbRepository().fetchAll()).first;
    final manage = c.read(manageProvider.notifier)
      ..registerPb(
        copyPb(
          seed,
          id: 'pb-smash',
          name: 'PB Smash',
          manager: const PbManager(
            name: 'Pak Hendra',
            whatsapp: '6281200000009',
          ),
        ),
      )
      ..addMember(name: 'Andi', type: MemberType.tetap);
    if (plus) manage.extendPlusLocal(1, _now);
    for (final (name, email) in [('Sari Dewi', _sari), ('Dimas', _dimas)]) {
      manage.acceptJoin(
        account: email,
        name: name,
        whatsapp: null,
        level: null,
        type: name == 'Dimas' ? MemberType.insidental : MemberType.tetap,
      );
    }
  }

  Future<void> go(WidgetTester tester, ProviderContainer c, String at) async {
    unawaited(c.read(routerProvider).push(at));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  String at(ProviderContainer c) =>
      c.read(routerProvider).state.matchedLocation;
  Member member(ProviderContainer c, String name) =>
      c.read(manageProvider).members.firstWhere((m) => m.name == name);

  group('kabarnya', () {
    List<PlayerNotice> notices(ManagerNews news) =>
        playerNotices(const [], _now, const {}, managers: news);
    String say(PlayerNotice n) => noticeSentence(n, _now).text;

    test('undangan menyebut siapa yang mengajak dan perlu dijawab', () {
      final n = notices(ManagerNews(invites: [_invite])).single;
      expect(
        say(n),
        'Pak Hendra mengajakmu jadi pengurus. '
        'Mau bantu atur jadwal dan iurannya?',
      );
      expect(
        (n.needsAction, n.arrived, n.pbName),
        (true, _invite.at, 'PB Smash'),
      );
      // Sama dengan notifikasi HP dari server.
      expect(
        (n.title, n.message),
        (
          'Kamu diajak jadi pengurus 🏸',
          'Pak Hendra mengajakmu ikut mengurus PB Smash. '
              'Buka app untuk menjawab.',
        ),
      );
    });

    test('nama pemilik yang belum diisi tidak dikarang', () {
      final n = notices(
        ManagerNews(invites: [(pbId: 'a', pbName: 'PB A', from: '', at: _now)]),
      ).single;
      expect(say(n), startsWith('Pemilik PB mengajakmu jadi pengurus.'));
      expect(n.message, startsWith('Pemilik mengajakmu ikut mengurus PB A.'));
    });

    test('jawaban sampai ke pemilik PB', () {
      final [yes, no] = notices(
        ManagerNews(
          answers: [
            _answer('Sari Dewi', accepted: true, hours: 1),
            _answer('Dimas', accepted: false),
          ],
        ),
      );
      expect(say(yes), 'Sari Dewi sekarang ikut mengurus PB ini.');
      expect(say(no), 'Dimas belum bisa jadi pengurus.');
      expect([yes.needsAction, no.needsAction], [false, false]);
      expect(
        (yes.title, yes.message),
        (
          'Sari Dewi sekarang pengurus 🎉',
          'Sekarang kalian mengurus PB Smash bersama.',
        ),
      );
      expect(
        (no.title, no.message),
        (
          'Dimas belum bisa jadi pengurus',
          'Kamu bisa mengajak member lain di PB Smash.',
        ),
      );
    });

    test('isi yang dilipat disebut', () {
      expect(
        noticeContents(
          notices(
            ManagerNews(
              invites: [_invite],
              answers: [_answer('Dimas', accepted: false)],
            ),
          ),
        ),
        '1\u00A0ajakan jadi pengurus, 1\u00A0jawaban ajakan',
      );
    });
  });

  group('halaman Notifikasi', () {
    testWidgets('diterima, lalu PB-nya langsung bisa dibuka', (tester) async {
      final c = await start(tester);
      await ownPb(c);
      await c.read(managerNewsProvider.notifier).invite(member(c, 'Sari Dewi'));
      c
          .read(accountsProvider.notifier)
          .signIn(email: _sari, password: _password);
      await tester.pumpAndSettle();
      expect(
        c.read(playerNoticesProvider).where((n) => n.needsAction),
        hasLength(1),
      );

      await go(tester, c, '/notifikasi');
      expect(find.text('PB Smash'), findsOneWidget);
      await tap(tester, find.text('Terima'));
      expect(find.text('Terima'), findsNothing);
      expect(find.text('Kamu sekarang pengurus PB Smash.'), findsOneWidget);
      await tap(tester, find.text('Buka'));
      expect(at(c), '/kelola/beranda');
      expect(c.read(manageProvider).pb!.name, 'PB Smash');
    });

    testWidgets('ditolak: undangannya hilang', (tester) async {
      final fake = _Fake(ManagerNews(invites: [_invite]));
      final c = await start(tester, service: fake);
      await go(tester, c, '/notifikasi');
      await tap(tester, find.text('Tolak'));
      expect(fake.answers, [('pb-smash', false)]);
      expect(find.text('Kamu menolak ajakan PB Smash.'), findsOneWidget);
      expect(find.text('Tolak'), findsNothing);
      expect(at(c), '/notifikasi');
    });

    testWidgets('gagal terkirim: alasannya tampil dan bisa dicoba lagi', (
      tester,
    ) async {
      final fake = _Fake(ManagerNews(invites: [_invite]))
        ..refuse = const RequestFailure('Tidak tersambung.')
        ..wait = Completer();
      final c = await start(tester, service: fake);
      await go(tester, c, '/notifikasi');
      await tester.tap(find.text('Terima'));
      await tester.pump();
      // Selama dikirim, tombol lain tidak bisa ditekan.
      await tester.tap(find.text('Tolak'), warnIfMissed: false);
      await tester.pump();
      expect(fake.answers, [('pb-smash', true)]);
      fake.wait!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Tidak tersambung.'), findsOneWidget);

      fake.refuse = null;
      await tap(tester, find.text('Tolak'));
      expect(fake.answers.last, ('pb-smash', false));
    });

    testWidgets('jawaban dari dua orang di PB yang sama', (tester) async {
      final fake = _Fake(
        ManagerNews(
          answers: [
            _answer('Sari Dewi', accepted: true),
            _answer('Dimas', accepted: false),
          ],
        ),
      );
      final c = await start(tester, service: fake);
      await ownPb(c);
      await tester.pumpAndSettle();
      await go(tester, c, '/notifikasi');
      expect(tester.takeException(), isNull);
      expect(
        find.text('Sari Dewi sekarang ikut mengurus PB ini.'),
        findsOneWidget,
      );
      await tap(tester, find.text('Ajak member lain'));
      expect(at(c), '/kelola/pengurus');
    });

    for (final (size, text) in [
      (const Size(320, 640), 1.3),
      (const Size(360, 760), 2.0),
    ]) {
      testWidgets('muat di ${size.width.round()} dengan huruf $text', (
        tester,
      ) async {
        final c = await start(
          tester,
          size: size,
          text: text,
          service: _Fake(
            ManagerNews(
              invites: [_invite],
              answers: [_answer('Dimas', accepted: false)],
            ),
          ),
        );
        await go(tester, c, '/notifikasi');
        expect(tester.takeException(), isNull);
        expect(find.text('Terima'), findsOneWidget);
      });
    }
  });

  group('ajakan di Beranda dan Akun', () {
    const ask = 'Jadi pengurus PB Smash?';

    Future<void> tab(
      WidgetTester tester,
      ProviderContainer c,
      String at,
    ) async {
      c.read(routerProvider).go(at);
      await tester.pumpAndSettle();
    }

    for (final path in ['/beranda', '/akun']) {
      testWidgets('dijawab langsung di $path', (tester) async {
        final fake = _Fake(ManagerNews(invites: [_invite]));
        final c = await start(tester, service: fake);
        await tab(tester, c, path);
        expect(find.text(ask), findsOneWidget);
        expect(find.text('Ajakan dari Pak Hendra'), findsOneWidget);

        await tap(tester, find.text('Tolak'));
        expect(fake.answers, [('pb-smash', false)]);
        expect(find.text('Kamu menolak ajakan PB Smash.'), findsOneWidget);
        expect(at(c), path);
        // Kartunya hilang tanpa menyisakan tempat kosong.
        expect(find.text(ask), findsNothing);
        expect(tester.getSize(find.byType(ManagerInviteCards)).height, 0);
      });
    }

    testWidgets('teman yang diundang bisa mengurus PB dari Beranda', (
      tester,
    ) async {
      final c = await start(tester);
      await ownPb(c);
      await c.read(managerNewsProvider.notifier).invite(member(c, 'Sari Dewi'));
      c
          .read(accountsProvider.notifier)
          .signIn(email: _sari, password: _password);
      await tab(tester, c, '/beranda');
      await tap(tester, find.text('Terima'));
      expect(find.text(ask), findsNothing);
      await tap(tester, find.text('Buka'));
      expect(at(c), '/kelola/beranda');
      expect(c.read(manageProvider).pb!.name, 'PB Smash');
    });

    testWidgets('yang sudah mengurus PB lain melihatnya di Akun pengurus', (
      tester,
    ) async {
      final c = await start(
        tester,
        service: _Fake(
          ManagerNews(
            invites: [(pbId: 'pb-lain', pbName: 'PB Lain', from: '', at: _now)],
          ),
        ),
      );
      await ownPb(c);
      await tab(tester, c, '/kelola/akun');
      expect(find.text('Jadi pengurus PB Lain?'), findsOneWidget);
      expect(find.text('Ajakan dari pemilik PB'), findsOneWidget);
    });
  });

  group('Pengurus PB', () {
    Finder row(String name) => find.ancestor(
      of: find.text(name),
      matching: find.byKey(ValueKey('undang-$name')),
    );
    Finder inRow(String name, String text) =>
        find.descendant(of: row(name), matching: find.text(text));

    testWidgets('pemilik memilih member, tanpa WhatsApp', (tester) async {
      final fake = _Fake(const ManagerNews());
      final c = await start(tester, service: fake);
      await ownPb(c);
      await go(tester, c, '/kelola/pengurus');
      expect(find.text('Kamu · Pemilik'), findsOneWidget);
      expect(find.textContaining('menekan Terima'), findsNothing);

      await tap(tester, find.text('Undang pengurus'));
      expect(find.text('Hanya member yang sudah punya akun.'), findsOneWidget);
      expect(find.text('Andi'), findsNothing);
      await tap(tester, inRow('Sari Dewi', 'Undang'));
      expect(fake.invited, [member(c, 'Sari Dewi').id]);
      // Tetap terbuka, jadi yang lain bisa sekalian diundang.
      expect(inRow('Sari Dewi', 'Diundang'), findsOneWidget);
      expect(inRow('Dimas', 'Undang'), findsOneWidget);
      expect(opened, isEmpty);

      c.read(routerProvider).pop();
      await tester.pumpAndSettle();
      expect(find.text('Menunggu jawaban'), findsOneWidget);
      // Pemilik tahu temannya harus ke mana.
      expect(
        find.text('Mereka tinggal menekan Terima di Beranda.'),
        findsOneWidget,
      );

      // Yang sudah diundang tidak ditawarkan lagi.
      await tap(tester, find.text('Undang pengurus'));
      expect(row('Sari Dewi'), findsNothing);
      expect(row('Dimas'), findsOneWidget);
    });

    testWidgets('barisnya tidak bergeser setelah mengundang', (tester) async {
      final c = await start(tester, service: _Fake(const ManagerNews()));
      await ownPb(c);
      await go(tester, c, '/kelola/pengurus');
      await tap(tester, find.text('Undang pengurus'));
      List<Rect> rows() => [
        for (final name in ['Dimas', 'Sari Dewi']) tester.getRect(row(name)),
      ];
      final before = rows();
      await tap(tester, inRow('Dimas', 'Undang'));
      expect(inRow('Dimas', 'Diundang'), findsOneWidget);
      expect(rows(), before);
    });

    testWidgets('yang menolak tidak memakan tempat', (tester) async {
      final fake = _Fake(const ManagerNews());
      final c = await start(tester, service: fake);
      await ownPb(c);
      final manage = c.read(manageProvider.notifier);
      manage.state = manage.state.copyWith(
        coManagers: [
          for (var i = 0; i < 4; i++)
            CoManager(
              id: 'x$i',
              name: 'Rekan $i',
              whatsapp: '',
              account: 'rekan$i@contoh.id',
              answeredAt: _now,
            ),
        ],
      );
      await go(tester, c, '/kelola/pengurus');
      await tap(tester, find.text('Undang pengurus'));
      await tap(tester, inRow('Dimas', 'Undang'));
      expect(fake.invited, hasLength(1));
    });

    testWidgets('ditolak server: alasannya di lembar itu', (tester) async {
      final fake = _Fake(const ManagerNews())
        ..refuse = const RequestFailure('Member ini belum punya akun.');
      final c = await start(tester, service: fake);
      await ownPb(c);
      await go(tester, c, '/kelola/pengurus');
      await tap(tester, find.text('Undang pengurus'));
      await tap(tester, inRow('Dimas', 'Undang'));
      expect(find.text('Member ini belum punya akun.'), findsOneWidget);
      expect(inRow('Dimas', 'Undang'), findsOneWidget);
      expect(c.read(manageProvider).coManagers, isEmpty);
    });

    testWidgets('PB Gratis: undangannya ditahan dan dijelaskan', (
      tester,
    ) async {
      final c = await start(tester);
      await ownPb(c, plus: false);
      await go(tester, c, '/kelola/pengurus');
      await tap(tester, find.text('Undang pengurus'));
      expect(find.text('Pengurus tambahan'), findsOneWidget);
      expect(row('Sari Dewi'), findsNothing);
    });

    testWidgets('penuh selagi mengundang: berhenti di batasnya', (
      tester,
    ) async {
      final fake = _Fake(const ManagerNews());
      final c = await start(tester, service: fake);
      await ownPb(c);
      final manage = c.read(manageProvider.notifier);
      for (var i = 0; i < 3; i++) {
        manage
          ..acceptJoin(
            account: 'rekan$i@contoh.id',
            name: 'Rekan $i',
            whatsapp: null,
            level: null,
            type: MemberType.tetap,
          )
          ..recordInvite(member(c, 'Rekan $i'));
      }
      await go(tester, c, '/kelola/pengurus');
      await tap(tester, find.text('Undang pengurus'));
      await tap(tester, inRow('Dimas', 'Undang'));
      await tap(tester, inRow('Sari Dewi', 'Undang'));
      expect(fake.invited, [member(c, 'Dimas').id]);
      expect(find.textContaining('sampai 5 pengurus'), findsOneWidget);
    });

    testWidgets('belum ada yang punya akun: diberi tahu caranya', (
      tester,
    ) async {
      final c = await start(tester);
      final seed = (await const SeedPbRepository().fetchAll()).first;
      c.read(manageProvider.notifier)
        ..registerPb(seed)
        ..extendPlusLocal(1, _now)
        ..addMember(name: 'Andi', type: MemberType.tetap);
      await go(tester, c, '/kelola/pengurus');
      expect(
        find.text('Baru kamu sendiri. Ajak rekan supaya lebih ringan.'),
        findsOneWidget,
      );
      await tap(tester, find.text('Undang pengurus'));
      expect(find.text('Belum ada member yang punya akun'), findsOneWidget);
    });

    testWidgets('member yang banyak dibagi per halaman', (tester) async {
      final c = await start(tester);
      await ownPb(c);
      for (var i = 10; i < 20; i++) {
        c
            .read(manageProvider.notifier)
            .acceptJoin(
              account: 'rekan$i@contoh.id',
              name: 'Rekan $i',
              whatsapp: null,
              level: null,
              type: MemberType.tetap,
            );
      }
      await go(tester, c, '/kelola/pengurus');
      await tap(tester, find.text('Undang pengurus'));
      expect(find.text('Undang'), findsNWidgets(10));
      expect(row('Sari Dewi'), findsNothing);
      await tap(tester, find.byTooltip('Halaman berikutnya'));
      expect(row('Sari Dewi'), findsOneWidget);
    });

    testWidgets('status tiap undangan, dan cara membuangnya', (tester) async {
      final saved = ManageState(
        pb: copyPb(
          (await const SeedPbRepository().fetchAll()).first,
          id: 'pb-smash',
          name: 'PB Smash',
        ),
        members: [
          for (final (i, email) in [_sari, _dimas, 'andi@contoh.id'].indexed)
            Member(
              id: 'm-$i',
              name: 'Member $i',
              type: MemberType.tetap,
              account: email,
            ),
        ],
        coManagers: [
          CoManager(
            id: 'a',
            name: 'Sari Dewi',
            whatsapp: '6281200000002',
            account: _sari,
            status: CoManagerStatus.aktif,
            answeredAt: _now,
          ),
          CoManager(
            id: 'b',
            name: 'Dimas',
            whatsapp: '',
            account: _dimas,
            answeredAt: _now,
          ),
          const CoManager(id: 'c', name: 'Pak Lama', whatsapp: '6281200000003'),
          CoManager(
            id: 'd',
            name: 'Andi',
            whatsapp: '',
            account: 'andi@contoh.id',
            invitedAt: _now,
          ),
        ],
      );
      final c = await start(
        tester,
        service: _Fake(const ManagerNews()),
        store: MemoryLocalStore({
          accountKey(CacheKeys.manage, demoEmail): jsonEncode(
            manageStateToJson(saved),
          ),
        }),
      );
      await go(tester, c, '/kelola/pengurus');
      for (final status in [
        'Aktif',
        'Menolak ajakan',
        'Belum punya akun',
        'Menunggu jawaban',
      ]) {
        expect(find.text(status), findsOneWidget, reason: status);
      }
      expect(find.byType(YbDeleteButton), findsNWidgets(4));
      List<String> names() => [
        for (final m in c.read(manageProvider).coManagers) m.name,
      ];

      await tap(tester, find.byTooltip('Hapus Dimas dari daftar'));
      expect(find.text('Hapus Dimas dari daftar?'), findsOneWidget);
      expect(find.text('Kamu masih bisa mengundangnya lagi.'), findsOneWidget);
      await tap(tester, find.text('Hapus'));
      await tap(tester, find.byTooltip('Hapus Pak Lama dari daftar'));
      expect(
        find.text('Undangan lewat nomor sudah tidak berlaku.'),
        findsOneWidget,
      );
      await tap(tester, find.text('Hapus'));
      expect(names(), ['Sari Dewi', 'Andi']);

      await tap(tester, find.byTooltip('Batalkan undangan Andi'));
      expect(
        find.text('Undangan ini hilang dari notifikasinya.'),
        findsOneWidget,
      );
      await tap(tester, find.text('Batalkan undangan'));
      await tap(tester, find.byTooltip('Keluarkan Sari Dewi'));
      expect(
        find.text(
          'Dia tetap jadi member, tapi tidak bisa mengubah data PB lagi.',
        ),
        findsOneWidget,
      );
      await tap(tester, find.text('Keluarkan pengurus'));
      expect(names(), isEmpty);
      expect(c.read(manageProvider).members, hasLength(3));
    });

    testWidgets('pengurus undangan: tidak bisa mengundang, bisa berhenti', (
      tester,
    ) async {
      final c = await start(tester);
      await ownPb(c);
      final desk = c.read(managerNewsProvider.notifier);
      await desk.invite(member(c, 'Sari Dewi'));
      await desk.invite(member(c, 'Dimas'));
      c
          .read(accountsProvider.notifier)
          .signIn(email: _sari, password: _password);
      await tester.pumpAndSettle();
      await c
          .read(managerNewsProvider.notifier)
          .answer('pb-smash', accept: true);
      await tester.pumpAndSettle();

      await go(tester, c, '/kelola/pengurus');
      expect(find.text('Pak Hendra'), findsOneWidget);
      expect(find.text('Kamu · Pengurus'), findsOneWidget);
      expect(find.text('Menunggu jawaban'), findsOneWidget);
      expect(find.text('Undang pengurus'), findsNothing);
      expect(find.text('Serahkan PB'), findsNothing);
      expect(find.byType(YbDeleteButton), findsNothing);

      await tap(tester, find.text('Berhenti jadi pengurus'));
      expect(
        find.text(
          'Kamu tetap jadi member, tapi tidak bisa mengubah data PB ini lagi.',
        ),
        findsOneWidget,
      );
      await tap(tester, find.text('Berhenti'));
      expect(at(c), '/beranda');
      expect(c.read(manageProvider).hasPb, isFalse);
      expect(find.text('Kamu tidak lagi mengurus PB Smash.'), findsOneWidget);
    });

    testWidgets('gagal berhenti: tetap di halamannya', (tester) async {
      final fake = _Fake(const ManagerNews())
        ..refuse = const RequestFailure('Tidak tersambung.');
      final c = await start(tester, service: fake);
      await ownPb(c);
      c.read(managedPbsProvider.notifier).replace(const [
        ManagedPb(id: 'pb-smash', name: 'PB Smash', owner: false),
      ]);
      await go(tester, c, '/kelola/pengurus');
      await tap(tester, find.text('Berhenti jadi pengurus'));
      await tap(tester, find.text('Berhenti'));
      expect(find.text('Tidak tersambung.'), findsOneWidget);
      expect(at(c), '/kelola/pengurus');
      expect(c.read(manageProvider).hasPb, isTrue);
    });

    testWidgets('jumlah di Akun dan Profil hanya yang benar-benar ikut', (
      tester,
    ) async {
      final c = await start(tester, service: _Fake(const ManagerNews()));
      await ownPb(c);
      c.read(manageProvider.notifier).recordInvite(member(c, 'Dimas'));
      c.read(routerProvider).go('/kelola/akun');
      await tester.pumpAndSettle();
      expect(find.text('Baru kamu sendiri'), findsOneWidget);
    });

    for (final (size, text) in [
      (const Size(320, 640), 1.3),
      (const Size(360, 760), 2.0),
    ]) {
      testWidgets('lembarnya muat di ${size.width.round()}, huruf $text', (
        tester,
      ) async {
        final c = await start(tester, size: size, text: text);
        await ownPb(c);
        await go(tester, c, '/kelola/pengurus');
        await tap(tester, find.text('Undang pengurus'));
        // Tombolnya turun ke bawah tulisan, supaya katanya tidak patah.
        expect(
          tester.getTopLeft(inRow('Sari Dewi', 'Undang')).dy,
          greaterThan(tester.getBottomLeft(inRow('Sari Dewi', 'Tetap')).dy),
        );
        await tap(tester, inRow('Sari Dewi', 'Undang'));
        expect(tester.takeException(), isNull);
        expect(inRow('Sari Dewi', 'Diundang'), findsOneWidget);
      });
    }
  });
}
