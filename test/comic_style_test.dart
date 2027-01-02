import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/comic.dart';
import 'package:yukbadmin/core/widgets/mascot.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/core/widgets/tab_back.dart';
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
      final action = clubActions(
        _member('x', [_past(paid: false)]),
        _now,
      ).single;
      expect(action.label, 'Rp150.000 belum dibayar');
      expect(action.note, contains('5\u00A0hari'));
      expect(action.late, isTrue);
    });

    testWidgets('jadwal belum keluar: barisnya tetap ada di tiap PB', (
      tester,
    ) async {
      final c = await start(
        tester,
        memberships: [_member('pb-smash-surabaya'), _member('pb-kok-kuning')],
      );
      await open(tester, c, '/pb-ku');
      expect(find.text('Jadwal belum keluar'), findsNWidgets(2));
      expect(find.byType(Mascot), findsNothing);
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

    testWidgets('ada sesi: hari, jam, dan ajakan menjawab', (tester) async {
      final c = await start(
        tester,
        memberships: [
          _member('pb-smash-surabaya', [
            SessionEvent(
              id: 'nanti',
              title: 'Latihan rutin',
              start: DateTime(2026, 11, 18, 19),
              durationMinutes: 180,
              venue: 'GOR Kertajaya',
            ),
          ]),
          _member('pb-kok-kuning'),
        ],
      );
      await open(tester, c, '/pb-ku');
      expect(find.text('Main lagi Rabu, 19.00'), findsOneWidget);
      expect(find.text('1 sesi belum dijawab'), findsOneWidget);
      expect(find.text('Jadwal belum keluar'), findsOneWidget);
      expect(find.byType(Mascot), findsNothing);
    });

    testWidgets('tagihan: yang lunas ada di Riwayat', (tester) async {
      final c = await start(
        tester,
        memberships: [
          _member('pb-smash-surabaya', [_past(paid: true)]),
          _member('pb-kok-kuning'),
        ],
      );
      await open(tester, c, '/pb-ku/pb-smash-surabaya');
      expect(find.text('Riwayat'), findsOneWidget);
      expect(find.text('Lunas'), findsOneWidget);
      await open(tester, c, '/pb-ku/pb-kok-kuning');
      expect(find.text('Lunas'), findsNothing);
      expect(find.text('Jadwal belum keluar'), findsOneWidget);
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
      await tester.tap(find.text('Galeri'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kirim bukti'));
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
      expect(find.textContaining('Gubeng, Surabaya'), findsOneWidget);
      expect(find.byTooltip('Cari lokasi'), findsNothing);
      expect(form.currentState!.validate(), isTrue);

      await renameVenue(tester, 'GOR Baru');
      expect(name.text, 'GOR Baru');

      // Selagi namanya diubah, kotak alamatnya yang membuka pencarian.
      await tester.tap(find.textContaining('Gubeng, Surabaya'));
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
      final field = find.byKey(const ValueKey('nama-tempat'));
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

  testWidgets('Tahukah Kamu: semua kartu satu bentuk dan bisa digeser', (
    tester,
  ) async {
    await start(tester);
    final cards = tester.widgetList<FactCard>(find.byType(FactCard)).toList();
    expect(cards, hasLength(greaterThan(1)));
    expect({for (final c in cards) c.article.id}, hasLength(cards.length));
    final heights = {
      for (final e in find.byType(FactCard).evaluate()) e.size!.height,
    };
    expect(heights, hasLength(1));
    // Tiap kartu punya tombol jawaban, dan tidak ada yang memakai maskot.
    for (final e in find.byType(FactCard).evaluate()) {
      final card = find.byWidget(e.widget);
      expect(
        find.descendant(of: card, matching: find.text('Lihat jawabannya')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.byType(MascotFigure)),
        findsNothing,
      );
    }

    final first = find.byType(FactCard).first;
    await tester.ensureVisible(first);
    await tester.pumpAndSettle();
    await tester.drag(first, const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(FactCard).at(1)).dx, closeTo(20, 0.5));
    await tester.tap(find.byType(FactCard).at(1));
    await tester.pumpAndSettle();
    expect(find.byType(FactCard), findsNothing);
    expect(find.text(cards[1].article.title), findsOneWidget);
  });

  testWidgets('iuran PB: nominal per bulan dan per sesi', (tester) async {
    final c = await start(tester);
    await open(tester, c, '/pb/pb-smash-surabaya');
    await tester.scrollUntilVisible(
      find.byType(PbFees),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('per bulan, member tetap'), findsOneWidget);
    expect(find.text('per sesi, insidental'), findsOneWidget);
  });

  testWidgets('PB dengan satu jenis iuran: satu nominal', (tester) async {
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
            body: ListView(children: [PbFees(pb: pb(types))]),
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
