import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Picker palsu: tidak membuka kamera, langsung mengembalikan path contoh.
/// Berkasnya tidak ada, jadi layar menampilkan gambar cadangan.
class _FakePicker implements PhotoPicker {
  _FakePicker({this.fail = false});

  final bool fail;
  var _n = 0;

  @override
  Future<String?> pick(PhotoSource source) async {
    if (fail) throw Exception('akses ditolak');
    return '/foto-uji/${source.name}-${++_n}.jpg';
  }
}

const _pb = Pb(
  id: 'pb-milikku',
  name: 'PB Uji',
  venue: 'GOR Uji',
  district: 'Gubeng',
  area: 'Surabaya Timur',
  memberCount: 0,
  quota: 30,
  minLevel: Level.d,
  maxLevel: Level.b,
  memberTypes: {MemberType.tetap},
  feePerSession: 150000,
  sessions: [
    PbSession(
      weekday: 3,
      startHour: 19,
      startMinute: 0,
      endHour: 22,
      endMinute: 0,
      venue: 'GOR Uji',
    ),
  ],
  about: 'Santai',
  rules: [],
  manager: PbManager(name: 'Bryan Carlie', whatsapp: '6281234567890'),
  openForNewMembers: true,
  artSeed: 0,
);

void main() {
  Future<ProviderContainer> start(
    WidgetTester tester, {
    PhotoPicker? picker,
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          photoPickerProvider.overrideWithValue(picker ?? _FakePicker()),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    c.read(manageProvider.notifier).registerPb(_pb);
    await tester.pumpAndSettle();
    return c;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        150,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Tombol "Sampul" di kepala Profil PB.
  Finder coverButton() => find.ancestor(
    of: find.text('Sampul'),
    matching: find.byWidgetPredicate((w) => w is TextButton),
  );

  test('path foto lama dicari di folder app yang sekarang', () {
    expect(
      resolvePhotoPath('/app-lama/Documents/foto/1.jpg', '/app-baru/Documents'),
      // Pemisah folder mengikuti sistem (garis miring terbalik di Windows).
      p.join('/app-baru/Documents', 'foto', '1.jpg'),
    );
    expect(resolvePhotoPath('/lain/1.jpg', '/app-baru'), '/lain/1.jpg');
    expect(resolvePhotoPath('/x/foto/1.jpg', null), '/x/foto/1.jpg');
  });

  testWidgets('foto member ditambah lalu dihapus dengan konfirmasi', (
    tester,
  ) async {
    final c = await start(tester);
    c.read(routerProvider).go('/kelola/member');
    await tester.pumpAndSettle();
    c.read(routerProvider).push('/member/baru');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Tambah foto member'), findsOneWidget);

    await tap(tester, find.byTooltip('Tambah foto member'));
    expect(find.text('Hapus foto'), findsNothing);
    await tap(tester, find.text('Pilih dari galeri'));
    expect(find.byTooltip('Ubah foto member'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, 'Andi Pratama');
    await tap(tester, find.text('Simpan'));
    final andi = c.read(manageProvider).members.single;
    expect(andi.photoPath, '/foto-uji/gallery-1.jpg');

    // Hapus foto butuh konfirmasi.
    c.read(routerProvider).push('/member/${andi.id}');
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Ubah foto member'));
    await tap(tester, find.text('Hapus foto'));
    expect(find.text('Hapus foto ini?'), findsOneWidget);
    await tap(tester, find.text('Hapus foto'));
    expect(find.byTooltip('Tambah foto member'), findsOneWidget);
    await tap(tester, find.text('Simpan'));
    expect(c.read(manageProvider).members.single.photoPath, isNull);
  });

  testWidgets('foto PB dari profil muncul di galeri halaman PB', (
    tester,
  ) async {
    final c = await start(tester);
    c.read(routerProvider).go('/kelola/profil');
    await tester.pumpAndSettle();

    await tap(tester, find.byTooltip('Tambah foto'));
    await tap(tester, find.text('Ambil foto'));
    await tap(tester, find.byTooltip('Tambah foto'));
    await tap(tester, find.text('Pilih dari galeri'));
    // Penanda foto pertama di deretan foto; tombol di sampul juga "Sampul".
    expect(
      find.descendant(
        of: find.byType(PhotoStrip),
        matching: find.text('Sampul'),
      ),
      findsOneWidget,
    );

    await tap(tester, find.text('Simpan perubahan'));
    expect(c.read(manageProvider).pb!.photoPaths, [
      '/foto-uji/camera-1.jpg',
      '/foto-uji/gallery-2.jpg',
    ]);

    c.read(routerProvider).push('/pb/pb-milikku');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Galeri'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Galeri'), findsOneWidget);
  });

  testWidgets('akses foto ditolak memunculkan pesan cara memperbaiki', (
    tester,
  ) async {
    final c = await start(tester, picker: _FakePicker(fail: true));
    c.read(routerProvider).go('/kelola/member');
    await tester.pumpAndSettle();
    c.read(routerProvider).push('/member/baru');
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Tambah foto member'));
    await tap(tester, find.text('Ambil foto'));
    expect(
      find.textContaining('Izinkan akses kamera atau galeri'),
      findsOneWidget,
    );
    expect(find.byTooltip('Tambah foto member'), findsOneWidget);
  });

  testWidgets('form toko dengan sampul di layar kecil dan teks besar', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final c = await start(tester, size: const Size(320, 640));
    c.read(routerProvider).go('/daftar-toko');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Sampul'));
    await tap(tester, find.text('Pilih dari galeri'));
    expect(tester.takeException(), isNull);
    await tap(tester, find.text('Sampul'));
    expect(find.text('Hapus foto'), findsOneWidget);
  });

  testWidgets('pengurus membuka Ubah profil dari Detail PB lalu ganti sampul', (
    tester,
  ) async {
    final c = await start(tester);
    c.read(routerProvider).go('/pb/pb-milikku');
    await tester.pumpAndSettle();
    // Pengurus tidak diajak gabung ke PB-nya sendiri.
    expect(find.text('Gabung'), findsNothing);
    expect(find.text('Kelola PB'), findsOneWidget);
    await tap(tester, find.byTooltip('Ubah profil PB'));
    expect(coverButton(), findsOneWidget);

    await tap(tester, coverButton());
    await tap(tester, find.text('Pilih dari galeri'));
    await tap(tester, coverButton());
    await tap(tester, find.text('Ambil foto'));
    await tap(tester, find.text('Simpan perubahan'));
    // Ganti menimpa foto pertama, bukan menambah.
    expect(c.read(manageProvider).pb!.photoPaths, ['/foto-uji/camera-2.jpg']);

    if (find.byTooltip('Ubah profil PB').evaluate().isNotEmpty) {
      await tap(tester, find.byTooltip('Ubah profil PB'));
    }
    // Menghapus sampul lewat lembar yang sama, dan ditanya dulu.
    await tap(tester, coverButton());
    await tap(tester, find.text('Hapus foto'));
    expect(find.text('Hapus foto ini?'), findsOneWidget);
    await tap(tester, find.text('Hapus foto'));
    await tap(tester, coverButton());
    expect(find.text('Hapus foto'), findsNothing);
  });

  testWidgets('foto di formulir dihapus: yang di bawahnya diam di tempat', (
    tester,
  ) async {
    String? path = '/foto-uji/poster.jpg';
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildYbTheme(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => SingleChildScrollView(
                controller: scroll,
                child: Column(
                  children: [
                    const SizedBox(height: 600),
                    PhotoField(
                      path: path,
                      title: 'Poster lomba',
                      noun: 'poster',
                      addLabel: 'Tambah poster',
                      preview: const SizedBox(height: 400),
                      onChanged: (value) => setState(() => path = value),
                    ),
                    const Text('Nama lomba'),
                    const SizedBox(height: 1200),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    scroll.jumpTo(700);
    await tester.pump();
    final before = tester.getTopLeft(find.text('Nama lomba')).dy;
    await tester.tap(find.byTooltip('Hapus poster'));
    await tester.pump();
    expect(find.text('Tambah poster').hitTestable(), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Nama lomba')).dy,
      moreOrLessEquals(before, epsilon: 2),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batalkan'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Hapus poster'), findsOneWidget);
  });

  testWidgets('tombol Ubah profil tidak tampil di PB orang lain', (
    tester,
  ) async {
    final c = await start(tester);
    final other = (c.read(pbListProvider).value ?? const <Pb>[])
        .where((pb) => pb.id != 'pb-milikku')
        .firstOrNull;
    expect(other, isNotNull, reason: 'butuh PB contoh lain');
    if (other == null) return;
    c.read(routerProvider).go('/pb/${other.id}');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Ubah profil PB'), findsNothing);
  });

  testWidgets('Detail PB dan sampul profil di layar kecil dan teks besar', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final c = await start(tester, size: const Size(320, 640));
    c.read(routerProvider).go('/pb/pb-milikku');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Ubah profil PB'), findsOneWidget);
    c.read(routerProvider).go('/kelola/profil');
    await tester.pumpAndSettle();
    expect(coverButton(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
