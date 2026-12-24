import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/comic.dart';
import 'package:yukbadmin/core/widgets/mascot.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/core/widgets/tab_back.dart';
import 'package:yukbadmin/core/widgets/ticket.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/club/data/club_repository.dart';
import 'package:yukbadmin/features/club/pages/club_pages.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/content/widgets/fact_card.dart';
import 'package:yukbadmin/features/manage/data/geocoding.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/pages/location_field.dart';
import 'package:yukbadmin/features/manage/pages/venue_field.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/pages/fee_cards.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

import 'test_helpers.dart';

/// Gaya tiket dan komik (23 Desember 2026): PB-ku, tagihan, Tempat main,
/// Tahukah Kamu, dan layar Masuk.
final _now = DateTime(2026, 11, 16, 10);

SessionEvent _past({required bool paid}) => SessionEvent(
  id: 'lalu',
  title: 'Latihan rutin',
  start: DateTime(2026, 11, 11, 19),
  durationMinutes: 180,
  venue: 'GOR Kertajaya',
  attendanceSaved: true,
  attendees: const {'m-saya'},
  dues: {'m-saya': Due(amount: 150000, paid: paid)},
);

Membership _member(String pbId, [List<SessionEvent> events = const []]) =>
    Membership(
      pbId: pbId,
      memberId: 'm-saya',
      type: MemberType.tetap,
      fee: 150000,
      events: events,
    );

class _Memberships implements MembershipRepository {
  const _Memberships(this.list);

  final List<Membership> list;

  @override
  List<Membership> forUser(String email, DateTime now) => list;
}

class _Gallery implements PhotoPicker {
  @override
  Future<String?> pick(PhotoSource source) async => '/bukti.jpg';
}

/// Pin Google Maps tanpa nama tempat.
class _UnnamedPin extends FakeGeocoding {
  const _UnnamedPin();

  @override
  Future<GeoPlace?> fromMapsLink(String url) async =>
      FakeGeocoding.place.named('');
}

