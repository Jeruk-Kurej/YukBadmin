import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/manage/data/dues_note.dart';
import 'package:yukbadmin/features/manage/data/import_parser.dart';
import 'package:yukbadmin/features/manage/data/manage_codec.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/data/manage_sync.dart';
import 'package:yukbadmin/features/manage/pages/dues_note_page.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

final _now = DateTime(2026, 12, 24, 10);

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
  feePerSession: 40000,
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

Member _m(String id, String name) =>
    Member(id: id, name: name, type: MemberType.tetap);

final _members = [
  _m('andi', 'Andi Pratama'),
  _m('bella', 'Bella Kusuma'),
  _m('cahyo', 'Cahyo Wibowo'),
  _m('dewi1', 'Dewi Anggraini'),
  _m('dewi2', 'Dewi Lestari'),
  _m('eko', 'Eko Saputra'),
];

SessionEvent _event([Map<String, Due> dues = const {}]) => SessionEvent(
  id: 's1',
  title: 'Latihan rutin',
  start: DateTime(2026, 12, 23, 19),
  durationMinutes: 180,
  venue: 'GOR Uji',
  attendanceSaved: true,
  dues: dues,
);

ImportRow _row(String name, {int? amount, bool? paid, String source = ''}) =>
    ImportRow(
      name: name,
      type: MemberType.tetap,
      amount: amount,
      paid: paid,
      source: source,
    );

DuesNoteEntry _one(ImportRow row, [Map<String, Due> dues = const {}]) =>
    matchDuesNote([row], _members, _event(dues), 40000).single;

