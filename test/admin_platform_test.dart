import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/platform.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/app/theme_mode.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/admin/state/admin_providers.dart';
import 'package:yukbadmin/features/competition/data/competition_models.dart';
import 'package:yukbadmin/features/competition/data/competition_repository.dart';
import 'package:yukbadmin/features/competition/state/competition_providers.dart';
import 'package:yukbadmin/features/content/data/content_models.dart';
import 'package:yukbadmin/features/content/data/content_repository.dart';
import 'package:yukbadmin/features/content/state/content_providers.dart';
import 'package:yukbadmin/features/gear/data/gear_models.dart';
import 'package:yukbadmin/features/gear/data/gear_repository.dart';
import 'package:yukbadmin/features/gear/state/gear_providers.dart';
import 'package:yukbadmin/features/manage/pages/location_field.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

import 'test_helpers.dart';

final _now = DateTime(2026, 12, 2, 10);

final _both = TargetPlatformVariant({
  TargetPlatform.iOS,
  TargetPlatform.android,
});

const _shop = Shop(
  id: 'toko-uji',
  name: 'Toko Uji Grip',
  address: 'Jl. Uji No. 1, Surabaya',
  district: 'Gubeng',
  whatsapp: '6282199990000',
  hours: 'Setiap hari 09.00–21.00',
  description: '',
);

final _lomba = Competition(
  id: 'lomba-uji',
  title: 'Uji Open',
  organizer: 'Panitia Uji',
  city: 'Surabaya',
  venue: 'GOR Uji',
  startDate: DateTime(2026, 12, 20),
  endDate: DateTime(2026, 12, 21),
  registrationDeadline: DateTime(2026, 12, 15),
  categories: 'Ganda putra',
  entryFee: 100000,
  contactWhatsapp: '6281234567890',
  status: CompetitionStatus.tayang,
  createdBy: 'orang-lain',
  createdAt: DateTime(2026, 12),
  posterPath: '/tmp/poster-uji.jpg',
);

final _artikel = Article(
  id: 'artikel-uji',
  topic: ArticleTopic.of(ArticleKind.edukasi).first,
  title: 'Artikel Uji',
  summary: 'Ringkasan uji.',
  body: 'Isi uji.',
  publishedAt: DateTime(2026, 12),
);

/// Data awal di memori yang pengambilannya bisa dibuat gagal.
class _Lomba implements CompetitionRepository {
  _Lomba(this.list);

  List<Competition> list;
  Object? error;

  @override
  Future<List<Competition>> fetchAll() async =>
      error == null ? list : throw error!;

