import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/features/account/data/activity_feed.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/manage/data/manage_codec.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/data/manage_sync.dart'
    show dueFromRow;
import 'package:yukbadmin/features/manage/pages/reminder_sheet.dart'
    show remindAgainLabel;
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart' show MemberType;
import 'package:yukbadmin/features/pb/data/pb_repository.dart';

void main() {
  var now = DateTime(2026, 12, 20, 10);
  late ProviderContainer c;
  late ManageNotifier n;
  late String e, withAccount, noAccount, proof, paid;

  Due due(String member) => c.read(manageProvider).eventById(e)!.dues[member]!;

  setUp(() async {
    now = DateTime(2026, 12, 20, 10);
    c = ProviderContainer(
      overrides: [
        nowProvider.overrideWithValue(() => now),
        localStoreProvider.overrideWithValue(MemoryLocalStore()),
      ],
    );
    addTearDown(c.dispose);
    n = c.read(manageProvider.notifier);
    n.registerPb((await const SeedPbRepository().fetchAll()).first);
    Member add(String name) => n.addMember(name: name, type: MemberType.tetap);
    final a = add('Andi');
    n.updateMember(a.copyWith(account: 'akun-andi'));
    withAccount = a.id;
    noAccount = add('Budi').id;
    proof = add('Cici').id;
    paid = add('Dewi').id;
    e = n
        .addEvent(
          title: 'Uji',
          start: now.subtract(const Duration(days: 2)),
          durationMinutes: 120,
          venue: 'GOR',
        )
        .id;
    n.saveAttendance(e, {withAccount, noAccount, proof, paid});
    n.submitProof(e, proof, '/bukti.jpg');
    n.setPaid(e, paid, true);
  });

  group('mengingatkan dari pengurus', () {
    test('satu member: waktunya tercatat', () {
      n.remind(e, withAccount);
      expect(due(withAccount).remindedAt, now);
    });

    test('Ingatkan semua: yang punya akun dikirimi, yang tidak dipisah', () {
      final r = n.remindAll(e);
      expect([for (final m in r.sent) m.id], [withAccount]);
      expect([for (final m in r.noAccount) m.id], [noAccount]);
      expect(r.recent, isEmpty);
      expect(due(withAccount).remindedAt, now);
      expect(due(noAccount).remindedAt, isNull);
    });

    test('yang sudah lunas atau sudah kirim bukti tidak diingatkan', () {
      final r = n.remindAll(e);
      final ids = [
        for (final m in [...r.sent, ...r.noAccount, ...r.recent]) m.id,
      ];
      expect(ids, isNot(contains(paid)));
      expect(ids, isNot(contains(proof)));
    });

    test('baru diingatkan kurang dari sehari: dilewati', () {
      n.remindAll(e);
      now = now.add(const Duration(hours: 5));
      final r = n.remindAll(e);
      expect([for (final m in r.recent) m.id], [withAccount]);
      expect(r.sent, isEmpty);
      expect(due(withAccount).remindedAt, DateTime(2026, 12, 20, 10));
    });

    test('lewat sehari: boleh diingatkan lagi', () {
      n.remindAll(e);
      now = now.add(const Duration(hours: 25));
      final r = n.remindAll(e);
      expect([for (final m in r.sent) m.id], [withAccount]);
      expect(due(withAccount).remindedAt, now);
    });

    test('kapan jeda pengingat yang paling dulu habis', () {
      SessionEvent event() => c.read(manageProvider).eventById(e)!;
      expect(event().remindableCount, 2);
      expect(event().nextRemindAt(now), isNull);
      n.remind(e, withAccount);
      expect(event().remindableCount, 2);
      expect(due(withAccount).remindedRecently(now), isTrue);
      expect(due(noAccount).remindedRecently(now), isFalse);
      now = now.add(const Duration(hours: 1));
      n.remind(e, noAccount);
      // Yang paling dulu habis jedanya.
      expect(event().nextRemindAt(now), DateTime(2026, 12, 21, 10));
      final later = DateTime(2026, 12, 21, 10);
      expect(due(withAccount).remindedRecently(later), isFalse);
      expect(due(noAccount).remindedRecently(later), isTrue);
      // Yang sudah lunas tidak lagi ditunggu.
      n.markCash(e, withAccount);
      expect(event().nextRemindAt(now), DateTime(2026, 12, 21, 11));
    });

    test('tulisan kapan bisa diingatkan lagi', () {
      final at = DateTime(2026, 12, 21, 13, 53);
      expect(
        remindAgainLabel(at, DateTime(2026, 12, 20, 14)),
        'lagi besok 13.53',
      );
      expect(remindAgainLabel(at, DateTime(2026, 12, 21)), 'lagi jam 13.53');
      // Lewat beberapa detik: tidak menjanjikan menit yang belum bisa.
      expect(
        remindAgainLabel(
          at.add(const Duration(seconds: 20)),
          DateTime(2026, 12, 21, 9),
        ),
        'lagi jam 13.54',
      );
    });

    test('member tanpa akun: ditandai setelah WhatsApp dibuka', () {
      n.remind(e, noAccount);
      expect(due(noAccount).remindedAt, now);
    });

    test('tanda diingatkan tidak hilang saat status lain berubah', () {
      n.remind(e, withAccount);
      n.setPaid(e, withAccount, true);
      expect(due(withAccount).remindedAt, now);
    });
  });

  group('tersimpan dan sampai ke server', () {
    test('tersimpan di cache lokal', () {
      n.remind(e, withAccount);
      final json = manageStateToJson(c.read(manageProvider));
      final back = manageStateFromJson(json);
      expect(back.eventById(e)!.dues[withAccount]!.remindedAt, now);
    });

    test('kolom reminded_at dibaca dari server, kosong kalau belum ada', () {
      final row = {
        'amount': 50000,
        'paid': false,
        'reminded_at': '2026-12-20T03:00:00Z',
      };
      expect(
        dueFromRow(row).remindedAt!
            .isAtSameMomentAs(DateTime.utc(2026, 12, 20, 3)),
        isTrue,
      );
      expect(dueFromRow({'amount': 50000, 'paid': false}).remindedAt, isNull);
    });
  });

  group('notifikasi di lonceng member', () {
    final start = DateTime(2026, 12, 11, 19);
    PlayerNotice? notice(Due d) {
      final list = playerNotices(
        [
          Membership(
            pbId: 'pb-uji',
            memberId: 'm1',
            type: MemberType.tetap,
            fee: 35000,
            plusUntil: DateTime(2028),
            events: [
              SessionEvent(
                id: 'ev',
                title: 'Latihan rutin',
                start: start,
                durationMinutes: 120,
                venue: 'GOR',
                dues: {'m1': d},
              ),
            ],
          ),
        ],
        now,
        {'pb-uji': 'PB East'},
      );
      return list.where((x) => x.kind != NoticeKind.session).firstOrNull;
    }

    test('belum diingatkan: pemberitahuan iuran biasa', () {
      expect(notice(const Due(amount: 35000))!.kind, NoticeKind.unpaid);
    });

    test('sudah diingatkan: jadi pengingat dengan waktu pengingatnya', () {
      final remindedAt = DateTime(2026, 12, 20, 9);
      final n = notice(Due(amount: 35000, remindedAt: remindedAt))!;
      expect(n.kind, NoticeKind.reminder);
      expect(n.time, remindedAt);
      expect(n.action, 'Bayar iuran');
      expect(n.title, contains('mengingatkan'));
    });

    test('pengingat baru memakai kunci notifikasi HP yang baru', () {
      final first = notice(
        Due(amount: 35000, remindedAt: DateTime(2026, 12, 20, 9)),
      )!;
      final second = notice(
        Due(amount: 35000, remindedAt: DateTime(2026, 12, 21, 9)),
      )!;
      expect(first.time, isNot(second.time));
    });

    test('sudah lunas: tidak ada pengingat', () {
      final d = Due(
        amount: 35000,
        paid: true,
        paidAt: DateTime(2026, 12, 1),
        remindedAt: DateTime(2026, 12, 20, 9),
      );
      expect(notice(d), isNull);
    });
  });
}
