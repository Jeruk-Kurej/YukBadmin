import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/app/theme_mode.dart';
import 'package:yukbadmin/core/widgets/court_art.dart';
import 'package:yukbadmin/core/widgets/covers.dart';
import 'package:yukbadmin/core/widgets/paywall.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/core/widgets/yb_brand.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/club/data/club_repository.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/pages/pb_card.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Rasio kontras WCAG 2. [front] dan [back] yang tembus pandang dicampur dulu
/// dengan warna di belakangnya, dan yang paling belakang adalah [under].
double contrast(Color front, Color back, {Color under = Colors.white}) {
  final solidBack = Color.alphaBlend(back, under);
  final solidFront = Color.alphaBlend(front, solidBack);
  final a = solidFront.computeLuminance();
  final b = solidBack.computeLuminance();
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

/// Warna kotak terdekat di belakang [finder].
Color boxBehind(WidgetTester tester, Finder finder) {
  final boxes = tester.widgetList<DecoratedBox>(
    find.ancestor(of: finder, matching: find.byType(DecoratedBox)),
  );
  for (final box in boxes) {
    final d = box.decoration;
    if (d is BoxDecoration && d.color != null) return d.color!;
    if (d is ShapeDecoration && d.color != null) return d.color!;
  }
  fail('Tidak ada kotak berwarna di belakang $finder');
}

Color textColor(WidgetTester tester, Finder finder) =>
    tester.widget<Text>(finder).style!.color!;

/// Satu iuran untuk sesi [daysAgo] hari lalu. PB-nya dibayar setelah main,
/// jadi batas bayarnya 3 hari setelah itu.
class _OneDue implements MembershipRepository {
  const _OneDue(this.daysAgo);

  final int daysAgo;

  @override
  List<Membership> forUser(String email, DateTime now) => [
    Membership(
      pbId: 'pb-smash-surabaya',
      memberId: 'saya',
      type: MemberType.tetap,
      fee: 30000,
      duesSystem: const DuesSystem(timing: DuesTiming.setelahTetap),
      events: [
        SessionEvent(
          id: 'sesi',
          title: 'Latihan rutin',
          start: DateTime(now.year, now.month, now.day - daysAgo, 19),
          durationMinutes: 120,
          venue: 'GOR Kertajaya',
          dues: const {'saya': Due(amount: 30000)},
        ),
      ],
    ),
  ];
}

/// Teks minimal 4,5:1 serta ikon dan tepi kontrol minimal 3:1, di mode terang
/// dan gelap.
void main() {
  tearDown(() => YbColors.use(Brightness.light));

  Future<ProviderContainer> start(
    WidgetTester tester,
    ThemeMode mode,
    String route, {
    MembershipRepository? memberships,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTilesEnabledProvider.overrideWithValue(false),
          if (memberships != null)
            membershipRepositoryProvider.overrideWithValue(memberships),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    c.read(themeModeProvider.notifier).set(mode);
    await tester.pumpAndSettle();
    c.read(routerProvider).go(route);
    await tester.pumpAndSettle();
    return c;
  }

  test('foto pengganti PB tidak memakai ungu di luar palet', () {
    for (final palette in CourtArt.palettes) {
      for (final color in palette) {
        final hue = HSLColor.fromColor(color).hue;
        expect(hue > 250 && hue < 340, isFalse, reason: '$color, rona $hue');
      }
    }
  });

  for (final (brightness, mode) in [
    (Brightness.light, ThemeMode.light),
    (Brightness.dark, ThemeMode.dark),
  ]) {
    group('mode ${brightness == Brightness.light ? 'terang' : 'gelap'}', () {
      test('tepi kolom isian terlihat di latar dan di kartu', () {
        YbColors.use(brightness);
        for (final back in [YbColors.bg, YbColors.surface]) {
          expect(
            contrast(YbColors.control, back),
            greaterThanOrEqualTo(3),
            reason: 'control di atas $back',
          );
        }
      });

      test('pasangan warna teks utama terbaca', () {
        YbColors.use(brightness);
        for (final (front, back) in [
          (YbColors.ink, YbColors.bg),
          (YbColors.ink, YbColors.surface),
          (YbColors.muted, YbColors.bg),
          (YbColors.muted, YbColors.surface),
          (YbColors.primary, YbColors.surface),
          (YbColors.onPrimary, YbColors.primary),
          (YbColors.primaryDark, YbColors.primarySoft),
          (YbColors.onAccent, YbColors.accent),
          (YbColors.onNight, YbColors.night),
          (YbColors.warning, YbColors.warningSoft),
          (YbColors.error, YbColors.surface),
        ]) {
          expect(
            contrast(front, back),
            greaterThanOrEqualTo(4.5),
            reason: '$front di atas $back',
          );
        }
      });

      testWidgets('tombol Filter yang aktif terlihat di kepala biru malam', (
        tester,
      ) async {
        final c = await start(tester, mode, '/cari/peta');
        c.read(filterProvider.notifier).set(const PbFilter(weekendOnly: true));
        await tester.pumpAndSettle();
        final button = find.byTooltip('Filter, 1 dipakai');
        expect(button, findsOneWidget);
        // Angkanya limau, jadi menonjol di tombol dan di kepalanya.
        final count = find.text('1');
        final fill = boxBehind(tester, count);
        expect(contrast(fill, YbColors.night), greaterThanOrEqualTo(3));
        expect(
          contrast(textColor(tester, count), fill),
          greaterThanOrEqualTo(4.5),
        );
      });

      testWidgets('level di foto PB terbaca di atas foto putih', (
        tester,
      ) async {
        await start(tester, mode, '/cari');
        final card = find.byType(PbRowCard).first;
        await tester.scrollUntilVisible(
          card,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        final pb = tester.widget<PbRowCard>(card).pb;

        /// Gradasinya di atas foto putih, di tepi atas tulisannya.
        void check(Finder text, Finder photo, BoxDecoration shade) {
          final gradient = shade.gradient! as LinearGradient;
          final (t, p) = (tester.getRect(text), tester.getRect(photo));
          final y = (t.top - p.top) / p.height;
          final stops = gradient.stops!;
          final i = stops.lastIndexWhere((stop) => stop <= y);
          final tint = Color.lerp(
            gradient.colors[i],
            gradient.colors[i + 1],
            (y - stops[i]) / (stops[i + 1] - stops[i]),
          )!;
          expect(
            contrast(
              textColor(tester, text),
              Color.alphaBlend(tint, Colors.white),
            ),
            greaterThanOrEqualTo(4.5),
          );
        }

        Finder photo(Finder inside) =>
            find.descendant(of: inside, matching: find.byType(PbCover)).first;
        check(
          find.descendant(of: card, matching: find.text(pb.levelRange)),
          photo(card),
          pbThumbShade(),
        );
      });

      testWidgets('tombol teks di kepala biru malam terbaca', (tester) async {
        YbColors.use(brightness);
        // Warna yang benar-benar digambar, bukan yang diminta gaya tombol.
        Future<Color> drawn(VoidCallback? onPressed) async {
          await tester.pumpWidget(
            MaterialApp(
              theme: buildYbTheme(),
              home: Scaffold(
                body: YbNightHeader(
                  title: 'Profil PB',
                  trailing: YbNightTextButton(
                    label: 'Lihat',
                    onPressed: onPressed,
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          return tester
              .widget<RichText>(
                find.descendant(
                  of: find.byType(YbNightTextButton),
                  matching: find.byType(RichText),
                ),
              )
              .text
              .style!
              .color!;
        }

        final active = await drawn(() {});
        expect(active, YbColors.accent);
        expect(contrast(active, YbColors.night), greaterThanOrEqualTo(4.5));

        final off = await drawn(null);
        expect(off.a, lessThan(active.a));
        expect(
          contrast(off, YbColors.night, under: YbColors.night),
          greaterThanOrEqualTo(3),
        );
      });

      testWidgets('lencana kamera di foto profil terlihat', (tester) async {
        YbColors.use(brightness);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildYbTheme(),
            home: Center(
              child: Material(
                child: PhotoCircle(
                  path: null,
                  fallback: const Text('BC'),
                  tooltip: 'Ubah foto profil',
                  onTap: () {},
                ),
              ),
            ),
          ),
        );
        final icon = find.byIcon(Icons.photo_camera_outlined);
        expect(
          contrast(tester.widget<Icon>(icon).color!, boxBehind(tester, icon)),
          greaterThanOrEqualTo(3),
        );
      });

      testWidgets('level di pin peta yang dipilih terbaca', (tester) async {
        await start(tester, mode, '/cari/peta');
        final pin = find.bySemanticsLabel('PB Rajawali');
        await tester.tap(pin);
        await tester.pumpAndSettle();
        final level = tester.widget<Text>(
          find.descendant(of: pin, matching: find.byType(Text)),
        );
        // Balonnya limau di peta yang selalu terang.
        expect(
          contrast(level.style!.color!, YbPalette.light.accent),
          greaterThanOrEqualTo(4.5),
        );
      });

      testWidgets('kartu iuran di Beranda terbaca di semua warnanya', (
        tester,
      ) async {
        for (final (daysAgo, label) in [
          (1, 'Bayar sebelum'),
          (5, 'Iuran telat\u00A02\u00A0hari'),
          (12, 'Iuran telat\u00A09\u00A0hari'),
        ]) {
          await start(tester, mode, '/beranda', memberships: _OneDue(daysAgo));
          final text = find.textContaining(label);
          expect(text, findsOneWidget, reason: label);
          final band = tester.widget<Material>(
            find.ancestor(of: text, matching: find.byType(Material)).first,
          );
          expect(
            contrast(textColor(tester, text), band.color!),
            greaterThanOrEqualTo(4.5),
            reason: label,
          );
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('tombol di notifikasi terlihat di atas kartunya', (
        tester,
      ) async {
        await start(tester, mode, '/notifikasi');
        final button = find.byType(FilledButton).first;
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        final style = tester.widget<FilledButton>(button).style!;
        final fill = style.backgroundColor!.resolve({})!;
        expect(contrast(fill, YbColors.bg), greaterThanOrEqualTo(3));
        expect(
          contrast(style.foregroundColor!.resolve({})!, fill),
          greaterThanOrEqualTo(4.5),
        );
      });

      testWidgets('tulisan di tawaran paket terbaca', (tester) async {
        YbColors.use(brightness);
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: buildYbTheme(),
              home: YbPaywall(
                badge: 'PB Plus',
                headline: 'Judul',
                caption: 'Penjelasan',
                demo: const PaywallDemoCard(title: 'Kas', children: []),
                ctaLabel: 'Lanjut',
                note: 'Mulai Rp49.000 per bulan',
                onCta: () {},
                onClose: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (final (text, fill) in [
          ('PB Plus', YbColors.night),
          ('Judul', YbColors.night),
          ('Penjelasan', YbColors.night),
          ('Mulai Rp49.000 per bulan', YbColors.night),
          ('Contoh · Kas', YbColors.surface),
        ]) {
          expect(
            contrast(textColor(tester, find.text(text)), fill),
            greaterThanOrEqualTo(4.5),
            reason: text,
          );
        }
      });
    });
  }
}