  @override
  Future<Competition> save(Competition c) async => c;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Artikel implements ContentRepository {
  _Artikel(this.list);

  List<Article> list;
  Object? error;

  @override
  Future<List<Article>> fetchAll() async => error == null ? list : throw error!;

  @override
  Future<Article> save(Article article) async => article;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _BrokenProducts extends SeedGearRepository {
  const _BrokenProducts();

  @override
  Future<List<Product>> fetchProducts() async => throw StateError('putus');
}

class _Picker implements PhotoPicker {
  const _Picker();

  @override
  Future<String?> pick(PhotoSource source) async => '/tmp/foto-uji.jpg';
}

/// Isian di formulir artikel, yang tampil seperti hasilnya.
Finder draft(String label) => find.descendant(
  of: find.byKey(ValueKey(label)),
  matching: find.byType(TextField),
);

void main() {
  Future<ProviderContainer> start(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
    _Lomba? lomba,
    _Artikel? artikel,
    GearRepository? gear,
    Future<bool>? admin,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          nowProvider.overrideWithValue(() => _now),
          adminEmailsProvider.overrideWithValue({'bryan@contoh.id'}),
          geocodingProvider.overrideWithValue(const FakeGeocoding()),
          photoPickerProvider.overrideWithValue(const _Picker()),
          competitionRepositoryProvider.overrideWithValue(
            lomba ?? _Lomba([_lomba]),
          ),
          contentRepositoryProvider.overrideWithValue(
            artikel ?? _Artikel([_artikel]),
          ),
          if (gear != null) gearRepositoryProvider.overrideWithValue(gear),
          if (admin != null) isAdminProvider.overrideWith((_) => admin),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    await tester.pumpAndSettle();
    if (admin == null) await c.read(isAdminProvider.future);
    return c;
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.descendant(
    of: find.widgetWithText(LabeledField, label),
    matching: find.byType(TextFormField),
  );

  Future<void> type(WidgetTester tester, String label, String text) async {
    await tester.ensureVisible(field(label));
    await tester.pumpAndSettle();
    await tester.enterText(field(label), text);
    await tester.pumpAndSettle();
  }

  Future<void> systemBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  const question = 'Buang perubahan?';

  Future<void> open(
    WidgetTester tester,
    ProviderContainer c,
    String route,
  ) async {
    c.read(routerProvider).push(route);
    await tester.pumpAndSettle();
  }

  group('isian tidak hilang diam-diam', () {
    testWidgets('lomba: hanya bertanya setelah diubah', (tester) async {
      final c = await start(tester);
      const route = '/admin/lomba/lomba-uji';
      await open(tester, c, route);
      expect(find.text('Simpan'), findsOneWidget);
      await systemBack(tester);
      expect(find.text(question), findsNothing);
      expect(find.text('Simpan'), findsNothing);

      // Kategori, poster, dan teks sama-sama dihitung perubahan.
      for (final change in <Future<void> Function()>[
        () => tapVisible(tester, find.byTooltip('Hapus Ganda putra')),
        () async {
          await tapVisible(tester, find.text('Ganti poster'));
          await tester.tap(find.text('Pilih dari galeri'));
          await tester.pumpAndSettle();
        },
        () => type(tester, 'Nama lomba', 'Uji Open 2'),
      ]) {
        await open(tester, c, route);
        await change();
        await systemBack(tester);
        expect(find.text(question), findsOneWidget);
        await tester.tap(find.text('Buang'));
        await tester.pumpAndSettle();
        expect(find.text('Simpan'), findsNothing);
      }

      await open(tester, c, route);
      await type(tester, 'Nama lomba', 'Uji Open 2');
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text(question), findsNothing);
      expect(find.text('Simpan'), findsNothing);
      expect(
        c.read(competitionByIdProvider('lomba-uji')).value!.title,
        'Uji Open 2',
      );
    }, variant: _both);

    testWidgets('artikel: hanya bertanya setelah diubah', (tester) async {
      final c = await start(tester);
      const route = '/admin/konten/artikel-uji';
      await open(tester, c, route);
      expect(find.text('Simpan'), findsOneWidget);
      await systemBack(tester);
      expect(find.text(question), findsNothing);
      expect(find.text('Simpan'), findsNothing);

      for (final change in <Future<void> Function()>[
        () => tester.enterText(draft('Ringkasan'), 'Ringkasan lain'),
        () async {
          await tapVisible(tester, find.text('Tambah sampul'));
          await tester.tap(find.text('Pilih dari galeri'));
          await tester.pumpAndSettle();
        },
        () => tester.enterText(draft('Judul'), 'Artikel Uji 2'),
      ]) {
        await open(tester, c, route);
        await change();
        await tester.pumpAndSettle();
        await systemBack(tester);
        expect(find.text(question), findsOneWidget);
        await tester.tap(find.text('Buang'));
        await tester.pumpAndSettle();
        expect(find.text('Simpan'), findsNothing);
      }

      // Lembar jenis bertanya sendiri, lalu formulirnya masih utuh.
      await open(tester, c, route);
      await tapVisible(tester, find.text('Tambah jenis'));
      await tester.enterText(find.byType(TextFormField).first, 'Even');
      await tester.pumpAndSettle();
      await systemBack(tester);
      expect(find.text(question), findsOneWidget);
      await tester.tap(find.text('Buang'));
      await tester.pumpAndSettle();
      expect(find.text('Selesai'), findsNothing);
      expect(find.text('Even'), findsNothing);
      expect(find.text('Simpan'), findsOneWidget);

      await tester.enterText(draft('Judul'), 'Artikel Uji 2');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text(question), findsNothing);
      expect(
        c.read(articleByIdProvider('artikel-uji')).value!.title,
        'Artikel Uji 2',
      );
    }, variant: _both);

    testWidgets('lembar Kirim penawaran', (tester) async {
      final c = await start(tester);
      await c.read(ownShopProvider.notifier).register(_shop);
      await open(tester, c, '/admin/toko/toko-uji');
      await tapVisible(tester, find.text('Kirim penawaran'));
      expect(find.byType(ChoiceChip), findsNothing);
      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();
      expect(find.text(question), findsNothing);
      expect(find.text('Lama'), findsNothing);

      await tapVisible(tester, find.text('Kirim penawaran'));
      await tapVisible(tester, find.widgetWithText(YbChoiceChip, '3 bulan'));
      await systemBack(tester);
      expect(find.text(question), findsOneWidget);
      await tester.tap(find.text('Lanjut mengedit'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Kirim penawaran').last);
      expect(find.text(question), findsNothing);
      expect(c.read(ownShopProvider).openOffer!.months, 3);
    }, variant: _both);
  });

  testWidgets('menyimpan setelah "Turunkan" tidak menayangkannya lagi', (
    tester,
  ) async {
    final c = await start(tester);
    Future<void> takeDownThenSave(
      String route,
      Finder button,
      Finder name,
    ) async {
      await open(tester, c, route);
      await tapVisible(tester, button);
      await tester.tap(find.text('Turunkan').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(name);
      await tester.enterText(name, 'Judul baru');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Simpan'), findsNothing);
    }

    await takeDownThenSave(
      '/admin/lomba/lomba-uji',
      find.widgetWithText(OutlinedButton, 'Turunkan'),
      find.descendant(
        of: find.widgetWithText(LabeledField, 'Nama lomba'),
        matching: find.byType(TextFormField),
      ),
    );
    final lomba = c.read(competitionByIdProvider('lomba-uji')).value!;
    expect(lomba.title, 'Judul baru');
    expect(lomba.status, CompetitionStatus.diturunkan);

    await takeDownThenSave(
      '/admin/konten/artikel-uji',
      find.text('Turunkan dari app'),
      draft('Judul'),
    );
    final artikel = c.read(articleByIdProvider('artikel-uji')).value!;
    expect(artikel.title, 'Judul baru');
    expect(artikel.hidden, isTrue);
  });

  testWidgets('alasan penolakan memakai dialog sesuai platform', (
    tester,
  ) async {
    final c = await start(tester);
    await c.read(ownShopProvider.notifier).register(_shop);
    await open(tester, c, '/admin/toko/toko-uji');
    await tapVisible(tester, find.text('Tolak pengajuan'));
    expect(find.byType(YbAlertCard), findsOneWidget);
    expect(find.byType(AlertDialog), ybIos ? findsNothing : findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Tolak'));
    await tester.pumpAndSettle();
    expect(find.text('Tulis alasannya supaya bisa diperbaiki.'), findsOne);
    await tester.enterText(find.byType(TextField).last, 'Alamat belum jelas');
    await tester.pumpAndSettle();
    await systemBack(tester);
    expect(find.text(question), findsOneWidget);
    await tester.tap(find.text('Lanjut mengedit'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Tolak'));
    await tester.pumpAndSettle();
    expect(c.read(ownShopProvider).shop!.reviewNote, 'Alamat belum jelas');
  }, variant: _both);

  testWidgets('batalkan pengajuan lomba: kedua tombolnya jelas', (
    tester,
  ) async {
    final mine = Competition(
      id: 'lomba-uji',
      title: _lomba.title,
      organizer: _lomba.organizer,
      city: _lomba.city,
      venue: _lomba.venue,
      startDate: _lomba.startDate,
      endDate: _lomba.endDate,
      registrationDeadline: _lomba.registrationDeadline,
      categories: _lomba.categories,
      entryFee: 0,
      contactWhatsapp: _lomba.contactWhatsapp,
      status: CompetitionStatus.menungguTinjauan,
      createdBy: 'bryan@contoh.id',
      createdAt: _lomba.createdAt,
    );
    // Bukan admin: admin melihat kartu tinjauan, bukan status pengajuan.
    final c = await start(
      tester,
      lomba: _Lomba([mine]),
      admin: Future.value(false),
    );
    await open(tester, c, '/info-lomba/lomba-uji');
    await tapVisible(tester, find.text('Batalkan pengajuan'));
    expect(find.text('Ya'), findsNothing);
    expect(find.text('Batal'), findsNothing);
    expect(find.text('Tetap ajukan'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Batalkan pengajuan'), findsWidgets);
    await tester.tap(find.text('Tetap ajukan'));
    await tester.pumpAndSettle();
    expect(find.text('Sedang ditinjau'), findsOneWidget);
  }, variant: _both);

  group('gagal memuat bukan berarti dihapus', () {
    testWidgets('ubah lomba', (tester) async {
      final repo = _Lomba([_lomba])..error = StateError('putus');
      final c = await start(tester, lomba: repo);
      await open(tester, c, '/admin/lomba/lomba-uji');
      expect(find.text('Internet terputus'), findsOneWidget);
      expect(find.text('Lomba tidak ditemukan'), findsNothing);
      repo.error = null;
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Uji Open'), findsNWidgets(2));
      expect(find.text('Simpan'), findsOneWidget);
    }, variant: _both);

    testWidgets('ubah artikel', (tester) async {
      final repo = _Artikel([_artikel])..error = StateError('putus');
      final c = await start(tester, artikel: repo);
      await open(tester, c, '/admin/konten/artikel-uji');
      expect(find.text('Artikel gagal dimuat'), findsOneWidget);
      expect(find.text('Artikel tidak ditemukan'), findsNothing);
      repo.error = null;
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Artikel Uji'), findsOneWidget);
      expect(find.text('Simpan'), findsOneWidget);
    }, variant: _both);

    testWidgets('lomba dan artikel yang memang tidak ada, lalu ditutup', (
      tester,
    ) async {
      final c = await start(tester);
      await open(tester, c, '/admin/lomba/tidak-ada');
      expect(find.text('Lomba tidak ditemukan'), findsOneWidget);
      await systemBack(tester);
      await open(tester, c, '/admin/konten/tidak-ada');
      expect(find.text('Artikel tidak ditemukan'), findsOneWidget);
      await systemBack(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('detail lomba menunggu status admin dulu', (tester) async {
      final admin = Completer<bool>();
      final hidden = _lomba.copyWith(status: CompetitionStatus.diturunkan);
      final c = await start(
        tester,
        lomba: _Lomba([hidden]),
        admin: admin.future,
      );
      c.read(routerProvider).push('/info-lomba/lomba-uji');
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Lomba ini tidak tersedia'), findsNothing);
      admin.complete(false);
      await tester.pumpAndSettle();
      expect(find.text('Lomba ini tidak tersedia'), findsOneWidget);
    });

    testWidgets('produk toko di halaman admin', (tester) async {
      final c = await start(tester, gear: const _BrokenProducts());
      final shop = (await c.read(allShopsProvider.future)).first;
      await open(tester, c, '/admin/toko/${shop.id}');
      expect(find.text('Belum ada produk'), findsNothing);
      expect(find.text('Internet terputus'), findsOneWidget);
    });
  });

  testWidgets('poster dan tanggal bisa ditekan pembaca layar', (tester) async {
    final handle = tester.ensureSemantics();
    final c = await start(tester);
    bool canTap(Pattern label) => tester
        .getSemantics(find.bySemanticsLabel(label))
        .getSemanticsData()
        .hasAction(SemanticsAction.tap);
    await open(tester, c, '/info-lomba/lomba-uji');
    expect(canTap('Perbesar poster'), isTrue);
    await systemBack(tester);
    await open(tester, c, '/admin/lomba/lomba-uji');
    await tester.ensureVisible(find.text('Mulai'));
    await tester.pumpAndSettle();
    expect(canTap(RegExp('^Tanggal mulai, ')), isTrue);
    handle.dispose();
  });

  testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
    final c = await start(tester, size: const Size(320, 640), textScale: 1.3);
    await c.read(ownShopProvider.notifier).register(_shop);
    await open(tester, c, '/admin/toko/toko-uji');
    await tapVisible(tester, find.text('Kirim penawaran'));
    expect(find.text('Paket'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Tutup'));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Tolak pengajuan'));
    expect(find.byType(YbAlertCard), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    for (final route in [
      '/admin/lomba/lomba-uji',
      '/admin/konten/artikel-uji',
      '/admin/lomba/tidak-ada',
    ]) {
      await open(tester, c, route);
      expect(tester.takeException(), isNull, reason: route);
      await systemBack(tester);
    }
  }, variant: _both);

  testWidgets('kontras teks, terang dan gelap', (tester) async {
    final handle = tester.ensureSemantics();
    addTearDown(() => YbColors.use(Brightness.light));
    final c = await start(tester);
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      c.read(themeModeProvider.notifier).set(mode);
      await tester.pumpAndSettle();
      for (final route in [
        '/admin/toko',
        '/admin/konten',
        '/admin/lomba',
        '/info-lomba/lomba-uji',
        '/admin/lomba/lomba-uji',
        '/admin/konten/artikel-uji',
      ]) {
        c.read(routerProvider).go(route);
        await tester.pumpAndSettle();
        await expectLater(
          tester,
          meetsGuideline(textContrastGuideline),
          reason: '$route ${mode.name}',
        );
      }
    }
    handle.dispose();
  }, variant: _both);
}
