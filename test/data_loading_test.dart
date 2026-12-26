import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yukbadmin/core/data/in_parallel.dart';
import 'package:yukbadmin/core/data/load_state.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/core/data/supabase_config.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/manage/data/manage_codec.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/data/manage_sync.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_codec.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';

/// Mencatat berapa kali tiap kunci benar-benar ditulis.
class _CountingStore extends MemoryLocalStore {
  _CountingStore([super.initial]);
  final writes = <String, int>{};

  @override
  Future<void> write(String key, String value) {
    writes[key] = (writes[key] ?? 0) + 1;
    return super.write(key, value);
  }
}

/// Daftar PB yang hasilnya diatur tes.
class _Repository implements PbRepository {
  _Repository(this.answer);
  Future<List<Pb>> Function() answer;
  var calls = 0;

  @override
  Future<List<Pb>> fetchAll() {
    calls++;
    return answer();
  }
}

class _Session extends SessionNotifier {
  @override
  SessionUser? build() =>
      const SessionUser(name: 'Pengurus', email: 'pengurus@contoh.id');
}

final _client = SupabaseClient(
  'https://contoh.supabase.co',
  'kunci',
  httpClient: MockClient((r) async => http.Response('[]', 200, request: r)),
);

/// Iuran yang menghitung berapa kali isinya dibaca.
class _CountedDues extends MapView<String, Due> {
  _CountedDues(super.map, this.onRead);

  final void Function() onRead;

  @override
  Iterable<MapEntry<String, Due>> get entries {
    onRead();
    return super.entries;
  }
}

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 40));

