import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/app/theme_mode.dart';
import 'package:yukbadmin/core/widgets/court_art.dart';
import 'package:yukbadmin/core/widgets/paywall.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/core/widgets/yb_brand.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/club/data/club_repository.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/pages/detail_page.dart';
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
        final c = await start(tester, mode, '/cari');
        c.read(filterProvider.notifier).set(const PbFilter(weekendOnly: true));
        await tester.pumpAndSettle();
        final label = find.text('Filter · 1');
        final fill = tester
            .widget<Material>(
              find.ancestor(of: label, matching: find.byType(Material)).first,
            )
            .color!;
        expect(contrast(fill, YbColors.night), greaterThanOrEqualTo(3));
        expect(
          contrast(textColor(tester, label), fill),
          greaterThanOrEqualTo(4.5),
        );
      });

      testWidgets('level di foto PB terbaca di atas foto putih', (
        tester,
      ) async {
        final c = await start(tester, mode, '/cari');
        final card = find.byType(PbPhotoCard).first;
        await tester.scrollUntilVisible(
          card,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        final pb = tester.widget<PbPhotoCard>(card).pb;
        void check(Finder inside) {
          for (final text in ['Level', pb.levelRange]) {
            final f = find
                .descendant(of: inside, matching: find.text(text))
                .first;
            expect(
              contrast(textColor(tester, f), boxBehind(tester, f)),
              greaterThanOrEqualTo(4.5),
              reason: text,
            );
          }
        }

        check(card);
        c.read(routerProvider).push('/pb/${pb.id}');
        await tester.pumpAndSettle();
        check(find.byType(PbDetailPage));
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

        Material box() => tester.widget<Material>(
          find.descendant(
            of: find.byType(YbNightTextButton),
            matching: find.byType(Material),
          ),
        );

        final active = await drawn(() {});
        expect(active, YbColors.onNight);
        expect(
          contrast(active, box().color!, under: YbColors.night),
          greaterThanOrEqualTo(4.5),
        );
        final edge = (box().shape! as OutlinedBorder).side.color;
        expect(
          contrast(edge, YbColors.night, under: YbColors.night),
          greaterThanOrEqualTo(3),
        );

        final off = await drawn(null);
        expect(off.a, lessThan(active.a));
        expect(
          contrast(off, box().color!, under: YbColors.night),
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

      testWidgets('ikon pin peta yang dipilih terlihat', (tester) async {
        await start(tester, mode, '/cari/peta');
        final pins = find.byIcon(Icons.sports_tennis_rounded);
        await tester.tap(pins.first);
        await tester.pumpAndSettle();
        final chosen = find.byWidgetPredicate(
          (w) =>
              w is Icon &&
              w.icon == Icons.sports_tennis_rounded &&
              w.size == 24,
        );
        expect(
          contrast(
            tester.widget<Icon>(chosen).color!,
            boxBehind(tester, chosen),
          ),
          greaterThanOrEqualTo(3),
        );
      });

      testWidgets('kartu iuran di Beranda terbaca di semua warnanya', (
        tester,
      ) async {
        for (final (daysAgo, label) in [
          (1, 'Belum lunas'),
          (5, 'Telat\u00A02\u00A0hari'),
          (12, 'Telat\u00A09\u00A0hari'),
        ]) {
          await start(tester, mode, '/beranda', memberships: _OneDue(daysAgo));
          for (final text in [label, 'Batas bayar']) {
            expect(find.text(text), findsOneWidget, reason: label);
            expect(
              contrast(
                textColor(tester, find.text(text)),
                boxBehind(tester, find.text(text)),
              ),
              greaterThanOrEqualTo(4.5),
              reason: '$text di kartu "$label"',
            );
          }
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
        expect(contrast(fill, YbColors.night), greaterThanOrEqualTo(3));
        expect(
          contrast(style.foregroundColor!.resolve({})!, fill),
          greaterThanOrEqualTo(4.5),
        );
      });

      testWidgets('label "tanpa paket" di paywall terbaca', (tester) async {
        YbColors.use(brightness);
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: buildYbTheme(),
              home: YbPaywall(
                badge: 'PB Plus',
                freeLabel: 'Tanpa Plus',
                paidLabel: 'Dengan Plus',
                scenes: [
                  PaywallScene(
                    headline: 'Judul',
                    caption: 'Penjelasan',
                    demo: (_, _) => const SizedBox(height: 40),
                  ),
                ],
                ctaLabel: 'Lanjut',
                onCta: () {},
                onClose: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        final label = find.text('Tanpa Plus');
        // Sorotannya kotak terpisah di belakang tulisan.
        final fill =
            (tester
                        .widget<AnimatedContainer>(
                          find.descendant(
                            of: find.byType(AnimatedAlign),
                            matching: find.byType(AnimatedContainer),
                          ),
                        )
                        .decoration!
                    as BoxDecoration)
                .color!;
        expect(
          contrast(textColor(tester, label), fill),
          greaterThanOrEqualTo(4.5),
        );
        await tester.pumpAndSettle();
      });
    });
  }
}
