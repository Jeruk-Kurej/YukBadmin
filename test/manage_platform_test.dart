import 'dart:async';
import 'dart:io';
import 'dart:ui' show SemanticsAction;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/platform.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/app/theme_mode.dart';
import 'package:yukbadmin/core/widgets/date_picker.dart' show datePickerChannel;
import 'package:yukbadmin/core/widgets/pull_down.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/manage/data/geocoding.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/pages/join_requests_section.dart';
import 'package:yukbadmin/features/manage/pages/location_field.dart';
import 'package:yukbadmin/features/manage/pages/members_page.dart';
import 'package:yukbadmin/features/manage/pages/pb_picker.dart';
import 'package:yukbadmin/features/manage/pages/sessions_page.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/join_request.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

import 'test_helpers.dart';

const _both = TargetPlatformVariant({
  TargetPlatform.iOS,
  TargetPlatform.android,
});

/// Layar pengurus di dua gaya: kontrol, konfirmasi, keadaan galat, mode
/// gelap, dan aksesibilitas.
void main() {
  // Font asli, supaya lebar tulisan sama dengan di HP.
  setUpAll(() async {
    final fonts = {
      YbFonts.isi: 'PlusJakartaSans',
      YbFonts.judul: 'BricolageGrotesque',
    };
    for (final e in fonts.entries) {
      final loader = FontLoader(e.key);
      for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
        if (f.path.contains(e.value)) {
          loader.addFont(
            Future.value(ByteData.sublistView(f.readAsBytesSync())),
          );
        }
      }
      await loader.load();
    }
  });

  Future<ProviderContainer> start(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
    String at = '/kelola/jadwal',
    String? open,
    bool withPb = true,
    GeocodingService geocoding = const FakeGeocoding(),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTilesEnabledProvider.overrideWithValue(false),
          geocodingProvider.overrideWithValue(geocoding),
          nowProvider.overrideWithValue(() => DateTime(2026, 12, 22, 11)),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    if (withPb) {
      final seed = (await const SeedPbRepository().fetchAll()).first;
      c
          .read(manageProvider.notifier)
          .registerPb(copyPb(seed, id: 'pb-milikku'));
    }
    await tester.pumpAndSettle();
    c.read(routerProvider).go(withPb ? at : '/akun');
    await tester.pumpAndSettle();
    if (open != null) {
      unawaited(c.read(routerProvider).push(open));
      await tester.pumpAndSettle();
    }
    return c;
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// Sesi dengan [names] yang hadir, iurannya dihitung per match.
  Future<String> matchSession(ProviderContainer c, List<String> names) async {
    final manage = c.read(manageProvider.notifier)
      ..setDuesSystem(
        const DuesSystem(
          timing: DuesTiming.perOrang,
          usageMode: UsageMode.perMatch,
        ),
      );
    final ids = {
      for (final n in names)
        manage.addMember(name: n, type: MemberType.tetap).id,
    };
    final event = c.read(manageProvider).events.first.id;
    manage.saveAttendance(event, ids);
    return event;
  }

  const names = [
    'Andi Pratama',
    'Bella Kusuma',
    'Cahyo Wibowo',
    'Dewi Anggraini',
    'Eko Santoso',
    'Fajar Nugroho',
    'Gilang Ramadhan',
    'Hendra Setiawan',
  ];

  group('Buat sesi', () {
    testWidgets('pilihan pengulangan memakai menu bersama', (tester) async {
      await start(tester, size: const Size(320, 640), textScale: 1.3);
      unawaited(
        showCreateSessionSheet(tester.element(find.byType(SchedulePage))),
      );
      await tester.pumpAndSettle();
      expect(find.bySubtype<DropdownButton<Object?>>(), findsNothing);
      await tap(tester, find.byKey(const Key('ulangi')));
      await tap(tester, find.byKey(const Key('pola')));
      expect(tester.takeException(), isNull);
      // Pilihan yang panjang turun baris, tidak keluar layar.
      final long = find.text('Setiap 1 minggu, pada hari Rabu').last;
      expect(tester.getRect(long).right, lessThanOrEqualTo(320));
      expect(tester.getSize(long).height, greaterThan(40));
      await tap(tester, find.text('Khusus…').last);
      await tap(tester, find.byKey(const Key('satuan')));
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('bulan').last);
      expect(find.text('bulan'), findsOneWidget);
      // Tanggal akhirnya dipilih di pemilih tanggal: kalender asli di iPhone,
      // pemilih Material di Android.
      var native = 0;
      const picker = MethodChannel(datePickerChannel);
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(picker, (call) async {
        native++;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(picker, null));
      await tap(tester, find.byKey(const Key('sampai')));
      expect(tester.takeException(), isNull);
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        expect(native, 1);
      } else {
        expect(find.byType(DatePickerDialog), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      // Satuan memakai menu bersama; sakelarnya tetap bernama.
      expect(find.bySubtype<YbPullDown<Object?>>(), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Ulangi')), findsWidgets);
      expect(tester.takeException(), isNull);
    }, variant: _both);
  });

  group('Kehadiran', () {
    testWidgets('tanda hadir terbaca dan bisa ditekan lewat pembaca layar', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final c = await start(tester);
      c
          .read(manageProvider.notifier)
          .addMember(name: 'Andi', type: MemberType.tetap);
      // Kehadiran dicatat mulai hari sesinya.
      final id = c
          .read(manageProvider.notifier)
          .addEvent(
            title: 'Latihan sore',
            start: DateTime(2026, 12, 22, 18),
            durationMinutes: 120,
            venue: 'GOR Uji',
          )
          .id;
      unawaited(c.read(routerProvider).push('/sesi/$id/kehadiran'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('baris-Andi')),
          matching: find.text('Tidak hadir'),
        ),
        findsOneWidget,
      );
      final row = find.bySemanticsLabel(RegExp('^Andi, '));
      final node = tester.getSemantics(row);
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      node.owner!.performAction(node.id, SemanticsAction.tap);
      await tester.pumpAndSettle();
      expect(find.text('Simpan 1 hadir'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('baris-Andi')),
          matching: find.text('Hadir'),
        ),
        findsOneWidget,
      );
      expect(
        tester.getSemantics(row),
        isSemantics(isChecked: true, hasCheckedState: true),
      );
      semantics.dispose();
    }, variant: _both);

    testWidgets('ubah sesi: area sentuh cukup dan ada aksi tekan', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await start(tester);
      // Tombol ubahnya ada di halaman sesi.
      await tap(tester, find.text('Buka sesi'));
      final node = tester.getSemantics(
        find.ancestor(
          of: find.byTooltip('Ubah sesi'),
          matching: find.byType(IconButton),
        ),
      );
      expect(node.rect.height, greaterThanOrEqualTo(ybMinTap));
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      semantics.dispose();
    }, variant: _both);
  });

  testWidgets('kolom cari member putih polos di kepala malam', (tester) async {
    final c = await start(tester, at: '/kelola/member');
    c
        .read(manageProvider.notifier)
        .addMember(name: 'Andi', type: MemberType.tetap);
    await tester.pumpAndSettle();
    BorderSide side() => tester
        .widget<TextField>(find.byType(TextField))
        .decoration!
        .enabledBorder!
        .borderSide;
    expect(side(), BorderSide.none);
  });

  testWidgets('tombol ganti PB cukup tinggi untuk ditekan', (tester) async {
    await start(tester, at: '/kelola/beranda');
    final line = find.descendant(
      of: find.byType(PbSwitcher),
      matching: find.byType(InkWell),
    );
    expect(tester.getSize(line.first).height, greaterThanOrEqualTo(ybMinTap));
  }, variant: _both);

  group('Terima permintaan', () {
    Future<void> openSheet(WidgetTester tester, {double textScale = 1}) async {
      final c = await start(
        tester,
        at: '/kelola/member',
        size: textScale == 1 ? const Size(390, 844) : const Size(320, 640),
        textScale: textScale,
      );
      c.read(manageProvider.notifier)
        ..addMember(name: 'Rina P.', type: MemberType.tetap)
        ..addMember(name: 'Andi', type: MemberType.tetap);
      await tester.pumpAndSettle();
      unawaited(
        showAcceptJoinSheet(
          tester.element(find.byType(MembersPage)),
          JoinRequest(
            id: 'jr-1',
            pbId: 'pb-milikku',
            account: 'rina@contoh.id',
            name: 'Rina Pratiwi',
            whatsapp: '6282222222222',
            createdAt: DateTime(2026, 12, 20),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('pilihan tunggal sesuai platform, di atas menu bawah', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await openSheet(tester);
      expect(find.byType(RadioListTile<String?>), findsNothing);
      expect(
        find.byIcon(
          ybIos
              ? Icons.check_circle_rounded
              : Icons.radio_button_checked_rounded,
        ),
        findsOneWidget,
      );
      // Menu bawah tertutup tirai lembar, jadi tidak bisa ditekan.
      expect(find.text('Jadwal').hitTestable(), findsNothing);

      final other = find.bySemanticsLabel(RegExp('Tambah sebagai member baru'));
      expect(
        tester.getSemantics(other),
        isSemantics(
          isChecked: false,
          hasCheckedState: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
        ),
      );
      await tap(tester, find.text('Tambah sebagai member baru'));
      expect(
        tester.getSemantics(other),
        isSemantics(isChecked: true, hasCheckedState: true),
      );
      semantics.dispose();
    }, variant: _both);

    testWidgets('muat di layar kecil dan teks besar', (tester) async {
      await openSheet(tester, textScale: 1.3);
      await tap(tester, find.text('Tambah sebagai member baru'));
      expect(tester.takeException(), isNull);
    }, variant: _both);
  });

  testWidgets('mencari lokasi memakai indikator memuat bersama', (
    tester,
  ) async {
    final geo = _SlowGeocoding();
    await start(tester, open: '/daftar-pb', withPb: false, geocoding: geo);
    final field = find.descendant(
      of: find.byType(LocationField),
      matching: find.byType(TextField),
    );
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    await tester.enterText(field, 'GOR Kertajaya');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Cari lokasi'));
    await tester.pump();
    expect(find.byType(YbLoading), findsOneWidget);
    expect(
      find.byType(CupertinoActivityIndicator),
      ybIos ? findsOneWidget : findsNothing,
    );
    geo.done.complete([FakeGeocoding.place]);
    await tester.pumpAndSettle();
    expect(find.byType(YbLoading), findsNothing);
    // Di iOS, Form membacakan galat isian setelah jeda satu detik.
    await tester.pump(const Duration(seconds: 1));
  }, variant: _both);

  group('Catat per match', () {
    for (final width in [320.0, 360.0]) {
      testWidgets('lembar "Pilih 4 pemain" muat di lebar ${width.round()}', (
        tester,
      ) async {
        final c = await start(tester, size: Size(width, 640), textScale: 1.3);
        final id = await matchSession(c, names);
        final players = c.read(manageProvider).members.map((m) => m.id);
        c.read(manageProvider.notifier).setMatches(id, [
          MatchRecord(
            court: 1,
            players: players.take(4).toList(),
            shuttles: 12,
          ),
        ]);
        unawaited(c.read(routerProvider).push('/sesi/$id/pemakaian'));
        await tester.pumpAndSettle();
        await tap(tester, find.text('Match 1 · Lapangan 1'));
        expect(find.text('Pilih 4 pemain'), findsOneWidget);
        expect(tester.takeException(), isNull);
        // Pemain kelima memunculkan pesan galat; lembar tetap muat.
        await tap(tester, find.text('Eko'));
        expect(
          find.text('Satu match berisi 4 pemain. Lepas satu dulu.'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        // Satu kata utuh dalam satu baris.
        final label = tester.renderObject<RenderBox>(find.text('Shuttlecock'));
        expect(label.size.height, lessThan(30));
        for (final tip in ['Tambah Shuttlecock', 'Tambah Lapangan']) {
          final r = tester.getRect(find.byTooltip(tip));
          expect(r.right, lessThanOrEqualTo(width), reason: tip);
        }
      }, variant: _both);
    }

    testWidgets('catat per orang muat di layar kecil', (tester) async {
      final c = await start(tester, size: const Size(320, 640), textScale: 1.3);
      final id = await matchSession(c, names);
      c
          .read(manageProvider.notifier)
          .setDuesSystem(const DuesSystem(timing: DuesTiming.perOrang));
      unawaited(c.read(routerProvider).push('/sesi/$id/pemakaian'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Tambah Shuttlecock'), findsWidgets);
      expect(tester.takeException(), isNull);
    }, variant: _both);

    testWidgets('"Hapus match" bertanya dulu', (tester) async {
      final c = await start(tester);
      final id = await matchSession(c, names);
      final players = c.read(manageProvider).members.map((m) => m.id);
      c.read(manageProvider.notifier).setMatches(id, [
        MatchRecord(court: 1, players: players.take(4).toList()),
      ]);
      List<MatchRecord> matches() =>
          c.read(manageProvider).eventById(id)!.matches;
      unawaited(c.read(routerProvider).push('/sesi/$id/pemakaian'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Match 1 · Lapangan 1'));
      await tap(tester, find.text('Hapus match'));
      expect(find.text('Hapus match ini?'), findsOneWidget);
      await tap(tester, find.text('Batal'));
      expect(matches(), hasLength(1));
      expect(find.text('Pilih 4 pemain'), findsOneWidget);
      await tap(tester, find.text('Hapus match'));
      await tap(tester, find.text('Hapus match').last);
      expect(matches(), isEmpty);
      expect(find.text('Pilih 4 pemain'), findsNothing);
    }, variant: _both);
  });

  testWidgets('tagihan sesi yang sudah dihapus tidak kosong', (tester) async {
    final c = await start(tester, open: '/sesi/tidak-ada/tagihan');
    expect(find.text('Sesi ini sudah tidak ada'), findsOneWidget);
    await tap(tester, find.text('Kembali'));
    expect(c.read(routerProvider).state.matchedLocation, '/kelola/jadwal');
  });

  group('tulisan tombol yang jelas', () {
    testWidgets('status lunas', (tester) async {
      final c = await start(tester);
      final manage = c.read(manageProvider.notifier);
      final andi = manage.addMember(name: 'Andi', type: MemberType.tetap);
      final id = c.read(manageProvider).events.first.id;
      manage
        ..saveAttendance(id, {andi.id})
        ..markCash(id, andi.id);
      unawaited(c.read(routerProvider).push('/sesi/$id/iuran'));
      await tester.pumpAndSettle();
      bool paid() => c.read(manageProvider).eventById(id)!.dues[andi.id]!.paid;
      await tap(tester, find.text('Batalkan lunas'));
      expect(find.text('Ya'), findsNothing);
      await tap(tester, find.text('Tetap lunas'));
      expect(paid(), isTrue);
      await tap(tester, find.text('Batalkan lunas'));
      await tap(tester, find.text('Tandai belum lunas'));
      expect(paid(), isFalse);
    }, variant: _both);

    testWidgets('undangan pengurus', (tester) async {
      final c = await start(tester, open: '/kelola/pengurus');
      final manage = c.read(manageProvider.notifier);
      final id = manage.acceptJoin(
        account: 'sari@contoh.id',
        name: 'Sari Dewi',
        whatsapp: '6281111111111',
        level: null,
        type: MemberType.tetap,
      );
      manage.recordInvite(
        c.read(manageProvider).members.firstWhere((m) => m.id == id),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Batalkan undangan Sari Dewi'));
      expect(find.text('Batal'), findsNothing);
      await tap(tester, find.text('Biarkan undangan'));
      expect(c.read(manageProvider).coManagers, hasLength(1));
      await tap(tester, find.byTooltip('Batalkan undangan Sari Dewi'));
      await tap(tester, find.text('Batalkan undangan'));
      expect(c.read(manageProvider).coManagers, isEmpty);
    }, variant: _both);
  });

  group('data gagal dimuat', () {
    const raw = 'PostgrestException(message: JWT expired, code: PGRST301)';

    testWidgets('Beranda menjelaskan tanpa pesan mentah server', (
      tester,
    ) async {
      final c = await start(
        tester,
        at: '/kelola/beranda',
        size: const Size(320, 640),
        textScale: 1.3,
      );
      c.read(manageLoadErrorProvider.notifier).set(raw);
      await tester.pumpAndSettle();
      expect(find.textContaining('Postgrest'), findsNothing);
      expect(find.textContaining('kirim pesan ini'), findsNothing);
      expect(find.text('Punya catatan member lama?'), findsNothing);
      await tester.ensureVisible(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Periksa koneksi internetmu'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, variant: _both);

    testWidgets('daftar member tidak mengaku kosong', (tester) async {
      final c = await start(tester, at: '/kelola/member');
      expect(find.text('Belum ada member'), findsOneWidget);
      c.read(manageLoadErrorProvider.notifier).set(raw);
      await tester.pumpAndSettle();
      expect(find.text('Belum ada member'), findsNothing);
      expect(find.text('Internet terputus'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });
  });

  group('langkah Daftarkan PB', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
      return x > y ? x / y : y / x;
    }

    for (final dark in [false, true]) {
      testWidgets('langkah aktif menonjol, mode ${dark ? 'gelap' : 'terang'}', (
        tester,
      ) async {
        addTearDown(() => YbColors.use(Brightness.light));
        final c = await start(tester, open: '/daftar-pb', withPb: false);
        c
            .read(themeModeProvider.notifier)
            .set(dark ? ThemeMode.dark : ThemeMode.light);
        await tester.pumpAndSettle();
        final bars = [
          for (final box in tester.widgetList<Container>(
            find.descendant(
              of: find.bySemanticsLabel('Langkah 1 dari 3'),
              matching: find.byType(Container),
            ),
          ))
            (box.decoration! as BoxDecoration).color!,
        ];
        expect(bars, hasLength(3));
        expect(contrast(bars[0], YbColors.bg), greaterThan(3));
        expect(
          contrast(bars[0], YbColors.bg),
          greaterThan(contrast(bars[1], YbColors.bg)),
        );
      });
    }
  });
}

/// Pencarian lokasi yang selesai hanya kalau disuruh.
class _SlowGeocoding extends FakeGeocoding {
  final done = Completer<List<GeoPlace>>();

  @override
  Future<List<GeoPlace>> search(String query) => done.future;
}
