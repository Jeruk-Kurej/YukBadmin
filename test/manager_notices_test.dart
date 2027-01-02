import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/widgets/money.dart' show YbBigMoney;
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/account/data/push_target.dart';
import 'package:yukbadmin/features/account/state/phone_alerts.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/data/manager_notices.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/join_request.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/join_request_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

final _now = DateTime(2026, 12, 30, 10);

const _pb = Pb(
  id: 'pb-milikku',
  name: 'PB East',
  venue: 'GOR East',
  district: 'Gubeng',
  area: 'Surabaya',
  memberCount: 0,
  quota: 30,
  minLevel: Level.d,
  maxLevel: Level.b,
  memberTypes: {MemberType.tetap, MemberType.insidental},
  feePerSession: 50000,
  sessions: [],
  about: '',
  rules: [],
  manager: PbManager(name: 'Bryan Carlie', whatsapp: '6281234567890'),
  openForNewMembers: true,
  artSeed: 0,
);

const _members = [
  Member(id: 'm-rina', name: 'Rina Pratiwi', type: MemberType.tetap),
  Member(id: 'm-budi', name: 'Budi Santoso', type: MemberType.tetap),
  Member(id: 'm-dodi', name: 'Dodi', type: MemberType.tetap),
];

JoinRequest _join(String id, String name, {int hoursAgo = 1}) => JoinRequest(
  id: id,
  pbId: _pb.id,
  account: '$id@contoh.id',
  name: name,
  whatsapp: '6282222222222',
  level: Level.c,
  createdAt: _now.subtract(Duration(hours: hoursAgo)),
);

Due _sent({int hoursAgo = 1}) => Due(
  amount: 50000,
  proof: PaymentProof(
    path: 'bukti/$hoursAgo.jpg',
    sentAt: _now.subtract(Duration(hours: hoursAgo)),
  ),
);

SessionEvent _event(
  String id, {
  required int daysAhead,
  Map<String, Due> dues = const {},
}) => SessionEvent(
  id: id,
  title: 'Latihan rutin',
  start: DateTime(2026, 12, 30 + daysAhead, 19),
  durationMinutes: 120,
  venue: 'GOR East',
  dues: dues,
);

ManageState _state(List<SessionEvent> events) =>
    ManageState(pb: _pb, members: _members, events: events);

