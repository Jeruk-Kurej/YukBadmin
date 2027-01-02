import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/account/data/account_deletion.dart';
import 'package:yukbadmin/features/account/hand_over_card.dart';
import 'package:yukbadmin/features/account/state/account_deletion.dart';
import 'package:yukbadmin/features/auth/state/auth_providers.dart';
import 'package:yukbadmin/features/manage/data/ask_server.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

import 'page_walk.dart' show loadAppFonts;

const _sari = PbSuccessor(
  id: 'sari@contoh.id',
  name: 'Sari Dewi',
  role: SuccessorRole.tetap,
);
final _dimas = PbSuccessor(
  id: 'dimas@contoh.id',
  name: 'Dimas Pratama',
  role: SuccessorRole.insidental,
  since: DateTime(2026, 3, 2),
);

final _plan = DeletionPlan(
  pbs: [
    OwnedPbPlan(
      id: 'pb-a',
      name: 'PB Rajawali',
      members: 24,
      plusUntil: DateTime(2027, 1, 3),
      successors: [_sari, _dimas],
    ),
    const OwnedPbPlan(id: 'pb-b', name: 'PB Sepi', members: 0),
  ],
);

/// Layanan tiruan: rencananya bisa diatur, penghapusannya dicatat.
class _Fake implements AccountDeletion {
  _Fake(this.answer);

  DeletionPlan answer;
  Object? planError;
  Object? deleteError;
  Completer<void>? wait;

  /// Yang asli mengakhiri sesinya setelah server selesai.
  void Function()? signOut;
  var plans = 0;
  final deleted = <(Map<String, String>, Set<String>)>[];
  final transferred = <(String, String)>[];

  @override
  Future<DeletionPlan> plan() async {
    plans++;
    if (planError case final error?) throw error;
    return answer;
  }

  @override
  Future<void> delete({
    Map<String, String> successors = const {},
    Set<String> closing = const {},
  }) async {
    deleted.add((successors, closing));
    await wait?.future;
    if (deleteError case final error?) throw error;
    signOut?.call();
  }

  @override
  Future<List<PbSuccessor>> successors(String pbId) async =>
      answer.pbs.firstOrNull?.successors ?? const [];

  @override
  Future<void> transfer(String pbId, String to) async =>
      transferred.add((pbId, to));
}

