import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/yb_brand.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/pages/contact_sheet.dart';
import 'package:yukbadmin/features/pb/pages/detail_page.dart';
import 'package:yukbadmin/features/pb/pages/fee_cards.dart';
import 'package:yukbadmin/features/pb/pages/public_members.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';

const _photo = 'https://contoh.id/hana.jpg';

PbSession _session(int weekday) => PbSession(
  weekday: weekday,
  startHour: 19,
  startMinute: 0,
  endHour: 22,
  endMinute: 0,
  venue: 'GOR Uji',
);

Pb _pb({
  String about = 'PB santai.',
  List<String> rules = const ['Datang 10 menit lebih awal', 'Bawa raket'],
  Set<MemberType> types = const {MemberType.tetap, MemberType.insidental},
  bool levelTest = false,
  bool open = true,
  int memberCount = 26,
  Level min = Level.f,
  Level max = Level.c,
  List<int> days = const [2],
  String? photo,
  int? monthly,
}) => Pb(
  id: 'pb-uji',
  name: 'PB Uji',
  venue: 'GOR Uji',
  district: 'Gubeng',
  area: 'Surabaya',
  memberCount: memberCount,
  quota: 30,
  minLevel: min,
  maxLevel: max,
  memberTypes: types,
  feePerSession: 35000,
  monthlyFee: monthly,
  sessions: [for (final d in days) _session(d)],
  about: about,
  rules: rules,
  manager: PbManager(
    name: 'Hana Kirana',
    whatsapp: '6281234567890',
    photoPath: photo,
  ),
  openForNewMembers: open,
  artSeed: 0,
  levelTest: levelTest,
);

class _Repo implements PbRepository {
  const _Repo(this.pb);

  final Pb pb;

  @override
  Future<List<Pb>> fetchAll() async => [pb];
}