void main() {
  List<String> found(String name) => [
    for (final m in findMembers(name, _members).$1) m.id,
  ];

  group('Mencocokkan nama', () {
    test('panggilan, sapaan, singkatan, dan inisial', () {
      expect(found('Andi'), ['andi']);
      expect(found('mas ANDI'), ['andi']);
      expect(found('Pratama'), ['andi']);
      expect(found('Eko S.'), ['eko']);
      expect(found('Bella Kusuma Dewi'), ['bella']);
      expect(findMembers('Andi', _members).$2, isTrue);
    });

    test('nama yang sama persis menang', () {
      final members = [..._members, _m('andi2', 'Andi')];
      expect(findMembers('andi', members).$1.single.id, 'andi2');
    });

    test('dua orang mirip: pengurus yang memilih', () {
      final e = _one(_row('Dewi', paid: true));
      expect(e.memberId, isNull);
      expect(e.candidates, ['dewi1', 'dewi2']);
      expect(e.reason, contains('2 member'));
      // Yang ikut sesinya ditawarkan lebih dulu.
      final first = _one(_row('Dewi'), {'dewi2': const Due(amount: 40000)});
      expect(first.candidates.first, 'dewi2');
    });

    test('beda satu huruf ditawarkan, tidak langsung dipakai', () {
      final e = _one(_row('Andy'));
      expect(e.memberId, isNull);
      expect(e.candidates, ['andi']);
      expect(e.reason, contains('Andi Pratama'));
    });

    test('tidak dikenal: member baru, tanpa perlu dicek', () {
      final e = _one(_row('Rio', paid: true));
      expect(e.memberId, isNull);
      expect(e.candidates, isEmpty);
      expect(e.reason, isNull);
    });
  });

  group('Isi catatan', () {
    test('cara bayar dibaca dari tulisannya', () {
      expect(payMethodIn('Andi 40rb TF'), PayMethod.transfer);
      expect(payMethodIn('Andi 40rb cash'), PayMethod.tunai);
      expect(payMethodIn('Andi lunas'), isNull);
      expect(payMethodIn('Andi tf / tunai'), isNull);
    });

    test(
      'teks tempelan: "tunai" berarti lunas dan bukan bagian nama',
      () async {
        final rows = await const RuleBasedNoteParser().parse(
          'Andi 40rb tunai\nBella 40rb qris\nCahyo belum tf',
        );
        expect([for (final r in rows) r.name], ['Andi', 'Bella', 'Cahyo']);
        expect([for (final r in rows) r.paid], [true, true, false]);
      },
    );

    test('nominal: catatan, lalu tagihan, lalu iuran PB', () {
      expect(_one(_row('Andi', amount: 50000)).amount, 50000);
      expect(_one(_row('Andi')).amount, 40000);
      expect(
        _one(_row('Andi'), {'andi': const Due(amount: 60000)}).amount,
        60000,
      );
    });

    test('nominal beda dengan tagihannya harus dicek', () {
      final e = _one(_row('Andi', amount: 40000, paid: true), {
        'andi': const Due(amount: 60000),
      });
      expect(e.reason, contains('Rp60.000'));
      // Membayar sisanya bukan beda nominal.
      final rest = _one(_row('Andi', amount: 20000, paid: true), {
        'andi': const Due(amount: 60000, received: 40000),
      });
      expect(rest.reason, isNull);
      expect(rest.amount, 60000);
    });

    test('nominal yang tidak wajar tidak dipakai', () {
      final e = _one(_row('Andi', amount: 40000000));
      expect(e.amount, 40000);
      expect(e.reason, isNotNull);
    });

    test('yang lunas, dicek, atau batal tidak berubah', () {
      final proof = PaymentProof(path: 'a.jpg', sentAt: _now);
      for (final due in [
        const Due(amount: 40000, paid: true),
        Due(amount: 40000, proof: proof),
        Due(amount: 40000, cancelledAt: _now),
      ]) {
        final dues = {'andi': due};
        final e = _one(_row('Andi', amount: 10000, paid: false), dues);
        expect(e.reason, isNull);
        expect(e.changes(_event(dues)), isFalse);
      }
    });
  });

  group('Lunas transfer tanpa bukti', () {
    const due = Due(amount: 40000, paid: true, transferred: true);
    ManageState state(Due? d) => ManageState(
      pb: _pb,
      members: _members,
      events: [
        _event({'andi': ?d}),
      ],
    );
    List<SyncOp> ops(Due? a, Due? b) => [
      for (final o in diffManage(state(a), state(b)))
        if (o.table == 'dues') o,
    ];

    test('dibatalkan lunasnya: cara bayarnya ikut kosong', () {
      expect(due.paidByTransfer, isTrue);
      expect(due.copyWith(paid: false).transferred, isFalse);
      expect(due.withReminder(null).transferred, isTrue);
    });

    test('dikirim terpisah sesudah status lunasnya', () {
      for (final before in [null, const Due(amount: 40000)]) {
        final sent = ops(before, due);
        expect(sent, hasLength(2));
        expect(sent.first.values['paid'], isTrue);
        expect(sent.first.values.keys, isNot(contains('transferred')));
        expect(sent.last.values, {'transferred': true});
      }
      expect(ops(null, const Due(amount: 1, paid: true)), hasLength(1));
      expect(ops(due, due.copyWith(paid: false)).last.values, {
        'transferred': false,
      });
    });

    test('dibaca dari server lama dan baru, dan tersimpan di HP', () {
      expect(
        dueFromRow({'amount': 1, 'paid': true, 'transferred': true})
            .transferred,
        isTrue,
      );
      expect(dueFromRow({'amount': 1, 'paid': true}).transferred, isFalse);
      final back = manageStateFromJson(manageStateToJson(state(due)));
      expect(back.events.single.dues['andi']!.transferred, isTrue);
    });
  });

  group('Halaman Catat dari foto', () {
    late ProviderContainer c;
    Map<String, Due> dues() => c.read(manageProvider).eventById('s1')!.dues;

    Future<void> open(
      WidgetTester tester, {
      Size size = const Size(390, 844),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [nowProvider.overrideWithValue(() => _now)],
          child: const YukBadminApp(),
        ),
      );
      c = ProviderScope.containerOf(tester.element(find.byType(YukBadminApp)));
      c.read(sessionProvider.notifier).signInDemo();
      final notifier = c.read(manageProvider.notifier);
      notifier.registerPb(_pb);
      // ignore: invalid_use_of_protected_member
      notifier.state = notifier.state.copyWith(
        members: _members,
        events: [
          _event({
            'andi': const Due(amount: 40000),
            'bella': Due(amount: 40000, paid: true, paidAt: _now),
            'cahyo': const Due(amount: 40000),
          }),
        ],
      );
      await tester.pumpAndSettle();
      c.read(routerProvider).push('/sesi/s1/iuran');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Catat dari foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Catat dari foto'));
      await tester.pumpAndSettle();
    }

    Future<void> read(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Baca catatan'));
      await tester.pumpAndSettle();
    }

    testWidgets('dibaca, diperiksa, lalu tercatat', (tester) async {
      await open(tester);
      await read(
        tester,
        'Andi 40rb TF\nBella belum\nCahyo lunas\nDewi lunas\nRio 40rb tunai',
      );
      expect(find.text('Lunas transfer · Rp40.000'), findsOneWidget);
      expect(find.text('Sudah lunas, tidak diubah'), findsOneWidget);
      expect(find.textContaining('Member baru'), findsOneWidget);
      expect(find.text('Cek 1 baris dulu'), findsOneWidget);
      // Langkah ini mulai dari atas, bukan dari posisi kolom catatan tadi.
      expect(
        tester.getTopLeft(find.text('Kalau cara bayarnya tidak tertulis')).dy,
        greaterThan(100),
      );
      // Belum ada yang tersimpan sebelum tombol Simpan ditekan.
      expect(dues()['andi']!.paid, isFalse);

      // Pilihan ini berlaku untuk Cahyo, yang cara bayarnya tidak tertulis.
      await tester.tap(find.text('Transfer'));
      await tester.pumpAndSettle();
      expect(find.text('Lunas transfer · Rp40.000'), findsNWidgets(2));

      // Memakai baris tanpa memilih orangnya ditolak.
      await tester.drag(find.text('Andi Pratama'), const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Perbaiki Dewi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pakai'));
      await tester.pumpAndSettle();
      expect(find.text('Pilih orangnya dulu.'), findsOneWidget);
      await tester.tap(find.text('Pilih member'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dewi Lestari'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lunas tunai'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pakai'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Simpan 4 iuran'));
      await tester.pumpAndSettle();
      expect(find.byType(DuesNotePage), findsNothing);
      expect(
        find.text('4 iuran dicatat, 1 member baru ditambahkan'),
        findsOneWidget,
      );
      expect(dues()['andi']!.transferred, isTrue);
      expect(dues()['cahyo']!.transferred, isTrue);
      expect(dues()['dewi2']!.paid, isTrue);
      expect(dues()['dewi2']!.transferred, isFalse);
      expect(dues()['bella']!.paid, isTrue);
      final rio = c
          .read(manageProvider)
          .members
          .singleWhere((m) => m.name == 'Rio');
      expect(dues()[rio.id]!.paid, isTrue);
      expect(
        find.textContaining('Lunas transfer, tanpa bukti'),
        findsNWidgets(2),
      );
    });

    testWidgets('orang yang sama dua kali menahan simpan', (tester) async {
      await open(tester);
      await read(tester, 'Andi lunas\nPratama lunas');
      expect(find.text('Orang ini sudah ada di baris lain'), findsOneWidget);
      expect(find.text('Cek 1 baris dulu'), findsOneWidget);
      await tester.tap(find.byTooltip('Buang Andi Pratama').last);
      await tester.pumpAndSettle();
      expect(find.text('Simpan 1 iuran'), findsOneWidget);
    });

    testWidgets('tanpa perubahan tidak ada yang disimpan', (tester) async {
      await open(tester);
      await read(tester, 'Bella lunas\nCahyo belum');
      expect(find.text('Tidak ada yang berubah'), findsOneWidget);
    });

    testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, size: const Size(320, 640));
      await read(tester, 'Dewi lunas\nRio 40rb tunai');
      await tester.ensureVisible(find.byTooltip('Perbaiki Dewi'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Perbaiki Dewi'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Pilih member'));
      await tester.pumpAndSettle();
      expect(find.text('Tambah Dewi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
