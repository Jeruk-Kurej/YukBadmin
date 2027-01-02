import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/data/photo_note_reader.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';
import 'package:yukbadmin/features/pb_plus/pb_plus_page.dart';
import 'package:yukbadmin/features/pb_plus/pb_plus_models.dart';
import 'package:yukbadmin/features/pb_plus/pb_plus_providers.dart';
import 'test_helpers.dart';

/// Picker palsu: tidak membuka kamera, langsung memberi path contoh.
class _FakePicker implements PhotoPicker {
  _FakePicker({this.fail = false});

  final bool fail;

  @override
  Future<String?> pick(PhotoSource source) async {
    if (fail) throw Exception('akses ditolak');
    return '/foto-uji/catatan.jpg';
  }
}

/// Pembaca palsu: tidak memanggil server, langsung memberi hasil.
class _FakeReader implements PhotoNoteReader {
  _FakeReader({this.rows = const [], this.error});

  final List<ImportRow> rows;
  final String? error;
  String? lastPath;

  @override
  Future<List<ImportRow>> read(String photoPath, {String? pbId}) async {
    lastPath = photoPath;
    if (error != null) throw PhotoNoteException(error!);
    return rows;
  }
}

const _pb = Pb(
  id: 'pb-milikku',
  name: 'PB Uji',
  venue: 'GOR Uji',
  district: 'Gubeng',
  area: 'Surabaya Timur',
  memberCount: 0,
  quota: 30,
  minLevel: Level.d,
  maxLevel: Level.b,
  memberTypes: {MemberType.tetap},
  feePerSession: 150000,
  sessions: [
    PbSession(
      weekday: 3,
      startHour: 19,
      startMinute: 0,
      endHour: 22,
      endMinute: 0,
      venue: 'GOR Uji',
    ),
  ],
  about: 'Santai',
  rules: [],
  manager: PbManager(name: 'Bryan Carlie', whatsapp: '6281234567890'),
  openForNewMembers: true,
  artSeed: 0,
);

const _twoRows = [
  ImportRow(
    name: 'Andi Pratama',
    type: MemberType.tetap,
    amount: 300000,
    paid: true,
    source: 'Andi Pratama 300rb ✓',
  ),
  ImportRow(
    name: 'Bel',
    type: MemberType.insidental,
    needsReview: true,
    reason: 'Tulisan nama kurang jelas',
    source: 'Bel... (tamu)',
  ),
];