void main() {
  Future<ProviderContainer> open(
    WidgetTester tester,
    Pb pb, {
    PlayerPreferences prefs = const PlayerPreferences(),
    List<PublicMember> members = const [],
    // Cukup tinggi supaya semua bagian terbangun.
    Size size = const Size(390, 3200),
    double textScale = 1,
    double statusBar = 0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(top: statusBar);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final c = ProviderContainer(
      overrides: [
        pbRepositoryProvider.overrideWithValue(_Repo(pb)),
        publicMembersProvider.overrideWith((ref, id) async => members),
      ],
    );
    addTearDown(c.dispose);
    c.read(sessionProvider.notifier).signInDemo();
    c.read(preferencesProvider.notifier).save(prefs);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: buildYbTheme(),
          home: const PbDetailPage(pbId: 'pb-uji'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return c;
  }

  group('Pengurus', () {
    testWidgets('memakai foto profil pemilik PB', (tester) async {
      await open(tester, _pb(photo: _photo));
      final row = find.widgetWithText(YbListRow, 'Hana Kirana');
      final avatar = tester.widget<YbAvatar>(
        find.descendant(of: row, matching: find.byType(YbAvatar)),
      );
      expect(avatar.photoPath, _photo);
    });

    testWidgets('tanpa foto memakai inisial', (tester) async {
      await open(tester, _pb());
      expect(find.text('HK'), findsOneWidget);
    });

    testWidgets('lembar kontak memakai foto yang sama', (tester) async {
      await open(tester, _pb(photo: _photo));
      showContactSheet(
        tester.element(find.byType(YbCollapsingTitle)),
        _pb(photo: _photo),
      ).ignore();
      await tester.pumpAndSettle();
      final avatar = tester.widget<YbAvatar>(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(YbAvatar),
        ),
      );
      expect(avatar.photoPath, _photo);
    });
  });

  group('Kecocokan', () {
    testWidgets('level dan hari cocok', (tester) async {
      await open(
        tester,
        _pb(),
        prefs: const PlayerPreferences(level: Level.d, weekdays: {2, 4}),
      );
      expect(find.text('Levelmu D, cocok di sini.'), findsOneWidget);
      expect(find.text('Hari Selasa cocok dengan harimu.'), findsOneWidget);
    });

    testWidgets('yang tidak cocok disebut apa adanya', (tester) async {
      await open(
        tester,
        _pb(min: Level.b, max: Level.b, days: [3, 6]),
        prefs: const PlayerPreferences(level: Level.f, weekdays: {2}),
      );
      expect(find.text('Levelmu F, PB ini di atasmu.'), findsOneWidget);
      expect(find.text('Harimu Selasa, beda dengan PB ini.'), findsOneWidget);
    });

    testWidgets('level pemain di atas batas PB', (tester) async {
      await open(tester, _pb(), prefs: const PlayerPreferences(level: Level.a));
      expect(find.text('Levelmu A, PB ini di bawahmu.'), findsOneWidget);
    });

    testWidgets('tanpa preferensi tidak tampil', (tester) async {
      await open(tester, _pb());
      expect(find.textContaining('Levelmu'), findsNothing);
      expect(find.textContaining('arimu'), findsNothing);
    });
  });

  group('Level yang diterima', () {
    testWidgets('batang level, jenis member, dan tes level', (tester) async {
      await open(tester, _pb(levelTest: true));
      expect(find.text('Level yang diterima'), findsOneWidget);
      expect(find.text('F sampai C'), findsOneWidget);
      expect(
        find.text('Menerima member tetap dan insidental.'),
        findsOneWidget,
      );
      expect(find.textContaining('Ada tes level'), findsOneWidget);
    });

    testWidgets('satu jenis saja disebut khusus', (tester) async {
      await open(tester, _pb(types: {MemberType.tetap}));
      expect(find.textContaining('Khusus member tetap'), findsOneWidget);
      expect(find.textContaining('insidental'), findsNothing);
      expect(find.textContaining('Ada tes level'), findsNothing);
    });
  });

  group('Aturan main', () {
    testWidgets('bernomor, bukan centang', (tester) async {
      await open(tester, _pb());
      final board = find.byKey(const ValueKey('aturan-main'));
      for (final text in ['1', '2', 'Bawa raket']) {
        expect(
          find.descendant(of: board, matching: find.text(text)),
          findsOneWidget,
        );
      }
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
    });

    testWidgets('tidak tampil kalau belum diisi', (tester) async {
      await open(tester, _pb(rules: const []));
      expect(find.text('Aturan main'), findsNothing);
    });
  });

  testWidgets('Jadwal: hari dan jamnya, tempatnya tidak diulang dari Lokasi', (
    tester,
  ) async {
    await open(tester, _pb(days: [2, 6]));
    expect(find.text('2 kali seminggu'), findsOneWidget);
    expect(find.text('Selasa'), findsOneWidget);
    expect(find.text('Sabtu'), findsOneWidget);
    expect(find.text('19.00–22.00'), findsNWidgets(2));
    expect(find.text('GOR Uji'), findsNothing);
    // Di foto dan di bagian Lokasi.
    expect(find.text('GOR Uji, Gubeng, Surabaya'), findsNWidgets(2));
  });

  testWidgets('Jadwal kosong bilang harus tanya siapa', (tester) async {
    await open(tester, _pb(days: const []));
    expect(find.textContaining('Tanya pengurus kapan'), findsOneWidget);
    expect(find.textContaining('kali seminggu'), findsNothing);
  });

  group('Iuran', () {
    Finder inFees(String text) =>
        find.descendant(of: find.byType(PbFees), matching: find.text(text));

    testWidgets('tetap dan insidental: dua nominal', (tester) async {
      await open(tester, _pb(monthly: 120000));
      expect(inFees('Rp120.000'), findsOneWidget);
      expect(inFees('per bulan, member tetap'), findsOneWidget);
      expect(inFees('Rp35.000'), findsOneWidget);
      expect(inFees('per sesi, insidental'), findsOneWidget);
      expect(find.text('Member tetap Rp120.000 per bulan'), findsOneWidget);
    });

    testWidgets('tanpa iuran bulanan: harga per sesi untuk semua member', (
      tester,
    ) async {
      await open(tester, _pb());
      expect(inFees('per sesi'), findsOneWidget);
      expect(find.textContaining('per bulan'), findsNothing);
      expect(inFees('Bayarnya di luar app.'), findsOneWidget);
    });
  });

  testWidgets('Tentang tidak tampil kalau kosong', (tester) async {
    await open(tester, _pb(about: '  '));
    expect(find.text('Tentang'), findsNothing);
    expect(find.text('Jadwal'), findsOneWidget);
  });

  testWidgets('tombol atas sejajar dengan judul bilah ringkas', (tester) async {
    for (final (scale, statusBar) in [(1.0, 0.0), (1.0, 32.0), (2.2, 32.0)]) {
      await open(
        tester,
        _pb(),
        size: const Size(360, 800),
        textScale: scale,
        statusBar: statusBar,
      );
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
      await tester.pumpAndSettle();
      // Judul besar di hero rata kiri, judul bilah ringkas di tengah.
      final title = find.byWidgetPredicate(
        (w) =>
            w is RichText &&
            w.text.toPlainText() == 'PB Uji' &&
            w.textAlign == TextAlign.center,
      );
      final y = tester.getCenter(title).dy;
      expect(
        tester.getCenter(find.byType(YbBackButton)).dy,
        moreOrLessEquals(y, epsilon: 0.6),
      );
      expect(
        tester.getCenter(find.byTooltip('Simpan PB')).dy,
        moreOrLessEquals(y, epsilon: 0.6),
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
    for (final (pb, prefs, members) in [
      (
        _pb(levelTest: true, days: [2, 4, 6]),
        const PlayerPreferences(level: Level.d, weekdays: {2, 4, 6}),
        [
          for (var i = 0; i < 12; i++)
            PublicMember(name: 'Pemain Uji $i', level: Level.d),
        ],
      ),
      (
        _pb(
          about: '',
          rules: const [],
          days: const [],
          types: {MemberType.insidental},
          open: false,
          memberCount: 0,
        ),
        const PlayerPreferences(level: Level.s, weekdays: {1, 2, 3}),
        const <PublicMember>[],
      ),
    ]) {
      await open(
        tester,
        pb,
        prefs: prefs,
        members: members,
        size: const Size(320, 640),
        textScale: 1.3,
      );
      for (var i = 0; i < 8; i++) {
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
    }
  });
}