void main() {
  late List<Pb> seed;
  setUpAll(() async => seed = await const SeedPbRepository().fetchAll());

  group('beberapa permintaan sekaligus', () {
    test('urutan hasilnya tetap dan jumlahnya dibatasi', () async {
      var running = 0, most = 0;
      final result = await inParallel([for (var i = 0; i < 20; i++) i], (
        i,
      ) async {
        running++;
        if (running > most) most = running;
        // Yang belakangan justru selesai lebih dulu.
        await Future<void>.delayed(Duration(milliseconds: 20 - i));
        running--;
        return i * 10;
      });
      expect(result, [for (var i = 0; i < 20; i++) i * 10]);
      expect(most, 6);
    });

    test('begitu satu gagal, sisanya tidak dimulai', () async {
      var started = 0;
      await expectLater(
        inParallel([for (var i = 0; i < 20; i++) i], (i) async {
          started++;
          await Future<void>.delayed(const Duration(milliseconds: 5));
          throw StateError('putus');
        }),
        throwsStateError,
      );
      await _settle();
      expect(started, 6);
    });

    test('daftar kosong langsung selesai', () async {
      expect(await inParallel(<int>[], (i) async => i), isEmpty);
    });
  });

  test('isi yang sama tidak ditulis ulang ke HP', () {
    final store = _CountingStore();
    writeCached(store, 'k', {'a': 1});
    writeCached(store, 'k', {'a': 1});
    expect(store.writes['k'], 1);
    writeCached(store, 'k', {'a': 2});
    expect(store.writes['k'], 2);
    writeCached(store, 'k', null);
    expect(store.read('k'), isNull);
  });

  test('sesi yang sama tidak memuat ulang data akun', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final session = c.read(sessionProvider.notifier);
    session.signInEmail(name: 'Bryan', email: 'bryan@contoh.id');
    var changes = 0;
    c.listen(sessionProvider, (_, _) => changes++);
    session.signInEmail(name: 'Bryan', email: 'bryan@contoh.id');
    expect(changes, 0);
    session.rename('Bryan C');
    expect(changes, 1);
  });

  group('daftar PB', () {
    late _CountingStore store;
    late _Repository repository;

    ProviderContainer make({bool server = true}) {
      final c = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          pbRepositoryProvider.overrideWithValue(repository),
          if (server) supabaseClientProvider.overrideWithValue(_client),
          sessionProvider.overrideWith(_Session.new),
        ],
      );
      addTearDown(c.dispose);
      c.listen(pbListProvider, (_, _) {});
      return c;
    }

    setUp(() {
      store = _CountingStore();
      repository = _Repository(() async => seed);
    });

    test('mengubah PB sendiri tidak mengunduh ulang semua PB', () async {
      final c = make(server: false);
      final manage = c.read(manageProvider.notifier);
      manage.registerPb(copyPb(seed.first, id: 'pb-sendiri'));
      await c.read(pbListProvider.future);
      final before = repository.calls;

      manage.addMember(name: 'Dewi', type: MemberType.tetap);
      final list = await c.read(pbListProvider.future);
      expect(repository.calls, before);
      expect(list.first.id, 'pb-sendiri');
      expect(list.first.memberCount, 1);
    });

    test('membuka PB lain mengunduh lagi: yang tadi mungkin berubah', () async {
      final c = make(server: false);
      final manage = c.read(manageProvider.notifier);
      manage.registerPb(copyPb(seed.first, id: 'pb-a'));
      await c.read(pbListProvider.future);
      final before = repository.calls;
      manage.registerPb(copyPb(seed.first, id: 'pb-b'));
      await c.read(pbListProvider.future);
      expect(repository.calls, before + 1);
    });

    test('daftar terakhir tampil dulu, lalu diganti yang baru', () async {
      store = _CountingStore({
        CacheKeys.pbList: jsonEncode([pbToJson(seed.first)]),
      });
      final download = Completer<List<Pb>>();
      repository.answer = () => download.future;
      final c = make();
      expect(await c.read(pbListProvider.future), hasLength(1));

      download.complete(seed);
      await _settle();
      expect(c.read(pbListProvider).value, hasLength(seed.length));
      expect(jsonDecode(store.read(CacheKeys.pbList)!), hasLength(seed.length));
    });

    test('unduhan gagal: daftar terakhir tetap tampil tanpa galat', () async {
      store = _CountingStore({
        CacheKeys.pbList: jsonEncode([pbToJson(seed.first)]),
      });
      repository.answer = () async => throw http.ClientException('putus');
      final c = make();
      await _settle();
      final list = c.read(pbListProvider);
      expect(list.hasError, isFalse);
      expect(list.value, hasLength(1));
    });

    test('belum punya daftar dan gagal: kabarnya langsung muncul', () async {
      repository.answer = () async => throw http.ClientException('putus');
      final c = make();
      // Ditunggu sampai muncul, bukan selama jeda tetap: laptop bisa sedang
      // sibuk. Percobaan ulangnya sendiri baru habis sesudah setengah menit.
      final failed = Completer<void>();
      c.listen(pbListProvider, fireImmediately: true, (_, list) {
        if (loadFailed(list) && !failed.isCompleted) failed.complete();
      });
      await failed.future.timeout(const Duration(seconds: 5));
    });
  });

  group('perubahan pengurus', () {
    /// PB dengan riwayat [sessions] sesi, tiap sesi 8 member dan iurannya.
    ManageState history(int sessions) {
      final members = [
        for (var i = 0; i < 8; i++)
          Member(id: 'orang-$i', name: 'Member $i', type: MemberType.tetap),
      ];
      return ManageState(
        pb: copyPb(seed.first, id: 'pb-1'),
        members: members,
        events: [
          for (var i = 0; i < sessions; i++)
            SessionEvent(
              id: 'sesi-$i',
              title: 'Latihan $i',
              start: DateTime(2026, 1, 1, 19).add(Duration(days: i)),
              durationMinutes: 120,
              venue: 'GOR',
              attendees: {for (final m in members) m.id},
              attendanceSaved: true,
              dues: {for (final m in members) m.id: const Due(amount: 25000)},
            ),
        ],
      );
    }

    /// Salinan yang isinya sama tetapi tidak berbagi objek apa pun, jadi
    /// semua barisnya dibandingkan satu per satu.
    ManageState copy(ManageState s) =>
        manageStateFromJson(jsonDecode(jsonEncode(manageStateToJson(s))));

    test('selisihnya sama dengan membandingkan seluruh riwayat', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final manage = c.read(manageProvider.notifier);
      final paidAt = DateTime(2026, 2, 1, 9);
      final changes = <String, void Function()>{
        'lunas': () => manage.setDue(
          'sesi-3',
          'orang-1',
          Due(amount: 25000, paid: true, paidAt: paidAt),
        ),
        'iuran dihapus': () => manage.removeDue('sesi-4', 'orang-2'),
        'ganti nama': () => manage.updateMember(
          const Member(
            id: 'orang-3',
            name: 'Baru',
            type: MemberType.insidental,
          ),
        ),
        'member dihapus': () => manage.removeMember('orang-4'),
        'sesi dihapus': () => manage.removeEvents({'sesi-5', 'sesi-6'}),
        'member baru': () =>
            manage.addMember(name: 'Tambahan', type: MemberType.tetap),
        'sesi baru': () => manage.addEvent(
          title: 'Sparing',
          start: DateTime(2026, 3, 1, 19),
          durationMinutes: 90,
          venue: 'GOR',
        ),
        'aturan iuran': () =>
            manage.setDuesSystem(const DuesSystem(timing: DuesTiming.perOrang)),
        'profil': () => manage.updatePb(
          copyPb(c.read(manageProvider).pb!, about: 'Tentang yang baru'),
        ),
      };
      manage.state = history(12);
      for (final MapEntry(:key, :value) in changes.entries) {
        final before = c.read(manageProvider);
        value();
        final after = c.read(manageProvider);
        final ops = diffManage(before, after);
        expect(ops, isNotEmpty, reason: key);
        expect(
          [for (final op in ops) '$op'],
          [for (final op in diffManage(copy(before), copy(after))) '$op'],
          reason: key,
        );
      }
    });

    test('sesi yang tidak disentuh tidak ikut dihitung', () {
      // Dua PB, satu dengan riwayat 40 kali lebih panjang. Kalau semua sesi
      // dibandingkan, yang panjang jauh lebih lama.
      Duration measure(int sessions) {
        final before = history(sessions);
        final event = before.events.last;
        final after = before.copyWith(
          events: [
            for (final e in before.events)
              e.id == event.id ? event.copyWith(attendanceSaved: false) : e,
          ],
        );
        diffManage(before, after);
        final watch = Stopwatch()..start();
        for (var i = 0; i < 20; i++) {
          diffManage(before, after);
        }
        return watch.elapsed;
      }

      measure(10);
      final short = measure(10), long = measure(400);
      expect(long, lessThan(short * 12));
    });

    test('simpanan di HP: isinya tetap JSON yang sama', () {
      final state = history(12);
      expect(manageStateToText(state), jsonEncode(manageStateToJson(state)));
      expect(
        manageStateToText(const ManageState()),
        jsonEncode(manageStateToJson(const ManageState())),
      );
      final clubs = [
        for (final pb in ['pb-1', 'pb-2'])
          Membership(
            pbId: pb,
            memberId: 'orang-1',
            type: MemberType.tetap,
            events: state.events,
            paymentInfo: 'BCA "123"',
          ),
      ];
      expect(
        membershipsToText(clubs),
        jsonEncode([for (final m in clubs) membershipToJson(m)]),
      );
    });

    test('satu sesi berubah: riwayat lainnya tidak dirangkai ulang', () {
      var read = 0;
      final data = history(40);
      final before = data.copyWith(
        events: [
          for (final e in data.events)
            e.copyWith(dues: _CountedDues(e.dues, () => read++)),
        ],
      );
      manageStateToText(before);
      expect(read, 40);

      final event = before.events.last;
      final after = before.copyWith(
        events: [
          for (final e in before.events)
            identical(e, event) ? e.copyWith(attendanceSaved: false) : e,
        ],
      );
      final text = manageStateToText(after);
      expect(read, 41);
      expect(text, jsonEncode(manageStateToJson(after)));
    });

    test('dengan server, perubahan beruntun ditulis ke HP sekali', () async {
      final store = _CountingStore();
      final c = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          supabaseClientProvider.overrideWithValue(_client),
          sessionProvider.overrideWith(_Session.new),
        ],
      );
      final manage = c.read(manageProvider.notifier);
      const key = '${CacheKeys.manage}:pengurus@contoh.id';
      manage.registerPb(copyPb(seed.first, id: 'pb-1'));
      for (var i = 0; i < 5; i++) {
        manage.addMember(name: 'Member $i', type: MemberType.tetap);
      }
      expect(store.writes[key], isNull);

      // App diminimalkan: ditulis saat itu juga.
      manage.saveNow();
      expect(store.writes[key], 1);
      expect(store.read(key), contains('Member 4'));

      // Begitu juga saat akun berganti atau app ditutup.
      manage.addMember(name: 'Terakhir', type: MemberType.tetap);
      c.dispose();
      expect(store.read(key), contains('Terakhir'));
    });
  });
}
