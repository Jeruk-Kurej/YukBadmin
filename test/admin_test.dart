import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/admin/state/admin_providers.dart';
import 'package:yukbadmin/features/content/state/content_providers.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

void main() {
  Future<ProviderContainer> start(
    WidgetTester tester, {
    bool admin = true,
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (admin) adminEmailsProvider.overrideWithValue({'bryan@contoh.id'}),
          photoPickerProvider.overrideWithValue(const _LegendPicker()),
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

  Finder field(String label) => find.descendant(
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
    final row = find.widgetWithText(YbListRow, 'Admin');
    await tapVisible(
      tester,
      find.descendant(of: row, matching: find.byType(OutlinedButton)),
    );
    expect(location(c), '/admin/konten');
    expect(find.text('Konten'), findsWidgets);
    expect(find.textContaining('tips ·'), findsOneWidget);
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
    await tapVisible(tester, find.text('Tambah foto'));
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

  testWidgets('formulir menolak isian kosong dan sumber setengah', (
    tester,
  ) async {
    final c = await start(tester);
    final before = (await c.read(articlesProvider.future)).length;
    c.read(routerProvider).push('/admin/konten/baru?jenis=edukasi');
    await tester.pumpAndSettle();
    expect(find.text('Tulis edukasi'), findsOneWidget);

    await tester.tap(find.text('Terbitkan'));
    await tester.pumpAndSettle();
    expect(find.text('Pilih topiknya.'), findsOneWidget);
    expect(find.text('Isi judulnya.'), findsOneWidget);

    await tester.ensureVisible(field('Nama sumber (opsional)'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Nama sumber (opsional)'), 'Media Contoh');
    await tester.pumpAndSettle();
    expect(find.textContaining('Isi tautan sumbernya'), findsOneWidget);

    await tester.enterText(field('Tautan sumber (opsional)'), 'contoh.id');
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

    await tester.tap(find.widgetWithText(OutlinedButton, 'Turunkan'));
    await tester.pumpAndSettle();
    expect(find.text('Turunkan artikel?'), findsOneWidget);
    await tester.tap(find.text('Turunkan').last);
    await tester.pumpAndSettle();
    expect(c.read(articleByIdProvider(first.id)).value!.hidden, isTrue);
    expect(find.textContaining('Sedang diturunkan'), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Tayangkan lagi'));
    await tester.pumpAndSettle();
    expect(c.read(articleByIdProvider(first.id)).value!.hidden, isFalse);

    await tester.tap(find.byTooltip('Hapus artikel'));
    await tester.pumpAndSettle();
    expect(find.text('Hapus artikel?'), findsOneWidget);
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(c.read(articleByIdProvider(first.id)).value, isNull);
    expect(location(c), '/admin/konten');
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

class _LegendPicker implements PhotoPicker {
  const _LegendPicker();

  @override
  Future<String?> pick(PhotoSource source) async => '/tmp/legenda-uji.jpg';
}