void main() {
  Future<ProviderContainer> start(
    WidgetTester tester, {
    List<Membership>? memberships,
    Size size = const Size(390, 844),
    double scale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTilesEnabledProvider.overrideWithValue(false),
          nowProvider.overrideWithValue(() => _now),
          photoPickerProvider.overrideWithValue(_Gallery()),
          if (memberships != null)
            membershipRepositoryProvider.overrideWithValue(
              _Memberships(memberships),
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
    return c;
  }

  Future<void> open(WidgetTester tester, ProviderContainer c, String at) async {
    c.read(routerProvider).go(at);
    await tester.pumpAndSettle();
  }

  group('PB-ku', () {
    test('tanpa urusan, tidak ada ajakan', () {
      expect(clubActions(_member('x'), _now), isEmpty);
      expect(
        clubActions(_member('x', [_past(paid: false)]), _now).single.label,
        'Bayar Rp150rb, telat\u00A05\u00A0hari',
      );
    });

    testWidgets('jadwal belum keluar: tiket kosong, maskot hanya satu', (
      tester,
    ) async {
      final c = await start(
        tester,
        memberships: [_member('pb-smash-surabaya'), _member('pb-kok-kuning')],
      );
      await open(tester, c, '/pb-ku');
      expect(find.byType(YbTicket), findsNWidgets(2));
      expect(find.text('Jadwal belum keluar'), findsNWidgets(2));
      expect(find.byType(Mascot), findsOneWidget);
      expect(find.textContaining('beres'), findsNothing);
    });

    testWidgets('masih ada iuran belum dibayar: tanpa maskot', (tester) async {
      final c = await start(
        tester,
        memberships: [
          _member('pb-smash-surabaya', [_past(paid: false)]),
          _member('pb-kok-kuning'),
        ],
      );
      await open(tester, c, '/pb-ku');
      expect(find.text('Jadwal belum keluar'), findsNWidgets(2));
      expect(find.byType(Mascot), findsNothing);
    });

    testWidgets('ada sesi: jam, tempat, dan ajakan', (tester) async {
      final c = await start(tester);
      await open(tester, c, '/pb-ku');
      expect(find.text('Main jam 19.00'), findsOneWidget);
      expect(find.text('di GOR Kertajaya'), findsOneWidget);
      expect(find.text('Jawab 3 sesi'), findsOneWidget);
      expect(find.byType(Mascot), findsNothing);
    });

    testWidgets('tagihan: cap lunas, atau belum ada tagihan', (tester) async {
      final c = await start(
        tester,
        memberships: [
          _member('pb-smash-surabaya', [_past(paid: true)]),
          _member('pb-kok-kuning'),
        ],
      );
      await open(tester, c, '/pb-ku/pb-smash-surabaya');
      expect(find.byType(YbStamp), findsOneWidget);
      expect(find.text('LUNAS'), findsOneWidget);
      // Yang bercap tidak diulang di Riwayat.
      expect(find.text('Riwayat'), findsNothing);
      await open(tester, c, '/pb-ku/pb-kok-kuning');
      expect(find.byType(YbStamp), findsNothing);
      expect(find.text('Belum ada tagihan'), findsOneWidget);
    });

    testWidgets('bukti terkirim memberi tahu langkah berikutnya', (
      tester,
    ) async {
      final c = await start(
        tester,
        memberships: [
          _member('pb-smash-surabaya', [_past(paid: false)]),
        ],
      );
      await open(tester, c, '/pb-ku/pb-smash-surabaya');
      final send = find.text('Kirim bukti transfer');
      await tester.ensureVisible(send);
      await tester.pumpAndSettle();
      await tester.tap(send);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih dari galeri'));
      await tester.pumpAndSettle();
      expect(find.text('Bukti terkirim'), findsOneWidget);
      expect(
        find.textContaining('Pengurus PB Smash Surabaya akan mengeceknya'),
        findsOneWidget,
      );
      await tester.tap(find.text('Oke'));
      await tester.pumpAndSettle();
      expect(find.text('Menunggu dicek'), findsOneWidget);
    });
  });

  group('Tempat main', () {
    test('jalan, nomor, dan koordinat bukan nama tempat', () {
      GeoPlace at(String label, {String? name}) => GeoPlace(
        latitude: 0,
        longitude: 0,
        label: label,
        district: '',
        area: '',
        name: name,
      );
      expect(at('GOR Kertajaya, Gubeng').venueName, 'GOR Kertajaya');
      expect(at('Jalan Kertajaya, Gubeng').venueName, '');
      expect(at('12, Jalan Kertajaya').venueName, '');
      expect(at('GOR Lain, Gubeng', name: '').venueName, '');
      expect(at('Jl. A', name: 'Zuper Kejawan').venueName, 'Zuper Kejawan');
      // "Nogosari" bukan "No."
      expect(at('Nogosari Sport, Gubeng').venueName, 'Nogosari Sport');
    });

    Future<(GlobalKey<FormState>, TextEditingController)> pump(
      WidgetTester tester, {
      GeocodingService geo = const FakeGeocoding(),
      PbLocation? initial,
      String name = '',
      Size size = const Size(390, 844),
      double scale = 1,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final form = GlobalKey<FormState>();
      final controller = TextEditingController(text: name);
      addTearDown(controller.dispose);
      PbLocation? place = initial;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            geocodingProvider.overrideWithValue(geo),
            mapTilesEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: buildYbTheme(),
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(scale),
              ),
              child: Scaffold(
                body: Form(
                  key: form,
                  child: StatefulBuilder(
                    builder: (context, setState) => ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        VenueField(
                          name: controller,
                          location: place,
                          onChanged: (v) => setState(() => place = v),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      return (form, controller);
    }

    testWidgets('cari sekali, nama terisi sendiri dan bisa diubah', (
      tester,
    ) async {
      final (form, name) = await pump(tester);
      expect(form.currentState!.validate(), isFalse);
      await tester.pumpAndSettle();
      expect(find.textContaining('Cari tempat mainnya'), findsOneWidget);

      await pickLocation(tester);
      expect(name.text, 'GOR Kertajaya');
      expect(find.text('Gubeng · Surabaya Timur'), findsOneWidget);
      expect(find.byTooltip('Cari lokasi'), findsNothing);
      expect(form.currentState!.validate(), isTrue);

      await renameVenue(tester, 'GOR Baru');
      expect(name.text, 'GOR Baru');

      await tester.tap(find.text('Ganti lokasi'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Cari lokasi'), findsOneWidget);
      await tester.tap(find.text('Batal ganti lokasi'));
      await tester.pumpAndSettle();
      expect(name.text, 'GOR Baru');
    });

    testWidgets('link tanpa nama: kolom nama muncul dan wajib diisi', (
      tester,
    ) async {
      final (form, _) = await pump(tester, geo: const _UnnamedPin());
      await pickLocation(tester, 'https://maps.app.goo.gl/abc');
      final field = find.widgetWithText(TextFormField, 'Nama tempat');
      expect(field, findsOneWidget);
      expect(form.currentState!.validate(), isFalse);
      await tester.pumpAndSettle();
      expect(find.textContaining('Isi nama tempatnya'), findsOneWidget);
      await tester.enterText(field, 'GOR Uji');
      await tester.pumpAndSettle();
      expect(form.currentState!.validate(), isTrue);
    });

    testWidgets('PB lama tanpa titik peta tetap bisa disimpan', (tester) async {
      final (form, _) = await pump(
        tester,
        name: 'GOR Lama',
        initial: const PbLocation(
          latitude: 0,
          longitude: 0,
          district: '',
          area: '',
        ),
      );
      expect(find.text('GOR Lama'), findsOneWidget);
      expect(form.currentState!.validate(), isTrue);
    });

    testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
      await pump(tester, size: const Size(320, 640), scale: 1.3);
      await pickLocation(tester);
      await renameVenue(tester, 'GOR dengan nama yang sangat panjang sekali');
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('Tahukah Kamu: kartu tanya digeser, lalu dua fakta pendek', (
    tester,
  ) async {
    await start(tester);
    final cards = tester
        .widgetList<FactQuizCard>(find.byType(FactQuizCard))
        .toList();
    expect(cards, hasLength(greaterThan(1)));
    // Fakta pendeknya tidak mengulang isi karusel.
    final short = tester
        .widgetList<FactMiniCard>(find.byType(FactMiniCard))
        .toList();
    expect(short, hasLength(2));
    final ids = [
      for (final c in cards) c.article.id,
      for (final c in short) c.article.id,
    ];
    expect(ids.toSet(), hasLength(ids.length));
    // Tinggi semua kartu sama, dan hanya maskot kartu depan yang bergerak.
    final heights = {
      for (final e in find.byType(FactQuizCard).evaluate()) e.size!.height,
    };
    expect(heights, hasLength(1));
    expect(cards.where((c) => c.active), hasLength(1));

    final first = find.byType(FactQuizCard).first;
    await tester.ensureVisible(first);
    await tester.pumpAndSettle();
    await tester.drag(first, const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byType(FactQuizCard).at(1)).dx,
      closeTo(16, 0.5),
    );
    await tester.tap(find.byType(FactQuizCard).at(1));
    await tester.pumpAndSettle();
    expect(find.byType(FactQuizCard), findsNothing);
    expect(find.text(cards[1].article.title), findsOneWidget);
  });

  testWidgets('dua maskot kartu tanya tidak pernah terlihat utuh bersamaan', (
    tester,
  ) async {
    for (final width in [320.0, 360.0, 430.0]) {
      await start(tester, size: Size(width, 844));
      final row = find.ancestor(
        of: find.byType(FactQuizCard).first,
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(row.first).position;
      for (var x = 0.0; x <= position.maxScrollExtent; x += 20) {
        position.jumpTo(x);
        final whole = find
            .descendant(
              of: find.byType(FactQuizCard),
              matching: find.byType(MascotFigure),
            )
            .evaluate()
            .where((e) {
              final box = e.renderObject! as RenderBox;
              final a = box.localToGlobal(Offset.zero).dx;
              final b = box.localToGlobal(Offset(box.size.width, 0)).dx;
              return math.min(a, b) >= 0 && math.max(a, b) <= width;
            });
        expect(whole.length, lessThanOrEqualTo(1), reason: '$width, geser $x');
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }
  });

  testWidgets('iuran PB: kartu gantung dan tiket insidental', (tester) async {
    final c = await start(tester);
    await open(tester, c, '/pb/pb-smash-surabaya');
    await tester.scrollUntilVisible(
      find.byType(FeeCards),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('per bulan'), findsOneWidget);
    expect(find.text('per sesi'), findsOneWidget);
  });

  testWidgets('PB dengan satu jenis iuran: satu kartu, catatan di sampingnya', (
    tester,
  ) async {
    Pb pb(Set<MemberType> types) => Pb(
      id: 'satu',
      name: 'PB Satu',
      venue: 'GOR Uji',
      district: 'Gubeng',
      area: 'Surabaya Timur',
      memberCount: 0,
      quota: 30,
      minLevel: Level.d,
      maxLevel: Level.b,
      memberTypes: types,
      feePerSession: 35000,
      sessions: const [],
      about: '',
      rules: const [],
      manager: const PbManager(name: 'Uji', whatsapp: '6281234567890'),
      openForNewMembers: true,
      artSeed: 0,
    );
    for (final types in [
      {MemberType.insidental},
      {MemberType.tetap},
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildYbTheme(),
          home: Scaffold(
            body: ListView(children: [FeeCards(pb: pb(types))]),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Rp35.000'), findsOneWidget);
    }
  });

  testWidgets('pindah tab memudar singkat, lalu selesai', (tester) async {
    await start(tester);
    double opacity() {
      final cover = tester.widget<CustomPaint>(
        find
            .descendant(
              of: find.byType(YbTabFade),
              matching: find.byType(CustomPaint),
            )
            .first,
      );
      return (cover.foregroundPainter! as YbTabCover).shown.value;
    }

    expect(opacity(), 1);
    await tester.tap(cariPbTab);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(opacity(), lessThan(1));
    await tester.pumpAndSettle();
    expect(opacity(), 1);
  });

  testWidgets('layar bergaya baru di layar kecil dan teks besar', (
    tester,
  ) async {
    final c = await start(
      tester,
      memberships: [
        _member('pb-smash-surabaya', [_past(paid: true)]),
        _member('pb-kok-kuning', [_past(paid: false)]),
      ],
      size: const Size(320, 640),
      scale: 1.3,
    );
    for (final at in [
      '/pb-ku',
      '/pb-ku/pb-smash-surabaya',
      '/pb/pb-smash-surabaya',
      '/beranda',
    ]) {
      await open(tester, c, at);
      for (var i = 0; i < 8; i++) {
        await tester.dragFrom(const Offset(160, 480), const Offset(0, -400));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: at);
      }
    }
  });

  group('gerak', () {
    Future<void> pump(WidgetTester tester, {required bool reduce}) =>
        tester.pumpWidget(
          ProviderScope(
            overrides: [mascotLoopProvider.overrideWithValue(true)],
            child: MediaQuery(
              data: MediaQueryData(disableAnimations: reduce),
              child: const Directionality(
                textDirection: TextDirection.ltr,
                child: Center(
                  child: SizedBox(
                    width: 350,
                    height: 180,
                    child: YbSmashScene(),
                  ),
                ),
              ),
            ),
          ),
        );

    testWidgets('adegan sambutan bergerak terus', (tester) async {
      await pump(tester, reduce: false);
      await tester.pump(const Duration(seconds: 5));
      expect(tester.hasRunningAnimations, isTrue);
    });

    testWidgets('kurangi gerakan membuatnya diam', (tester) async {
      await pump(tester, reduce: true);
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  test('data app tidak ikut cadangan Android', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest, contains('@xml/data_extraction_rules'));
  });
}
