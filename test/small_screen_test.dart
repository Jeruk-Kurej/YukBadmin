import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/content/state/content_providers.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/data/manager_invite.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';

import 'page_walk.dart';

/// Semua halaman di layar yang sempit dan dengan huruf HP yang dibesarkan:
/// tidak ada kata yang patah di tengah, dan tidak ada tulisan yang terpotong.
///
/// Di HP terkecil dan di huruf dua kali lebih besar (batas yang diminta
/// panduan Apple), isi kartu dan contoh isian boleh terpotong. Judul dan
/// tulisan tombol tetap tidak boleh.
const _phones = [
  (name: 'HP kecil', size: Size(320, 640), text: 1.3, strict: false),
  (name: 'HP biasa', size: Size(360, 740), text: 1.15, strict: true),
  (name: 'Huruf dua kali', size: Size(360, 800), text: 2.0, strict: false),
];

void main() {
  setUpAll(loadAppFonts);

  /// Tulisan yang salah di layar sekarang.
  Iterable<String> wrong(WidgetTester tester, bool strict) sync* {
    for (final e in find.byType(RichText).evaluate()) {
      final box = e.renderObject;
      if (box is! RenderParagraph || !box.hasSize) continue;
      final text = box.text.toPlainText().trim();
      // Ikon juga ditulis sebagai huruf.
      if (text.length < 2) continue;
      Element? button;
      var title = false;
      e.visitAncestorElements((a) {
        final w = a.widget;
        if (w is ButtonStyleButton) button = a;
        if (w is Semantics && (w.properties.header ?? false)) title = true;
        return button == null && w is! Scaffold;
      });
      if (box.maxLines != 1 &&
          box.softWrap &&
          box.getMinIntrinsicWidth(double.infinity) >
              box.constraints.maxWidth + 0.5) {
        yield 'kata patah: "$text"';
      }
      if (box.didExceedMaxLines && (strict || title || button != null)) {
        yield 'terpotong: "$text"';
      }
      if (button?.renderObject case final RenderBox outer) {
        // Tulisan di dalam FittedBox digambar lebih kecil dari ukurannya.
        final label = MatrixUtils.transformRect(
          box.getTransformTo(null),
          Offset.zero & box.size,
        );
        final area = outer.localToGlobal(Offset.zero) & outer.size;
        if (label.top < area.top + 3 || label.bottom > area.bottom - 3) {
          yield 'tulisan tombol keluar dari tombolnya: "$text"';
        }
      }
    }
  }

  final android = TargetPlatformVariant.only(TargetPlatform.android);

  // Hurufnya harus yang asli: "2 JAN" lebih sempit daripada "30 DES".
  testWidgets('tulisan tiap sesi sejajar, selebar apa pun tanggalnya', (
    tester,
  ) async {
    final w = PageWalk(tester);
    final year = DateTime.now().year + 1;
    final days = [
      DateTime(year, 1, 9, 8),
      DateTime(year, 3, 2, 8),
      DateTime(year, 8, 28, 8),
      DateTime(year, 11, 30, 8),
      DateTime(year + 1, 1, 1, 8),
    ];
    await w.start(
      PageRole.player,
      inset: 48,
      memberships: [
        Membership(
          pbId: 'pb-smash-surabaya',
          memberId: 'saya',
          type: MemberType.tetap,
          fee: 0,
          events: [
            for (final (i, day) in days.indexed)
              SessionEvent(
                id: 'sesi $i',
                title: 'Latihan ke-$i',
                start: day,
                durationMinutes: 180,
                venue: 'GOR Kertajaya',
              ),
          ],
        ),
      ],
    );
    await w.open('/pb-ku/:pbId');
    // Sesi pertama memakai tiket besar, sisanya baris di bawahnya.
    final left = {
      for (var i = 1; i < days.length; i++)
        tester.getTopLeft(find.text('Latihan ke-$i')).dx.round(),
    };
    expect(left, hasLength(1));
  }, variant: android);

  for (final phone in _phones) {
    group(phone.name, () {
      late PageWalk w;

      Future<void> start(
        WidgetTester tester,
        PageRole who, {
        bool fresh = false,
        bool longNames = false,
        bool paid = false,
        List<Membership>? memberships,
        ManagerNews? managers,
      }) => (w = PageWalk(tester)).start(
        who,
        fresh: fresh,
        longNames: longNames,
        paid: paid,
        memberships: memberships,
        managers: managers,
        inset: 48,
        size: phone.size,
        textScale: phone.text,
      );

      /// Membuka tiap halaman, menggulirnya sampai habis, dan mencatat yang
      /// salah.
      Future<void> expectReadable(Iterable<String> paths) async {
        final problems = <String>[];
        for (final path in paths) {
          await w.open(path);
          final found = <String>{...wrong(w.tester, phone.strict)};
          while (await w.down(420)) {
            found.addAll(wrong(w.tester, phone.strict));
          }
          problems.addAll([for (final f in found) '$path: $f']);
        }
        expect(problems, isEmpty);
      }

      for (final (who, fresh) in [
        for (final who in PageRole.values) (who, false),
        for (final who in PageRole.canBeFresh) (who, true),
      ]) {
        testWidgets('${who.name}${fresh ? ' baru' : ''}', (tester) async {
          await start(tester, who, fresh: fresh);
          await expectReadable(w.paths(who));
        }, variant: android);
      }

      for (final who in PageRole.canBeFresh) {
        testWidgets('${who.name} dengan nama panjang', (tester) async {
          await start(tester, who, longNames: true);
          await expectReadable(w.paths(who));
        }, variant: android);
      }

      for (final MapEntry(key: who, value: paths)
          in PageWalk.paidPaths.entries) {
        testWidgets('${who.name} yang berlangganan', (tester) async {
          await start(tester, who, longNames: true, paid: true);
          await expectReadable(paths);
        }, variant: android);
      }

      testWidgets('semua artikel', (tester) async {
        await start(tester, PageRole.player);
        final list = await tester.runAsync(
          () => w.c.read(articlesProvider.future),
        );
        await expectReadable([for (final a in list!) '/artikel/${a.id}']);
      }, variant: android);

      testWidgets('ajakan jadi pengurus', (tester) async {
        await start(
          tester,
          PageRole.player,
          managers: ManagerNews(
            invites: [
              (
                pbId: 'pb-lain',
                pbName: 'PB Bulutangkis Keluarga Besar Rungkut',
                from: 'Raden Hendrawan Kusumaningrat',
                at: DateTime.now(),
              ),
            ],
          ),
        );
        await expectReadable(['/beranda', '/akun', '/notifikasi']);
        expect(find.text('Terima'), findsOneWidget);
      }, variant: android);

      // Keadaan yang tidak ada di akun contoh, dengan tulisan terpanjang.
      testWidgets('iuran yang diurus, kuota penuh, status gabung', (
        tester,
      ) async {
        final now = DateTime.now();
        DateTime day(int add) =>
            DateTime(now.year, now.month, now.day + add, 19);
        SessionEvent event(int add, {Due? due, Rsvp? rsvp, int? quota}) =>
            SessionEvent(
              id: 'sesi $add',
              title: 'Mabar malam Natal bersama',
              start: day(add),
              durationMinutes: 180,
              venue: 'GOR Graha Bulutangkis Surabaya',
              quota: quota,
              dues: {'saya': ?due},
              rsvps: {
                for (var i = 0; i < 9; i++) 'lain $i': Rsvp.ikut,
                'saya': ?rsvp,
              },
            );
        Membership member(String pbId, List<SessionEvent> events) => Membership(
          pbId: pbId,
          memberId: 'saya',
          type: MemberType.tetap,
          fee: 1250000,
          events: events,
        );
        const amount = 1250000;
        await start(
          tester,
          PageRole.player,
          memberships: [
            // Uangnya masih diurus: tidak ada nota, rekeningnya di Aturan iuran.
            member('pb-smash-surabaya', [
              event(
                -14,
                due: Due(
                  amount: amount,
                  proof: PaymentProof(path: 'bukti.jpg', sentAt: day(-3)),
                ),
                rsvp: Rsvp.ikut,
              ),
              for (final (add, status) in [
                (-11, RefundStatus.perlu),
                (-7, RefundStatus.tidakKembali),
              ])
                event(
                  add,
                  due: Due(
                    amount: amount,
                    paid: true,
                    refund: Refund(status: status, cancelledAt: day(add - 2)),
                  ),
                  rsvp: Rsvp.tidak,
                ),
              event(
                3,
                due: const Due(amount: amount, paid: true),
                rsvp: Rsvp.ikut,
              ),
              event(5, rsvp: Rsvp.tidak),
            ]),
            // Sesi berikutnya sudah diikuti, iurannya belum dibayar.
            member('pb-kok-kuning', [
              event(
                -32,
                due: const Due(amount: amount),
                rsvp: Rsvp.ikut,
              ),
              event(
                2,
                due: const Due(amount: amount),
                rsvp: Rsvp.ikut,
              ),
              event(
                4,
                due: const Due(amount: amount),
                rsvp: Rsvp.ikut,
              ),
            ]),
            member('pb-rajawali', [event(1, quota: 8), event(6, quota: 8)]),
          ],
        );
        w.c.read(contactedProvider.notifier).mark('pb-garuda-muda', day(-5));
        w.c.read(savedProvider.notifier)
          ..toggle('pb-smash-surabaya')
          ..toggle('pb-rajawali');
        await expectReadable([
          '/beranda',
          '/pb-ku',
          for (final pb in ['smash-surabaya', 'kok-kuning', 'rajawali'])
            '/pb-ku/pb-$pb',
          '/tersimpan',
          '/riwayat',
          '/notifikasi',
        ]);
      }, variant: android);
    });
  }
}
