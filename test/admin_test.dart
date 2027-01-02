import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/data/photo_upload.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/admin/pages/article_form_page.dart';
import 'package:yukbadmin/features/admin/state/admin_providers.dart';
import 'package:yukbadmin/features/content/data/content_models.dart';
import 'package:yukbadmin/features/content/data/fact_gallery.dart';
import 'package:yukbadmin/features/content/state/content_providers.dart';
import 'package:yukbadmin/features/content/widgets/article_art.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

void main() {
  Future<ProviderContainer> start(
    WidgetTester tester, {
    bool admin = true,
    Size size = const Size(390, 844),
    PhotoUploader? uploader,
    FactGallery? gallery,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (admin) adminEmailsProvider.overrideWithValue({'bryan@contoh.id'}),
          photoPickerProvider.overrideWithValue(const _LegendPicker()),
          if (uploader != null)
            photoUploaderProvider.overrideWithValue(uploader),
          factGalleryProvider.overrideWithValue(gallery ?? _Gallery()),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    await tester.pumpAndSettle();
    return c;
  }

  String location(ProviderContainer c) =>
      c.read(routerProvider).routerDelegate.currentConfiguration.uri.path;

  /// Isian di halaman formulir, yang tampil seperti hasilnya.
  Finder field(String label) => find.descendant(
    of: find.byKey(ValueKey(label)),
    matching: find.byType(TextField),
  );

  /// Isian di lembar satu poin atau jenis.
  Finder itemField(String label) => find.descendant(
    of: find.widgetWithText(LabeledField, label),
    matching: find.byType(TextFormField),
  );

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('bukan admin: tidak ada peran Admin dan rute admin ditolak', (
    tester,
  ) async {
    final c = await start(tester, admin: false);
    c.read(routerProvider).go('/akun');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(YbListRow, 'Admin'), findsNothing);

    c.read(routerProvider).go('/admin/konten');
    await tester.pumpAndSettle();
    expect(location(c), '/beranda');
  });

  testWidgets('admin beralih ke mode Admin dari Akun', (tester) async {
    final c = await start(tester);
    c.read(routerProvider).go('/akun');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('^Ganti mode')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(MenuItemButton),
        matching: find.text('Admin'),
      ),
    );
    await tester.pumpAndSettle();
    expect(location(c), '/admin/akun');
    await tester.tap(find.text('Konten'));
    await tester.pumpAndSettle();
    expect(location(c), '/admin/konten');
    expect(find.textContaining(RegExp(r'^Tips Legenda \d+$')), findsOneWidget);
  });

  testWidgets('admin menulis tips baru lalu terbit', (tester) async {
    final c = await start(tester);
    c.read(routerProvider).go('/admin/konten');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tulis'));
    await tester.pumpAndSettle();
    expect(find.text('Tulis tips legenda'), findsOneWidget);

    await tester.tap(find.text('Pilih topik'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mental').last);
    await tester.pumpAndSettle();
    await tester.enterText(field('Judul'), 'Fokus satu poin');
    await tester.enterText(field('Ringkasan'), 'Lupakan poin yang lewat.');
    await tester.enterText(field('Isi'), 'Tarik napas, lalu rencanakan.');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terbitkan'));
    await tester.pumpAndSettle();

    final list = c.read(articlesProvider).value!;
    expect(list.where((a) => a.title == 'Fokus satu poin'), hasLength(1));
    expect(location(c), '/admin/konten');
  });

  testWidgets('foto legenda tanpa asal foto: pesan terlihat, lalu tersimpan', (
    tester,
  ) async {
    final c = await start(tester);
    await c.read(articlesProvider.future);
    c.read(routerProvider).push('/admin/konten/a-1');
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Tambah foto legenda'));
    await tester.tap(find.text('Pilih dari galeri'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    // Isian asal foto digulir ke atas tombol, pesannya bisa dibaca.
    final error = find.textContaining('Isi asal fotonya');
    expect(error, findsOneWidget);
    expect(error.hitTestable(), findsOneWidget);
    expect(c.read(articlesProvider).value!.first.photoPath, isNull);

    await tester.enterText(field('Asal foto'), 'Foto: PBSI');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    final saved = c
        .read(articlesProvider)
        .value!
        .firstWhere((a) => a.id == 'a-1');
    expect(saved.photoPath, '/tmp/legenda-uji.jpg');
    expect(saved.photoCredit, 'Foto: PBSI');
  });

  Future<void> fillFact(WidgetTester tester) async {
    await tester.tap(find.text('Pilih topik'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Raket').last);
    await tester.pumpAndSettle();
    await tester.enterText(field('Judul'), 'Macam-macam raket');
    await tester.enterText(field('Ringkasan'), 'Tiga jenis keseimbangan.');
    await tester.enterText(field('Isi'), 'Keseimbangan menentukan rasa.');
    await tester.pumpAndSettle();
  }

  Future<void> pickFromGallery(WidgetTester tester, Finder button) async {
    await tapVisible(tester, button);
    await tester.tap(find.text('Pilih dari galeri'));
    await tester.pumpAndSettle();
  }

  /// Foto sendiri untuk sebuah jenis, lewat galeri gambarnya.
  Future<void> ownPicture(WidgetTester tester, Finder button) async {
    await tapVisible(tester, button);
    await tester.tap(find.text('Pakai foto sendiri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pilih dari galeri'));
    await tester.pumpAndSettle();
  }

  Article saved(ProviderContainer c, String id) =>
      c.read(articlesProvider).value!.firstWhere((a) => a.id == id);

  /// Menutup lembar poin atau jenis dengan isinya.
  Future<void> doneItem(WidgetTester tester) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Selesai'));
    await tester.pumpAndSettle();
  }

  testWidgets('poin tips: kosong dari awal, gambarnya hanya unggahan sendiri', (
    tester,
  ) async {
    final c = await start(tester);
    await c.read(articlesProvider.future);
    c.read(routerProvider).push('/admin/konten/a-1');
    await tester.pumpAndSettle();
    expect(saved(c, 'a-1').items.map((i) => i.imagePath), everyElement(isNull));

    // Langsung ke kamera atau galeri HP, tanpa pilihan gambar siap pakai.
    final name = saved(c, 'a-1').items.first.name;
    await tapVisible(tester, find.text(name));
    expect(find.text('Poin 1'), findsOneWidget);
    await pickFromGallery(tester, find.text('Tambah gambar'));
    expect(find.byType(ArticlePicture), findsOneWidget);
    await tapVisible(tester, find.byTooltip('Hapus gambar'));
    expect(find.text('Tambah gambar'), findsOneWidget);
    // Pesannya di atas lembar, jadi bisa ditekan.
    await tester.tap(find.text('Batalkan'));
    await tester.pumpAndSettle();
    await doneItem(tester);
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(saved(c, 'a-1').items.map((i) => i.imagePath), [
      '/tmp/legenda-uji.jpg',
      null,
      null,
    ]);
  });

  Future<ProviderContainer> newKind(
    WidgetTester tester, {
    FactGallery? gallery,
    PhotoUploader? uploader,
  }) async {
    final c = await start(tester, gallery: gallery, uploader: uploader);
    await c.read(articlesProvider.future);
    c.read(routerProvider).push('/admin/konten/baru?jenis=edukasi');
    await tester.pumpAndSettle();
    await fillFact(tester);
    await tapVisible(tester, find.text('Tambah jenis'));
    await tester.enterText(itemField('Nama jenis'), 'Head heavy');
    await tester.pumpAndSettle();
    return c;
  }

  testWidgets('Tahukah Kamu?: jenis wajib bergambar, cukup pilih di galeri', (
    tester,
  ) async {
    final uploader = _Uploader();
    final c = await newKind(tester, uploader: uploader);
    // Lembarnya menahan jenis yang belum bergambar.
    await doneItem(tester);
    final error = find.textContaining('Pilih gambarnya');
    expect(error.hitTestable(), findsOneWidget);

    await tapVisible(tester, find.text('Pilih gambar'));
    expect(find.bySemanticsLabel('Kendur'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Kepala berat'));
    await tester.pumpAndSettle();
    expect(error, findsNothing);
    // Wajib ada, jadi hanya bisa diganti.
    expect(find.byTooltip('Hapus gambar'), findsNothing);
    await tapVisible(tester, find.text('Ganti gambar'));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Kepala berat').last),
      isSemantics(isSelected: true, isButton: true),
    );
    await tester.tapAt(const Offset(195, 30));
    await tester.pumpAndSettle();

    await doneItem(tester);
    await tester.tap(find.text('Terbitkan'));
    await tester.pumpAndSettle();
    final a = c
        .read(articlesProvider)
        .value!
        .firstWhere((a) => a.title == 'Macam-macam raket');
    expect(a.items.single.imagePath, articleArt('kepala-berat'));
    expect(uploader.sent, isEmpty);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('gambar jenis: tombolnya di samping, Reset ke gambar awal', (
      tester,
    ) async {
      final c = await start(tester, size: const Size(360, 800));
      final fact = (await c.read(articlesProvider.future))
          .firstWhere((a) => a.items.firstOrNull?.name == 'Head heavy');
      c.read(routerProvider).push('/admin/konten/${fact.id}');
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Head heavy'));
      Finder kind(Finder f) =>
          find.descendant(of: find.byType(ArticleItemSheet), matching: f);
      final change = kind(find.widgetWithText(OutlinedButton, 'Ganti gambar'));
      final reset = kind(find.widgetWithText(TextButton, 'Reset'));
      String shown() =>
          tester.widget<ArticlePicture>(kind(find.byType(ArticlePicture))).path;
      bool active() => tester.widget<TextButton>(reset).onPressed != null;

      await tester.ensureVisible(change);
      await tester.pumpAndSettle();
      final picture = tester.getRect(kind(find.byType(ArticlePicture)));
      expect(tester.getRect(change).left, greaterThan(picture.right));
      expect(
        tester.getRect(reset).top,
        greaterThanOrEqualTo(tester.getRect(change).bottom),
      );
      final least = platform == TargetPlatform.iOS ? 44.0 : 48.0;
      expect(tester.getSize(change).height, greaterThanOrEqualTo(least));
      expect(tester.getSize(reset).height, greaterThanOrEqualTo(least));

      // Belum ada yang diganti, jadi belum ada yang dikembalikan.
      expect(shown(), articleArt('kepala-berat'));
      expect(active(), isFalse);
      await tapVisible(tester, change);
      await tester.tap(find.bySemanticsLabel('Kendur'));
      await tester.pumpAndSettle();
      expect(shown(), articleArt('kendur'));
      expect(active(), isTrue);
      await tapVisible(tester, reset);
      expect(shown(), articleArt('kepala-berat'));
      expect(active(), isFalse);
    }, variant: TargetPlatformVariant.only(platform));
  }

  testWidgets('gambar jenis baru: Reset mengosongkan pilihannya', (
    tester,
  ) async {
    await newKind(tester);
    await tapVisible(tester, find.text('Pilih gambar'));
    await tester.tap(find.bySemanticsLabel('Kendur'));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Reset'));
    expect(find.text('Pilih gambar'), findsOneWidget);
    expect(find.byType(ArticlePicture), findsNothing);
  });

  testWidgets('Tahukah Kamu?: foto sendiri diunggah', (tester) async {
    final uploader = _Uploader();
    await newKind(tester, uploader: uploader);
    await ownPicture(tester, find.text('Pilih gambar'));
    await doneItem(tester);
    await tester.tap(find.text('Terbitkan'));
    await tester.pumpAndSettle();
    expect(uploader.sent, ['artikel-media/fakta/legenda-uji.jpg']);
  });

  testWidgets('galeri gagal dimuat bisa dicoba lagi', (tester) async {
    final gallery = _Gallery()..offline = true;
    await newKind(tester, gallery: gallery);
    await tapVisible(tester, find.text('Pilih gambar'));
    expect(find.text('Galeri gagal dimuat'), findsOneWidget);
    expect(find.text('Pakai foto sendiri'), findsOneWidget);
    gallery.offline = false;
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Kendur'), findsOneWidget);
  });

  testWidgets('galeri kosong: tetap bisa memakai foto sendiri', (tester) async {
    await newKind(tester, gallery: _Gallery(const []));
    await tapVisible(tester, find.text('Pilih gambar'));
    expect(find.text('Galerinya masih kosong'), findsOneWidget);
    expect(find.text('Pakai foto sendiri'), findsOneWidget);
  });

  testWidgets('tips baru: poin ditulis satu-satu, gambarnya boleh kosong', (
    tester,
  ) async {
    final c = await start(tester);
    await c.read(articlesProvider.future);
    c.read(routerProvider).push('/admin/konten/baru');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pilih topik'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mental').last);
    await tester.pumpAndSettle();
    await tester.enterText(field('Judul'), 'Fokus satu poin');
    await tester.enterText(field('Ringkasan'), 'Lupakan poin yang lewat.');
    await tester.enterText(field('Isi'), 'Tarik napas, lalu rencanakan.');
    await tester.enterText(field('Judul daftar poin'), '2 cara tetap tenang');
    await tapVisible(tester, find.text('Tambah poin'));
    await doneItem(tester);
    expect(find.textContaining('Isi judul poinnya'), findsOneWidget);
    await tester.enterText(itemField('Judul poin'), 'Napas');
    await doneItem(tester);
    await tapVisible(tester, find.text('Tambah poin'));
    await tester.enterText(itemField('Judul poin'), 'Lihat');
    await tester.enterText(itemField('Penjelasan'), 'Lihat senarmu.');
    await doneItem(tester);
    await tester.tap(find.text('Terbitkan'));
    await tester.pumpAndSettle();
    final a = c
        .read(articlesProvider)
        .value!
        .firstWhere((a) => a.title == 'Fokus satu poin');
    expect(a.itemsTitle, '2 cara tetap tenang');
    expect(a.items.map((i) => i.name), ['Napas', 'Lihat']);
    expect(a.items.map((i) => i.description), [null, 'Lihat senarmu.']);
    expect(a.items.map((i) => i.imagePath), [null, null]);
  });

  testWidgets('admin menambah sampul dan jenis lalu tersimpan', (tester) async {
    final c = await start(tester);
    await c.read(articlesProvider.future);
    c.read(routerProvider).push('/admin/konten/baru?jenis=edukasi');
    await tester.pumpAndSettle();
    await fillFact(tester);
    await pickFromGallery(tester, find.text('Tambah sampul'));
    await tester.enterText(field('Judul daftar'), 'Macam-macam raket');
    await tapVisible(tester, find.text('Tambah jenis'));
    await tester.enterText(itemField('Nama jenis'), 'Head heavy');
    await tester.pumpAndSettle();
    await ownPicture(tester, find.text('Pilih gambar'));
    await doneItem(tester);
    await tester.tap(find.text('Terbitkan'));
    await tester.pumpAndSettle();

    final saved = c
        .read(articlesProvider)
        .value!
        .firstWhere((a) => a.title == 'Macam-macam raket');
    expect(saved.coverPath, '/tmp/legenda-uji.jpg');
    expect(saved.itemsTitle, 'Macam-macam raket');
    expect(saved.items.single.name, 'Head heavy');
    expect(saved.items.single.imagePath, '/tmp/legenda-uji.jpg');
  });

  testWidgets('nama jenis kosong ditolak', (tester) async {
    final c = await start(tester);
    final before = (await c.read(articlesProvider.future)).length;
    c.read(routerProvider).push('/admin/konten/baru?jenis=edukasi');
    await tester.pumpAndSettle();
    await fillFact(tester);
    await tapVisible(tester, find.text('Tambah jenis'));
    await doneItem(tester);
    final error = find.textContaining('Isi nama jenisnya');
    // Boleh turun baris, supaya contohnya tidak terpotong.
    expect(tester.renderObject<RenderParagraph>(error).maxLines, 3);
    expect(error, findsOneWidget);
    expect(error.hitTestable(), findsOneWidget);
    expect(c.read(articlesProvider).value!.length, before);
  });

  testWidgets('hapus jenis minta konfirmasi', (tester) async {
    await start(tester);
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(routerProvider).push('/admin/konten/baru?jenis=edukasi');
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Tambah jenis'));
    await tester.enterText(itemField('Nama jenis'), 'Head heavy');
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Pilih gambar'));
    await tester.tap(find.bySemanticsLabel('Kendur'));
    await tester.pumpAndSettle();
    await doneItem(tester);

    await tapVisible(tester, find.text('Head heavy'));
    await tapVisible(tester, find.text('Hapus jenis'));
    expect(find.text('Hapus jenis ini?'), findsOneWidget);
    await tester.tap(find.text('Hapus').last);
    await tester.pumpAndSettle();
    expect(find.text('Head heavy'), findsNothing);
    expect(itemField('Nama jenis'), findsNothing);
  });

  testWidgets('ganti ke Tips tidak membawa sampul dan jenis', (tester) async {
    final c = await start(tester);
    await c.read(articlesProvider.future);
    c.read(routerProvider).push('/admin/konten/baru?jenis=edukasi');
    await tester.pumpAndSettle();
    await pickFromGallery(tester, find.text('Tambah sampul'));
    await tapVisible(tester, find.text('Tambah jenis'));
    await tester.enterText(itemField('Nama jenis'), 'Head heavy');
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Pilih gambar'));
    await tester.tap(find.bySemanticsLabel('Kendur'));
    await tester.pumpAndSettle();
    await doneItem(tester);
    await tapVisible(tester, find.text('Tips Legenda'));
    await tester.tap(find.text('Pilih topik'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mental').last);
    await tester.pumpAndSettle();
    await tester.enterText(field('Judul'), 'Fokus satu poin');
    await tester.enterText(field('Ringkasan'), 'Lupakan poin yang lewat.');
    await tester.enterText(field('Isi'), 'Tarik napas.');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terbitkan'));
    await tester.pumpAndSettle();
    final saved = c
        .read(articlesProvider)
        .value!
        .firstWhere((a) => a.title == 'Fokus satu poin');
    expect(saved.coverPath, isNull);
    expect(saved.items, isEmpty);
  });

  testWidgets('form Tahukah Kamu? di layar kecil dan teks besar', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final c = await start(tester, size: const Size(320, 640));
    c.read(routerProvider).push('/admin/konten/baru?jenis=edukasi');
    await tester.pumpAndSettle();
    await pickFromGallery(tester, find.text('Tambah sampul'));
    await tapVisible(tester, find.text('Tambah jenis'));
    await ownPicture(tester, find.text('Pilih gambar'));
    // Tidak muat di samping gambarnya, jadi tombolnya ada di bawah.
    expect(
      tester.getTopLeft(find.text('Ganti gambar')).dy,
      greaterThan(tester.getBottomLeft(find.byType(ArticlePicture)).dy),
    );
    await tapVisible(tester, find.text('Ganti gambar'));
    expect(tester.takeException(), isNull);
    await tester.tap(find.bySemanticsLabel('Kepala berat'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('formulir menolak isian kosong dan sumber setengah', (
    tester,
  ) async {
    final c = await start(tester);
    final before = (await c.read(articlesProvider.future)).length;
    c.read(routerProvider).push('/admin/konten/baru?jenis=edukasi');
    await tester.pumpAndSettle();
    expect(find.text('Tulis artikel Tahukah Kamu?'), findsOneWidget);

    await tester.tap(find.text('Terbitkan'));
    await tester.pumpAndSettle();
    expect(find.text('Pilih topiknya.'), findsOneWidget);
    expect(find.text('Isi judulnya.'), findsOneWidget);

    await tester.ensureVisible(field('Nama sumber'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Nama sumber'), 'Media Contoh');
    await tester.pumpAndSettle();
    expect(find.textContaining('Isi tautan sumbernya'), findsOneWidget);

    await tester.enterText(field('Tautan sumber'), 'contoh.id');
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Tautan harus diawali https://'),
      findsOneWidget,
    );
    expect(c.read(articlesProvider).value!.length, before);
  });

  testWidgets('turunkan, tayangkan lagi, lalu hapus artikel', (tester) async {
    final c = await start(tester);
    final first = (await c.read(articlesProvider.future)).first;
    c.read(routerProvider).go('/admin/konten');
    await tester.pumpAndSettle();
    c.read(routerProvider).push('/admin/konten/${first.id}');
    await tester.pumpAndSettle();

    await tapVisible(tester, find.text('Turunkan dari app'));
    expect(find.text('Turunkan artikel?'), findsOneWidget);
    await tester.tap(find.text('Turunkan').last);
    await tester.pumpAndSettle();
    expect(c.read(articleByIdProvider(first.id)).value!.hidden, isTrue);
    expect(find.textContaining('Sedang diturunkan'), findsOneWidget);

    await tapVisible(tester, find.text('Tayangkan lagi'));
    expect(c.read(articleByIdProvider(first.id)).value!.hidden, isFalse);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Hapus artikel'));
    await tester.pumpAndSettle();
    expect(find.text('Hapus artikel?'), findsOneWidget);
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(c.read(articleByIdProvider(first.id)).value, isNull);
    expect(location(c), '/admin/konten');
  });

  testWidgets('pratinjau: kartu, artikel, lalu simpan dari sana', (
    tester,
  ) async {
    final c = await start(tester);
    final first = (await c.read(articlesProvider.future)).first;
    c.read(routerProvider).go('/admin/konten');
    await tester.pumpAndSettle();
    c.read(routerProvider).push('/admin/konten/${first.id}');
    await tester.pumpAndSettle();
    await tester.enterText(field('Judul'), 'Judul yang baru');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pratinjau'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Begini tampilannya', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Judul yang baru').hitTestable(), findsNothing);
    expect(find.text('Judul yang baru'), findsOneWidget);
    await tester.tap(find.text('Artikel'));
    await tester.pumpAndSettle();
    expect(find.text('Judul yang baru'), findsOneWidget);

    // Kembali mengubah: tulisannya masih ada dan belum tersimpan.
    await tester.tap(find.text('Ubah lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Judul yang baru'), findsOneWidget);
    expect(saved(c, first.id).title, first.title);

    await tester.tap(find.text('Pratinjau'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(saved(c, first.id).title, 'Judul yang baru');
    expect(location(c), '/admin/konten');
  });

  testWidgets('pratinjau menunggu isian wajib', (tester) async {
    final c = await start(tester);
    c.read(routerProvider).push('/admin/konten/baru');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pratinjau'));
    await tester.pumpAndSettle();
    expect(find.text('Isi judulnya.'), findsOneWidget);
    expect(find.text('Ubah lagi'), findsNothing);
  });

  testWidgets('layar kecil dan teks besar: Konten dan formulir', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final c = await start(tester, size: const Size(320, 640));
    c.read(routerProvider).go('/admin/konten');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    c.read(routerProvider).push('/admin/konten/baru');
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    c.read(routerProvider).go('/admin/akun');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

class _Gallery implements FactGallery {
  _Gallery([this.list = const ['kepala-berat', 'kendur']]);
  List<String> list;
  bool offline = false;

  @override
  Future<List<String>> names() async =>
      offline ? throw Exception('tanpa internet') : list;

  @override
  String? url(String name) => null;
}

class _Uploader implements PhotoUploader {
  final sent = <String>[];

  @override
  Future<String> upload({
    required String bucket,
    required String folder,
    required String localPath,
  }) async {
    final file = localPath.split('/').last;
    sent.add('$bucket/$folder/$file');
    return 'https://cdn.uji/$file';
  }
}

class _LegendPicker implements PhotoPicker {
  const _LegendPicker();

  @override
  Future<String?> pick(PhotoSource source) async => '/tmp/legenda-uji.jpg';
}