void main() {
  Future<ProviderContainer> open(
    WidgetTester tester,
    String route, {
    AccountDeletion? service,
    Size size = const Size(390, 1600),
    double text = 1,
    bool ownPb = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (service != null)
            accountDeletionProvider.overrideWithValue(service),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    if (ownPb) {
      for (final s in [_sari, _dimas]) {
        c
            .read(accountsProvider.notifier)
            .register(name: s.name, email: s.id, password: 'latihan-123');
      }
    }
    c.read(sessionProvider.notifier).signInDemo();
    if (ownPb) {
      final seed = (await const SeedPbRepository().fetchAll()).first;
      final manage = c.read(manageProvider.notifier)
        ..registerPb(copyPb(seed, id: 'pb-a', name: 'PB Rajawali'));
      for (final s in [_sari, _dimas]) {
        manage.acceptJoin(
          account: s.id,
          name: s.name,
          whatsapp: '62812000000${s == _sari ? '02' : '01'}',
          level: null,
          type: s.role == SuccessorRole.tetap
              ? MemberType.tetap
              : MemberType.insidental,
        );
      }
    }
    await tester.pumpAndSettle();
    if (route.startsWith('/kelola/beranda')) {
      c.read(routerProvider).go(route);
    } else {
      unawaited(c.read(routerProvider).push(route));
    }
    await tester.pumpAndSettle();
    return c;
  }

  Finder button(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
  );
  bool enabled(WidgetTester tester, String label) =>
      tester.widget<ButtonStyleButton>(button(label)).enabled;

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('Akun punya jalan ke Hapus akun, di bawah Keluar', (
    tester,
  ) async {
    final c = await open(tester, '/bantuan', service: _Fake(_plan));
    c.read(routerProvider).go('/akun');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Hapus akun'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Hapus akun')).dy,
      greaterThan(tester.getTopLeft(find.text('Keluar')).dy),
    );
    await tester.tap(find.text('Hapus akun'));
    await tester.pumpAndSettle();
    expect(find.text('PB milikmu'), findsOneWidget);
  });

  Finder card(String pb) =>
      find.ancestor(of: find.text(pb), matching: find.byType(HandOverCard));
  Finder inCard(String pb, String text) =>
      find.descendant(of: card(pb), matching: find.text(text));

  testWidgets('nasib tiap PB tertulis sebelum menghapus', (tester) async {
    final c = await open(tester, '/hapus-akun', service: _Fake(_plan));
    // Akun yang mana, supaya tidak salah hapus.
    expect(find.text(c.read(sessionProvider)!.email), findsOneWidget);

    expect(
      inCard('PB Rajawali', '24 member · PB Plus sampai 3 Januari 2027'),
      findsOneWidget,
    );
    expect(inCard('PB Rajawali', 'Pemilik baru'), findsOneWidget);
    expect(inCard('PB Rajawali', 'Sari Dewi'), findsOneWidget);
    expect(
      inCard('PB Rajawali', 'Member, jadwal, dan kasnya tetap jalan.'),
      findsOneWidget,
    );

    expect(inCard('PB Sepi', 'Pemilik baru'), findsOneWidget);
    expect(inCard('PB Sepi', 'Tidak ada'), findsOneWidget);
    expect(inCard('PB Sepi', 'Ikut terhapus beserta kasnya'), findsOneWidget);
    expect(inCard('PB Sepi', 'PB ini belum punya member.'), findsOneWidget);
    expect(inCard('PB Sepi', 'Ganti'), findsNothing);

    // Akun contoh juga member PB lain, dengan satu iuran belum dibayar.
    // PB itu cukup disebut sekali, di kartu uang paling atas.
    expect(find.text('Bereskan dulu uangnya'), findsOneWidget);
    expect(find.text('Iuran Rp150.000 belum dibayar'), findsOneWidget);
    expect(find.text('PB yang kamu ikuti'), findsNothing);
    expect(
      find.text('Iuran yang sudah kamu bayar, tanpa namamu'),
      findsOneWidget,
    );
  });

  testWidgets('kartu tiap PB sama tinggi, kalimatnya pendek', (tester) async {
    await loadAppFonts();
    await open(
      tester,
      '/hapus-akun',
      service: _Fake(_plan),
      size: const Size(360, 2000),
    );
    expect(
      tester.getSize(card('PB Sepi')).height,
      tester.getSize(card('PB Rajawali')).height,
    );
    for (final t in tester.widgetList<Text>(find.byType(Text))) {
      final words = t.data ?? t.textSpan!.toPlainText();
      expect(words.length, lessThanOrEqualTo(45), reason: words);
    }
  });

  testWidgets('PB yang membernya belum punya akun: alasannya sebaris', (
    tester,
  ) async {
    await loadAppFonts();
    await open(
      tester,
      '/hapus-akun',
      service: _Fake(
        const DeletionPlan(
          pbs: [OwnedPbPlan(id: 'pb-c', name: 'PB Cakra', members: 12)],
        ),
      ),
      size: const Size(360, 1600),
    );
    final reason = find.text('Belum ada member yang punya akun.');
    expect(reason, findsOneWidget);
    expect(
      tester.getSize(reason).height,
      lessThan(30),
      reason: 'alasannya sebaris',
    );
    // Tetap boleh dihapus, asal sudah diperingatkan.
    await tap(tester, button('Hapus akun'));
    expect(
      find.textContaining('PB Cakra ikut terhapus beserta kasnya.'),
      findsOneWidget,
    );
  });

  testWidgets('ganti pemilik baru, lalu hapus', (tester) async {
    final fake = _Fake(_plan)..wait = Completer<void>();
    final c = await open(tester, '/hapus-akun', service: fake);
    fake.signOut = c.read(sessionProvider.notifier).signOut;
    await tap(tester, find.text('Ganti'));
    expect(find.text('Pemilik baru PB Rajawali'), findsOneWidget);
    expect(find.text('Member insidental sejak 2 Maret 2026'), findsOneWidget);
    await tap(tester, find.text('Dimas Pratama'));
    expect(inCard('PB Rajawali', 'Dimas Pratama'), findsOneWidget);
    expect(find.text('Sari Dewi'), findsNothing);

    await tap(tester, button('Hapus akun'));
    final dialog = find.byType(AlertDialog);
    expect(
      find.descendant(
        of: dialog,
        matching: find.text(
          'PB Rajawali diteruskan ke Dimas Pratama. PB Sepi ikut terhapus '
          'beserta kasnya. Kamu keluar dari PB Smash Surabaya. Ini tidak bisa '
          'dibatalkan.',
        ),
      ),
      findsOneWidget,
    );
    // Batal: tidak ada yang dihapus.
    await tap(
      tester,
      find.descendant(of: dialog, matching: find.text('Batal')),
    );
    expect(fake.deleted, isEmpty);

    await tap(tester, button('Hapus akun'));
    await tester.tap(
      find.descendant(of: dialog, matching: find.text('Hapus akun')),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    // Selagi dihapus: tombolnya mati dan halamannya tidak bisa ditinggalkan.
    expect(enabled(tester, 'Menghapus akun…'), isFalse);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Menghapus akun…'), findsOneWidget);
    fake.wait!.complete();
    await tester.pumpAndSettle();
    expect(fake.deleted.map((d) => (d.$1.toString(), d.$2.toString())), [
      ('{pb-a: dimas@contoh.id}', '{pb-b}'),
    ]);
    expect(find.textContaining('Akunmu sudah dihapus'), findsOneWidget);
  });

  testWidgets('ditolak server: alasannya tampil dan keadaan diperbarui', (
    tester,
  ) async {
    final fake = _Fake(_plan)
      ..deleteError = const RequestFailure('Pilih orang lain.');
    await open(tester, '/hapus-akun', service: fake);
    fake.answer = DeletionPlan(
      pbs: [
        OwnedPbPlan(
          id: 'pb-a',
          name: 'PB Rajawali',
          members: 23,
          successors: [_dimas],
        ),
      ],
    );
    await tap(tester, button('Hapus akun'));
    await tap(
      tester,
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Hapus akun'),
      ),
    );
    expect(find.text('Pilih orang lain.'), findsOneWidget);
    expect(find.text('Dimas Pratama'), findsOneWidget);
    expect(find.text('Sari Dewi'), findsNothing);
    // Tinggal satu calon, jadi tidak ada yang bisa diganti.
    expect(find.text('Ganti'), findsNothing);
    expect(enabled(tester, 'Hapus akun'), isTrue);
  });

  testWidgets('galat tak terduga: halamannya tidak macet', (tester) async {
    final fake = _Fake(_plan)..deleteError = StateError('rusak');
    await open(tester, '/hapus-akun', service: fake);
    await tap(tester, button('Hapus akun'));
    await tap(
      tester,
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Hapus akun'),
      ),
    );
    expect(find.textContaining('Akunmu belum terhapus'), findsOneWidget);
    expect(enabled(tester, 'Hapus akun'), isTrue);
  });

  testWidgets('satu-satunya admin tidak bisa menghapus akunnya', (
    tester,
  ) async {
    await open(
      tester,
      '/hapus-akun',
      service: _Fake(const DeletionPlan(lastAdmin: true)),
    );
    expect(find.textContaining('satu-satunya admin'), findsOneWidget);
    expect(enabled(tester, 'Hapus akun'), isFalse);
  });

  testWidgets('gagal diperiksa: tidak ada tombol hapus, bisa dicoba lagi', (
    tester,
  ) async {
    final fake = _Fake(_plan)
      ..planError = const RequestFailure('Tidak tersambung.');
    await open(tester, '/hapus-akun', service: fake);
    expect(find.text('Tidak tersambung.'), findsOneWidget);
    expect(button('Hapus akun'), findsNothing);
    fake.planError = null;
    await tap(tester, find.text('Coba lagi'));
    expect(find.text('PB milikmu'), findsOneWidget);
    expect(fake.plans, 2);
  });

  testWidgets('muat di layar kecil dengan huruf dua kali lebih besar', (
    tester,
  ) async {
    await loadAppFonts();
    await open(
      tester,
      '/hapus-akun',
      service: _Fake(_plan),
      size: const Size(320, 568),
      text: 2,
    );
    // Digulir pelan supaya semua bagiannya sempat digambar.
    await tester.scrollUntilVisible(
      find.text('Sekali dihapus, tidak bisa dikembalikan.'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tap(tester, button('Hapus akun'));
    expect(tester.takeException(), isNull);
    await tap(
      tester,
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Batal'),
      ),
    );
    await tester.scrollUntilVisible(
      find.text('Ganti'),
      -200,
      scrollable: find.byType(Scrollable).last,
    );
    // Turun dari balik kepala halaman.
    await tester.drag(find.byType(Scrollable).last, const Offset(0, 180));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ganti'));
    await tester.pumpAndSettle();
    expect(find.text('Pemilik baru PB Rajawali'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hapus akun di app: kembali ke Masuk, PB diteruskan', (
    tester,
  ) async {
    final c = await open(tester, '/hapus-akun', ownPb: true);
    expect(find.text('Sari Dewi'), findsOneWidget);
    await tap(tester, button('Hapus akun'));
    await tap(
      tester,
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Hapus akun'),
      ),
    );
    expect(find.text('Masuk dengan email'), findsOneWidget);
    expect(find.textContaining('Akunmu sudah dihapus'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Pemilik barunya diberi tahu di Notifikasi, lalu di beranda pengurus.
    c
        .read(accountsProvider.notifier)
        .signIn(email: _sari.id, password: 'latihan-123');
    await tester.pumpAndSettle();
    unawaited(c.read(routerProvider).push('/notifikasi'));
    await tester.pumpAndSettle();
    expect(find.textContaining('sekarang kamu pemiliknya'), findsOneWidget);
    await tap(tester, find.text('Isi sekarang'));
    expect(find.text('Iuran dan kontak'), findsOneWidget);
    // Nomornya sudah terisi dari daftar member, tetapi belum dipublikasikan.
    expect(find.text('0812 0000 0002'), findsOneWidget);
    expect(find.textContaining('Baru tampil di halaman PB'), findsOneWidget);
    expect(c.read(manageProvider).pb!.manager.whatsapp, isEmpty);

    c.read(routerProvider).go('/kelola/beranda');
    await tester.pumpAndSettle();
    expect(find.text('Kamu pemilik baru PB ini'), findsOneWidget);
    await tap(tester, find.text('Isi sekarang'));
    await tap(tester, find.text('Simpan perubahan'));
    final manager = c.read(manageProvider).pb!.manager;
    expect(manager.whatsapp, '6281200000002');
    expect(manager.name, 'Sari Dewi');
    c.read(routerProvider).go('/kelola/beranda');
    await tester.pumpAndSettle();
    expect(find.text('Kamu pemilik baru PB ini'), findsNothing);
  });

  testWidgets('Profil PB: bagian yang perlu diisi langsung terlihat', (
    tester,
  ) async {
    final c = await open(
      tester,
      '/kelola/beranda',
      size: const Size(360, 740),
      ownPb: true,
    );
    final manage = c.read(manageProvider.notifier);
    void contact(PbManager manager) =>
        manage.updatePb(copyPb(c.read(manageProvider).pb!, manager: manager));
    bool onScreen(Finder f) {
      final r = tester.getRect(f);
      return r.top > 90 && r.bottom < 640;
    }

    // Pemilik baru langsung melihat bagian kontaknya.
    contact(const PbManager(name: 'Pengurus baru', whatsapp: ''));
    unawaited(c.read(routerProvider).push('/kelola/profil'));
    await tester.pumpAndSettle();
    expect(onScreen(find.text('Iuran dan kontak')), isTrue);
    c.read(routerProvider).pop();
    await tester.pumpAndSettle();

    // Yang lain mulai dari atas.
    contact(const PbManager(name: 'Bryan', whatsapp: '6281200000009'));
    unawaited(c.read(routerProvider).push('/kelola/profil'));
    await tester.pumpAndSettle();
    expect(onScreen(find.text('Identitas PB')), isTrue);

    // Isian yang salah di bagian bawah digulir ke layar, juga selagi kepala
    // halamannya masih terbuka.
    await tester.enterText(
      find.widgetWithText(TextFormField, '0812 0000 0009'),
      '',
    );
    await tester.pumpAndSettle();
    await tester.drag(
      find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axis == Axis.vertical,
          )
          .last,
      const Offset(0, 4000),
    );
    await tester.pumpAndSettle();
    expect(onScreen(find.text('Identitas PB')), isTrue);
    await tester.tap(find.text('Simpan perubahan'));
    await tester.pumpAndSettle();
    expect(
      onScreen(find.textContaining('Isi nomor ponsel yang benar')),
      isTrue,
    );
    expect(c.read(manageProvider).pb!.manager.whatsapp, '6281200000009');
  });

  group('Serahkan PB', () {
    testWidgets('pilih orangnya, lalu kembali ke Beranda', (tester) async {
      final c = await open(tester, '/kelola/pengurus', ownPb: true);
      await tap(tester, find.text('Serahkan PB'));
      await tap(tester, find.text('Dimas Pratama'));
      expect(
        find.text('Serahkan PB Rajawali ke Dimas Pratama?'),
        findsOneWidget,
      );
      expect(
        find.text('Kamu tidak bisa mengubah data PB ini lagi.'),
        findsOneWidget,
      );
      await tap(tester, find.text('Serahkan'));
      expect(c.read(manageProvider).hasPb, isFalse);
      expect(c.read(routerProvider).state.matchedLocation, '/beranda');
      expect(
        find.text('PB Rajawali sekarang milik Dimas Pratama.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('belum ada calon: dijelaskan syaratnya', (tester) async {
      final fake = _Fake(const DeletionPlan());
      await open(tester, '/kelola/pengurus', service: fake, ownPb: true);
      await tap(tester, find.text('Serahkan PB'));
      expect(find.text('Belum ada member yang punya akun.'), findsOneWidget);
      expect(fake.transferred, isEmpty);
    });
  });

  testWidgets('PB-nya lepas selagi halaman pengurus terbuka', (tester) async {
    final c = await open(tester, '/kelola/profil', ownPb: true);
    c.read(manageProvider.notifier).dropPb(c.read(manageProvider).pb!.id);
    await tester.pumpAndSettle();
    expect(c.read(routerProvider).state.matchedLocation, '/beranda');
    expect(tester.takeException(), isNull);
  });

  testWidgets('nomor pengurus baru masih kosong: tidak membuka WhatsApp', (
    tester,
  ) async {
    final pb = (await const SeedPbRepository().fetchAll()).firstWhere(
      (p) => p.id == 'pb-smash-surabaya',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pbRepositoryProvider.overrideWithValue(
            _OnePb(
              copyPb(
                pb,
                manager: const PbManager(name: 'Pengurus baru', whatsapp: ''),
              ),
            ),
          ),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    await tester.pumpAndSettle();
    unawaited(c.read(routerProvider).push('/bantuan'));
    await tester.pumpAndSettle();
    await tap(tester, find.text(pb.name));
    expect(find.textContaining('belum mengisi nomor WhatsApp'), findsOneWidget);

    unawaited(c.read(routerProvider).push('/pb-ku/${pb.id}'));
    await tester.pumpAndSettle();
    expect(find.text('Tanya pengurus'), findsWidgets);
  });
}

class _OnePb implements PbRepository {
  const _OnePb(this.pb);

  final Pb pb;

  @override
  Future<List<Pb>> fetchAll() async => [pb];
}
