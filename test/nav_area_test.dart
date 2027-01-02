import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/nav_area.dart';
import 'package:yukbadmin/core/widgets/paywall.dart';
import 'package:yukbadmin/core/widgets/yb_brand.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart';

import 'page_walk.dart';

/// Tombol HP (kembali, home, aplikasi terakhir) tidak boleh menutupi isi app.
const _size = Size(390, 844);

/// Tinggi area tiga tombol Android, garis gestur Android, dan garis Home iPhone.
const _buttons = 48.0;
const _gesture = 24.0;
const _homeLine = 34.0;

/// Halaman yang memang tidak berkepala, beserta alasannya.
const _headless = {
  '/pb/:id': 'foto PB memenuhi bagian atas',
  '/produk/:id': 'foto produk memenuhi bagian atas',
  '/toko/:id': 'foto toko memenuhi bagian atas',
  '/admin/pb/:id': 'gambar sampul PB memenuhi bagian atas',
  '/kelola/profil': 'foto sampul PB memenuhi bagian atas',
  '/toko-saya/cari-pelanggan': 'kolom carinya sendiri yang jadi kepala',
};

/// Formulir memang polos supaya isiannya yang menonjol. Kartu dan daftar di
/// halaman lain bertepi tegas.
const _forms = {
  '/preferensi',
  '/preferensi/ubah',
  '/saran',
  '/daftar-pb',
  '/daftar-toko',
  '/info-lomba/promosi',
  '/info-lomba/:id/ubah',
  '/member/baru',
  '/member/:id',
  '/impor',
  '/kelola/profil',
  '/kelola/sistem-iuran',
  '/sesi/:id/catat-iuran',
  '/toko-saya/profil',
  '/toko-saya/produk/baru',
  '/toko-saya/produk/:id',
  '/admin/konten/baru',
  '/admin/konten/:id',
  '/admin/lomba/baru',
  '/admin/lomba/:id',
};

extension on PageWalk {
  /// Tulisan, tombol, dan kolom yang terlihat di [height] terbawah layar.
  List<String> covered(double height) {
    final line = _size.height - height;
    return {
      for (final e
          in find
              .byWidgetPredicate(
                (w) =>
                    w is RichText ||
                    w is ButtonStyleButton ||
                    w is IconButton ||
                    w is InkWell ||
                    w is TextField,
              )
              .hitTestable()
              .evaluate())
        if (e.renderObject case final RenderBox box when box.hasSize)
          if (box.localToGlobal(Offset.zero) & box.size case final rect
              when rect.bottom > line + 0.5 && rect.top < _size.height)
            e.widget is RichText
                ? '"${(e.widget as RichText).text.toPlainText()}"'
                : '${e.widget.runtimeType}',
    }.toList();
  }

  /// Halaman memakai salah satu kepala yang setema: kepala biru malam, hero,
  /// judul besar halaman tab, perkenalan paket, atau kepala formulir.
  bool themed() => find
      .byWidgetPredicate(
        (w) =>
            w is YbSheetHeader ||
            w is YbNightBar ||
            w is YbArcHero ||
            w is YbFormHeader ||
            w is YbPageTitle ||
            w is YbPaywall,
      )
      .evaluate()
      .isNotEmpty;

  /// Banyaknya kartu dan daftar yang masih polos, tanpa tepi tegas.
  int plain() => tester
      .widgetList(find.byWidgetPredicate((w) => w is YbCard || w is YbGroup))
      .where(
        (w) => switch (w) {
          YbCard(:final look) ||
          YbGroup(:final look) => look == YbCardLook.soft,
          _ => false,
        },
      )
      .length;

  /// Pemilik titik di tengah area tombol HP.
  String owner() {
    final path = tester
        .hitTestOnBinding(Offset(_size.width / 2, _size.height - 20))
        .path
        .map((h) => h.target)
        .toSet();
    bool hit(Finder f) =>
        f.evaluate().any((e) => path.contains(e.renderObject));
    if (hit(find.byKey(YbNavArea.areaKey))) return 'area tombol';
    if (hit(
      find.descendant(
        of: find.byType(YbTabBar),
        matching: find.byWidgetPredicate((w) => w is DecoratedBox),
      ),
    )) {
      return 'tab bar';
    }
    return 'isi halaman';
  }
}