void main() {
  group('jawaban server', () {
    test('baris dibaca lengkap dan baris tanpa nama dilewati', () {
      final rows = rowsFromJson({
        'rows': [
          {
            'name': ' Andi Pratama ',
            'type': 'tetap',
            'amount': 300000,
            'paid': true,
            'needsReview': false,
            'reason': null,
            'source': 'Andi Pratama 300rb lunas',
          },
          {
            'name': 'Cahyo',
            'type': 'insidental',
            'amount': null,
            'paid': null,
            'needsReview': true,
            'reason': null,
            'source': 'Cahyo?',
          },
          {'name': '  ', 'type': 'tetap'},
        ],
      });
      expect(rows, hasLength(2));
      expect(rows[0].name, 'Andi Pratama');
      expect(rows[0].amount, 300000);
      expect(rows[0].paid, isTrue);
      expect(rows[0].needsReview, isFalse);
      expect(rows[1].type, MemberType.insidental);
      expect(rows[1].paid, isNull);
      // Perlu dicek tanpa alasan dari server tetap diberi alasan.
      expect(rows[1].reason, 'Cek lagi baris ini');
    });

    test('jawaban rusak memberi pesan yang bisa ditampilkan', () {
      expect(
        () => rowsFromJson({'error': 'x'}),
        throwsA(isA<PhotoNoteException>()),
      );
      expect(rowsFromJson('{"rows": []}'), isEmpty);
    });

    test('jenis berkas dari ekstensi', () {
      expect(mediaTypeFor('/a/b.PNG'), 'image/png');
      expect(mediaTypeFor('/a/b.webp'), 'image/webp');
      expect(mediaTypeFor('/a/b.jpg'), 'image/jpeg');
      expect(mediaTypeFor('/a/b.heic'), 'image/jpeg');
    });
  });

  group('impor dari foto', () {
    Future<ProviderContainer> start(
      WidgetTester tester, {
      PhotoNoteReader? reader,
      PhotoPicker? picker,
      PbPlusStatus? status,
      Size size = const Size(390, 844),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            photoNoteReaderProvider.overrideWithValue(reader),
            if (status != null)
              pbPlusStatusProvider.overrideWith((ref) async => status),
            photoPickerProvider.overrideWithValue(picker ?? _FakePicker()),
          ],
          child: const YukBadminApp(),
        ),
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
      c.read(sessionProvider.notifier).signInDemo();
      c.read(manageProvider.notifier).registerPb(_pb);
      await tester.pumpAndSettle();
      c.read(routerProvider).push('/impor');
      await tester.pumpAndSettle();
      return c;
    }

    testWidgets('tanpa server, tab Foto memberi tahu belum tersedia', (
      tester,
    ) async {
      await start(tester);
      expect(find.text('Foto (segera)'), findsOneWidget);
      await tester.tap(find.text('Foto (segera)'));
      await tester.pumpAndSettle();
      expect(find.text('Baca foto catatan belum tersedia'), findsOneWidget);
      expect(find.text('Kamera'), findsNothing);
    });

    testWidgets('foto dibaca lalu hasilnya diperiksa dulu', (tester) async {
      final reader = _FakeReader(rows: _twoRows);
      await start(tester, reader: reader);
      await tester.tap(find.text('Foto'));
      await tester.pumpAndSettle();
      expect(find.textContaining('dibaca AI Google'), findsOneWidget);

      await tester.tap(find.text('Kamera'));
      await tester.pumpAndSettle();
      expect(reader.lastPath, '/foto-uji/catatan.jpg');
      expect(find.text('Periksa hasil'), findsOneWidget);
      expect(find.text('Semua 2'), findsOneWidget);
      expect(find.text('Perlu dicek 1'), findsOneWidget);
    });

    PbPlusStatus plan({bool plus = false, int used = 0}) => PbPlusStatus(
      plus: plus,
      activeMembers: 0,
      config: PbPlusConfig.fallback,
      notesUsed: used,
    );

    testWidgets('PB Gratis melihat sisa foto percobaannya', (tester) async {
      await start(tester, reader: _FakeReader(), status: plan(used: 2));
      await tester.tap(find.text('Foto'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Sisa 3 dari 5 foto percobaan'),
        findsOneWidget,
      );
    });

    testWidgets('jatah habis: diarahkan ke PB Plus atau tempel teks', (
      tester,
    ) async {
      await start(
        tester,
        reader: _FakeReader(),
        status: plan(used: 5),
        size: const Size(320, 640),
      );
      await tester.tap(find.text('Foto'));
      await tester.pumpAndSettle();
      expect(find.text('Foto percobaanmu sudah habis'), findsOneWidget);
      expect(find.text('Kamera'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Lihat PB Plus'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lihat PB Plus'));
      await tester.pumpAndSettle();
      expect(find.byType(PbPlusPage), findsOneWidget);
    });

    testWidgets('PB Plus tidak melihat hitungan percobaan', (tester) async {
      await start(
        tester,
        reader: _FakeReader(),
        status: plan(plus: true, used: 40),
      );
      await tester.tap(find.text('Foto'));
      await tester.pumpAndSettle();
      expect(find.textContaining('percobaan'), findsNothing);
      expect(find.text('Kamera'), findsOneWidget);
    });

    testWidgets('galat dari server dan hasil kosong ditampilkan', (
      tester,
    ) async {
      await start(
        tester,
        reader: _FakeReader(error: 'Foto terlalu besar. Maksimal 5 MB.'),
      );
      await tester.tap(find.text('Foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Galeri'));
      await tester.pumpAndSettle();
      expect(find.text('Foto terlalu besar. Maksimal 5 MB.'), findsOneWidget);
      expect(find.text('Periksa hasil'), findsNothing);
    });

    testWidgets('foto tanpa nama memberi saran', (tester) async {
      await start(tester, reader: _FakeReader());
      await tester.tap(find.text('Foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kamera'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Tidak ada nama yang terbaca dari foto'),
        findsOneWidget,
      );
    });

    testWidgets('kamera ditolak memberi petunjuk izin', (tester) async {
      await start(
        tester,
        reader: _FakeReader(rows: _twoRows),
        picker: _FakePicker(fail: true),
      );
      await tester.tap(find.text('Foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kamera'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Izinkan akses kamera'), findsOneWidget);
    });

    testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await start(
        tester,
        reader: _FakeReader(error: 'Gagal membaca foto. Coba lagi.'),
        size: const Size(320, 640),
      );
      await reveal(tester, find.text('Foto'));
      await tester.tap(find.text('Foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kamera'));
      await tester.pumpAndSettle();
      expect(find.text('Gagal membaca foto. Coba lagi.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