void main() {
  group('isi notifikasi pengurus', () {
    test('permintaan gabung: satu kabar per orang, terbaru di atas', () {
      final all = managerNotices(
        _state(const []),
        _now,
        joins: [
          _join('a', 'Sari', hoursAgo: 5),
          _join('b', 'Tono', hoursAgo: 2),
        ],
      );
      expect([for (final n in all) n.title], ['Tono', 'Sari']);
      expect(all.first.kind, ManagerNoticeKind.join);
      expect(all.first.request!.id, 'b');
      expect(
        all.first.message,
        'Minta gabung PB-mu. Level C, 0822\u00A02222\u00A02222.',
      );
    });

    test('banyak yang minta gabung sekaligus jadi satu kabar', () {
      final all = managerNotices(
        _state(const []),
        _now,
        joins: [
          for (final (i, name) in ['Sari', 'Tono', 'Umar', 'Vina'].indexed)
            _join('j$i', name, hoursAgo: 9 - i),
        ],
      );
      expect(all, hasLength(1));
      expect(all.single.title, 'Vina dan 3 orang lain');
      expect(all.single.request, isNull);
      expect(all.single.route, '/kelola/member');
      expect(all.single.waiting, 4);
    });

    test('bukti transfer dikumpulkan per sesi', () {
      final all = managerNotices(
        _state([
          _event(
            'rabu',
            daysAhead: 0,
            dues: {
              'm-rina': _sent(hoursAgo: 3),
              'm-budi': _sent(hoursAgo: 1),
              'm-dodi': const Due(amount: 50000),
            },
          ),
          _event('sabtu', daysAhead: 3, dues: {'m-dodi': _sent(hoursAgo: 2)}),
        ]),
        _now,
      );
      expect(
        [for (final n in all) n.title],
        ['Budi Santoso dan 1 orang lain', 'Dodi'],
      );
      expect(
        all.first.message,
        'Mengirim bukti transfer untuk latihan rutin '
        'Rabu, 30\u00A0Desember\u00A02026.',
      );
      expect(all.first.amount, 100000);
      expect(all.first.route, '/sesi/rabu/iuran');
      // Satu bukti saja: langsung bisa dibuka fotonya.
      expect(all.first.memberId, isNull);
      expect(all.last.memberId, 'm-dodi');
    });

    test('batal setelah bayar, dan yang minta uangnya kembali', () {
      Due cancelled(RefundStatus status, {String? reason, int hoursAgo = 1}) =>
          Due(
            amount: 50000,
            paid: true,
            refund: Refund(
              status: status,
              cancelledAt: _now.subtract(Duration(hours: hoursAgo)),
              reason: reason,
              requested: reason != null,
            ),
          );
      final all = managerNotices(
        _state([
          _event(
            'sabtu',
            daysAhead: 3,
            dues: {
              'm-rina': cancelled(RefundStatus.perlu, hoursAgo: 4),
              'm-budi': cancelled(RefundStatus.diajukan, reason: 'Sakit'),
              // Sudah beres, tidak dikabarkan lagi.
              'm-dodi': cancelled(RefundStatus.selesai),
            },
          ),
        ]),
        _now,
      );
      expect([for (final n in all) n.title], ['Budi Santoso', 'Rina Pratiwi']);
      expect(all.first.kind, ManagerNoticeKind.refundRequest);
      expect(all.first.message, contains('minta uangnya kembali'));
      expect(all.first.message, contains('Sakit'));
      expect(all.last.message, contains('Uangnya perlu dikembalikan'));
      expect(all.last.amount, 50000);
      expect(all.last.route, '/kelola/pembatalan');
    });

    test('iuran yang belum dibayar hanya untuk PB Plus', () {
      final late = _state([
        _event(
          'senin',
          daysAhead: -2,
          dues: {
            'm-rina': const Due(amount: 50000),
            'm-budi': const Due(amount: 50000),
          },
        ),
      ]);
      expect(managerNotices(late, _now), isEmpty);
      final all = managerNotices(late, _now, plus: true);
      expect(all.single.kind, ManagerNoticeKind.unpaid);
      expect(all.single.title, '2 orang belum bayar');
      expect(all.single.route, '/sesi/senin/iuran');
    });

    test('PB Plus yang hampir berakhir', () {
      final all = managerNotices(
        _state(const []),
        _now,
        plus: true,
        plusEnds: DateTime(2027, 1, 3),
      );
      expect(all.single.route, '/kelola/paket');
      expect(all.single.message, contains('3\u00A0Januari\u00A02027'));
    });

    test('tidak ada yang perlu diurus: kosong', () {
      expect(
        managerNotices(
          _state([
            _event(
              'besok',
              daysAhead: 1,
              dues: {'m-rina': const Due(amount: 1)},
            ),
          ]),
          _now,
          plus: true,
        ),
        isEmpty,
      );
    });
  });

  test('notifikasi HP-nya menyebut orang dan PB-nya', () {
    final state = _state([
      _event(
        'rabu',
        daysAhead: 0,
        dues: {'m-rina': _sent(), 'm-budi': _sent(hoursAgo: 2)},
      ),
    ]);
    final all = managerNotices(
      state,
      _now,
      joins: [_join('a', 'Sari', hoursAgo: 3)],
      plus: true,
      plusEnds: DateTime(2027, 1, 3),
    );
    expect(
      [
        for (final n in all)
          if (managerAlertText(n, 'PB East') case final t?) (t.title, t.body),
      ],
      [
        (
          '2 bukti transfer menunggu dicek 💸',
          'PB East: cek bukti iuran latihan rutin '
              'Rabu, 30\u00A0Desember\u00A02026.',
        ),
        (
          'Sari mau gabung PB East 🏸',
          'Lihat dulu levelnya, lalu terima atau tolak.',
        ),
      ],
    );
  });

  test('notifikasi HP pengurus membuka tempatnya di PB yang benar', () {
    expect(pushTarget('gabung|pb-7'), (route: '/kelola/member', pbId: 'pb-7'));
    expect(pushTarget('bukti|pb-7|se-1'), (
      route: '/sesi/se-1/iuran',
      pbId: 'pb-7',
    ));
    expect(pushTarget('batal|pb-7|se-1|m-1'), (
      route: '/kelola/pembatalan',
      pbId: 'pb-7',
    ));
    // Dibuat di HP sendiri untuk pengurus PB Plus.
    expect(pushTarget('iuran|pb-7|se-1|0'), (
      route: '/sesi/se-1/iuran',
      pbId: 'pb-7',
    ));
    // Pengingat iuran untuk member, dari server.
    expect(pushTarget('iuran|se-1|m-1').route, '/notifikasi');
    expect(pushTarget('diterima|pb-7').route, '/pb-ku/pb-7');
    expect(pushTarget('ditolak|pb-7').route, '/pb/pb-7');
  });

  group('lonceng di Beranda pengurus', () {
    late ProviderContainer c;

    Future<void> open(
      WidgetTester tester, {
      List<JoinRequest> joins = const [],
      Size size = const Size(390, 844),
      double textScale = 1,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mapTilesEnabledProvider.overrideWithValue(false),
            nowProvider.overrideWithValue(() => _now),
            joinRequestRepositoryProvider.overrideWithValue(_Joins(joins)),
          ],
          child: const YukBadminApp(),
        ),
      );
      c = ProviderScope.containerOf(tester.element(find.byType(YukBadminApp)));
      c.read(sessionProvider.notifier).signInDemo();
      c.read(manageProvider.notifier).registerPb(_pb);
      await tester.pumpAndSettle();
      c.read(routerProvider).go('/kelola/beranda');
      await tester.pumpAndSettle();
    }

    /// Satu member mengirim bukti untuk sesi hari ini.
    Future<SessionEvent> withProof(WidgetTester tester, String name) async {
      final n = c.read(manageProvider.notifier);
      final m = n.addMember(name: name, type: MemberType.tetap);
      final e = n.addEvent(
        title: 'Latihan rutin',
        start: DateTime(2026, 12, 30, 19),
        durationMinutes: 120,
        venue: 'GOR East',
      );
      n
        ..setRsvp(e.id, m.id, Rsvp.ikut)
        ..submitProof(e.id, m.id, 'bukti.jpg');
      await tester.pumpAndSettle();
      return e;
    }

    testWidgets('menggantikan tombol tur, yang pindah ke Akun', (tester) async {
      await open(tester);
      expect(find.byTooltip('Mulai tur pengurus'), findsNothing);
      await tester.tap(find.byTooltip('Notifikasi'));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada notifikasi'), findsOneWidget);
      for (final kind in ['Minta gabung', 'Bukti transfer', 'Pembatalan']) {
        expect(find.text(kind), findsOneWidget);
      }
    });

    testWidgets('angkanya semua yang menunggu', (tester) async {
      await open(tester, joins: [_join('a', 'Sari'), _join('b', 'Tono')]);
      await withProof(tester, 'Rina Pratiwi');
      expect(find.byTooltip('Notifikasi, 3 perlu tindakan'), findsOneWidget);
    });

    testWidgets('permintaan gabung bisa diterima di sana', (tester) async {
      await open(tester, joins: [_join('a', 'Sari')]);
      await tester.tap(find.byTooltip('Notifikasi, 1 perlu tindakan'));
      await tester.pumpAndSettle();
      expect(find.text('Sari mau masuk PB-mu'), findsOneWidget);
      expect(find.text('1\u00A0jam lalu'), findsOneWidget);
      await tester.tap(find.text('Terima'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terima').last);
      await tester.pumpAndSettle();
      expect(find.text('Belum ada notifikasi'), findsOneWidget);
      expect([
        for (final m in c.read(manageProvider).members) m.name,
      ], contains('Sari'));
    });

    testWidgets('permintaan gabung bisa ditolak di sana', (tester) async {
      await open(tester, joins: [_join('a', 'Sari')]);
      await tester.tap(find.byTooltip('Notifikasi, 1 perlu tindakan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tolak'));
      await tester.pumpAndSettle();
      expect(find.text('Tolak permintaan Sari?'), findsOneWidget);
      await tester.tap(find.text('Tolak').last);
      await tester.pumpAndSettle();
      expect(find.text('Belum ada notifikasi'), findsOneWidget);
    });

    testWidgets('satu bukti langsung dibuka fotonya', (tester) async {
      await open(tester);
      await withProof(tester, 'Rina Pratiwi');
      await tester.tap(find.byTooltip('Notifikasi, 1 perlu tindakan'));
      await tester.pumpAndSettle();
      expect(find.byType(YbBigMoney), findsOneWidget);
      expect(find.textContaining('50.000'), findsOneWidget);
      await tester.tap(find.text('Cek bukti'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
    });

    testWidgets('kabarnya juga masuk ke HP pengurus', (tester) async {
      await open(tester, joins: [_join('a', 'Sari')]);
      final e = await withProof(tester, 'Rina Pratiwi');
      final alerts = c.read(managerAlertsProvider);
      expect(
        [for (final a in alerts) a.title],
        ['Rina Pratiwi sudah transfer 💸', 'Sari mau gabung PB East 🏸'],
      );
      expect(
        [for (final a in alerts) pushTarget(a.key)],
        [
          (route: '/sesi/${e.id}/iuran', pbId: _pb.id),
          (route: '/kelola/member', pbId: _pb.id),
        ],
      );
    });

    testWidgets('HP kecil dengan huruf besar tidak meluber', (tester) async {
      await open(
        tester,
        joins: [_join('a', 'Raden Mas Suryo Kusumo Wijayanto')],
        size: const Size(320, 640),
        textScale: 1.3,
      );
      await withProof(tester, 'Maria Magdalena Kusumawardhani');
      await tester.tap(find.byTooltip('Notifikasi, 2 perlu tindakan'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Terima'), findsOneWidget);
    });
  });
}

class _Joins implements JoinRequestRepository {
  _Joins(this.all);

  List<JoinRequest> all;

  @override
  String? get account => 'pengurus@contoh.id';

  @override
  Future<List<JoinRequest>> fetch() async => all;

  void _set(String id, JoinRequestStatus status) =>
      all = [for (final r in all) r.id == id ? r.copyWith(status: status) : r];

  @override
  Future<void> decline(String id) async => _set(id, JoinRequestStatus.ditolak);

  @override
  Future<String> accept(
    String id, {
    String? memberId,
    required MemberType type,
  }) async {
    _set(id, JoinRequestStatus.diterima);
    return memberId ?? id;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