void main() {
  test('daftar rute terbaca', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final all = routePaths(c.read(routerProvider).configuration.routes).toSet();
    expect(all, containsAll(['/pb-ku/:pbId', '/kelola/iuran', '/admin/toko']));
    expect(all.length, greaterThan(60));
  });

  for (final who in PageRole.values) {
    Future<void> walk(
      WidgetTester tester,
      double inset,
      String? Function(PageWalk w, String path) check, {
      bool fresh = false,
      List<String>? paid,
    }) async {
      final problems = <String>[];
      final w = PageWalk(tester);
      await w.start(who, inset: inset, fresh: fresh, paid: paid != null);
      final paths = paid ?? w.paths(who);
      expect(paths, isNotEmpty);
      for (final path in paths) {
        await w.open(path);
        final wrong = check(w, path);
        if (wrong != null) problems.add('$path: $wrong');
        final plain = w.plain();
        await w.toEnd();
        if (!_forms.contains(path) && plain + w.plain() > 0) {
          problems.add('$path: ada kartu tanpa tepi tegas');
        }
        // Di atas garis tipis perlu jarak sedikit supaya tidak mepet.
        final covered = w.covered(inset == _buttons ? inset : inset + 8);
        if (covered.isNotEmpty) {
          problems.add('$path: ujungnya tertutup, $covered');
        }
      }
      expect(problems, isEmpty);
    }

    for (final fresh in [false, if (PageRole.canBeFresh.contains(who)) true]) {
      testWidgets(
        '${who.name}${fresh ? ' baru' : ''}: berkepala setema, '
        'tidak ada isi di balik tiga tombol HP',
        (tester) => walk(tester, _buttons, fresh: fresh, (w, path) {
          if (!w.themed() && !_headless.containsKey(path)) {
            return 'tidak memakai kepala yang setema';
          }
          final wanted = PageWalk.tabs.contains(path)
              ? 'tab bar'
              : 'area tombol';
          final owner = w.owner();
          return owner == wanted ? null : 'di balik tombol HP ada $owner';
        }),
        variant: TargetPlatformVariant.only(TargetPlatform.android),
      );
    }

    if (PageWalk.paidPaths[who] case final paid?) {
      testWidgets(
        '${who.name} yang berlangganan: tidak ada isi di balik tiga tombol HP',
        (tester) => walk(
          tester,
          _buttons,
          paid: paid,
          (w, path) => w.themed() ? null : 'tidak memakai kepala yang setema',
        ),
        variant: TargetPlatformVariant.only(TargetPlatform.android),
      );
    }

    testWidgets(
      '${who.name}: ujung halaman di atas garis gestur',
      (tester) => walk(tester, _gesture, (w, path) {
        final area = find.byKey(YbNavArea.areaKey).evaluate();
        return area.isEmpty ? null : 'area tombol tidak perlu di sini';
      }),
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets(
      '${who.name}: ujung halaman di atas garis Home iPhone',
      (tester) => walk(tester, _homeLine, (w, path) {
        final area = find.byKey(YbNavArea.areaKey).evaluate();
        return area.isEmpty ? null : 'area tombol tidak perlu di sini';
      }),
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }

  testWidgets('warna area tombol dan ikonnya mengikuti halaman', (
    tester,
  ) async {
    final w = PageWalk(tester);
    await w.start(PageRole.player, inset: _buttons);
    await w.open('/notifikasi');
    Color area() => tester
        .widget<ColoredBox>(find.byKey(YbNavArea.areaKey).hitTestable())
        .color;
    expect(area(), YbColors.bg);
    expect(
      SystemChrome.latestStyle?.systemNavigationBarIconBrightness,
      Brightness.dark,
    );
    // Android 10 ke atas menambah lapisan buram sendiri kalau ini tidak
    // dimatikan, sehingga warnanya jadi beda dengan halaman.
    expect(
      SystemChrome.latestStyle?.systemNavigationBarContrastEnforced,
      isFalse,
    );

    // Perkenalan paket berlatar biru malam walau app sedang mode terang.
    final toko = PageWalk(tester);
    await toko.start(PageRole.shop, inset: _buttons);
    await toko.open('/toko-saya/kenalan');
    expect(area(), YbColors.night);
    expect(
      SystemChrome.latestStyle?.systemNavigationBarIconBrightness,
      Brightness.light,
    );
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('papan ketik terbuka: tombol simpan menempel di atasnya', (
    tester,
  ) async {
    final w = PageWalk(tester);
    await w.start(PageRole.manager, inset: _buttons);
    await w.open('/member/baru');
    final save = find.widgetWithText(FilledButton, 'Simpan').last;
    expect(tester.getRect(save).bottom, lessThanOrEqualTo(844 - _buttons));
    // Papan ketik ikut menutup area tombol HP.
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    tester.view.padding = const FakeViewPadding(top: 32);
    await tester.pumpAndSettle();
    final gap = 844 - 300 - tester.getRect(save).bottom;
    expect(gap, inInclusiveRange(0, 24));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
