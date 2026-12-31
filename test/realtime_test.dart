import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/realtime_sync.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/features/competition/data/competition_models.dart';
import 'package:yukbadmin/features/competition/state/competition_providers.dart';
import 'package:yukbadmin/features/content/state/content_providers.dart';
import 'package:yukbadmin/features/manage/data/manager_invite.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/manage/state/manager_invites.dart';
import 'package:yukbadmin/features/pb/data/join_request.dart';
import 'package:yukbadmin/features/pb/state/join_request_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';

final _now = DateTime(2026, 12, 4, 10);

class _FakeSource implements RealtimeSource {
  final controller = StreamController<RealtimeChange>.broadcast();
  var listens = 0;

  /// Mengabarkan sambungannya siap, seperti server.
  late void Function() connect;

  @override
  Stream<RealtimeChange> changes({required void Function() onConnected}) {
    listens++;
    connect = onConnected;
    return controller.stream;
  }
}

/// Mencatat berapa kali undangan pengurus diambil dari server.
class _Invites implements ManagerInvites {
  var fetches = 0;

  @override
  Future<ManagerNews> fetch() async {
    fetches++;
    return const ManagerNews();
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Permintaan gabung di server. [failures] kali berikutnya gagal dibaca.
class _Joins implements JoinRequestRepository {
  var status = JoinRequestStatus.menunggu;
  var fetches = 0;
  var failures = 0;

  @override
  String? get account => 'akun-1';

  @override
  Future<List<JoinRequest>> fetch() async {
    fetches++;
    if (failures > 0) {
      failures--;
      throw Exception('putus');
    }
    return [
      JoinRequest(
        id: 'r-1',
        pbId: 'pb-1',
        account: 'akun-1',
        name: 'Bryan',
        whatsapp: '6281234567890',
        status: status,
        createdAt: _now,
      ),
    ];
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late MemoryLocalStore store;
  late _FakeSource source;
  late DateTime now;

  ProviderContainer make({
    bool signIn = true,
    ManagerInvites? invites,
    JoinRequestRepository? joins,
  }) {
    store = MemoryLocalStore();
    source = _FakeSource();
    now = _now;
    final c = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        nowProvider.overrideWithValue(() => now),
        realtimeSourceProvider.overrideWithValue(source),
        if (invites != null) managerInvitesProvider.overrideWithValue(invites),
        if (joins != null)
          joinRequestRepositoryProvider.overrideWithValue(joins),
      ],
    );
    addTearDown(c.dispose);
    if (signIn) c.read(sessionProvider.notifier).signInDemo();
    c.listen(realtimeSyncProvider, (_, _) {});
    return c;
  }

  Future<void> wait() =>
      Future<void>.delayed(realtimeDebounce + const Duration(milliseconds: 50));

  test('tanpa akun yang masuk, tidak mendengarkan server', () {
    make(signIn: false);
    expect(source.listens, 0);
  });

  test(
    'lomba berubah di server: daftar ikut berubah tanpa dibuka ulang',
    () async {
      final c = make();
      expect(source.listens, 1);
      final before = await c.read(competitionsProvider.future);
      final target = before.firstWhere((x) => x.isPublic(_now));

      // Seolah admin di HP lain menurunkan lomba ini.
      final changed = [
        for (final x in before)
          competitionToJson(
            x.id == target.id
                ? x.copyWith(status: CompetitionStatus.diturunkan)
                : x,
          ),
      ];
      await store.write(CacheKeys.competitions, jsonEncode(changed));
      source.controller.add(const RealtimeChange('competitions', {}));
      await wait();

      expect(
        c.read(publicCompetitionsProvider).value!.map((x) => x.id),
        isNot(contains(target.id)),
      );
    },
  );

  test('artikel berubah di server: dibaca ulang', () async {
    final c = make();
    final before = await c.read(articlesProvider.future);
    await store.write(CacheKeys.articles, jsonEncode(<Object>[]));
    source.controller.add(const RealtimeChange('articles', {}));
    await wait();
    expect(before, isNotEmpty);
    expect(await c.read(articlesProvider.future), isEmpty);
  });

  test('undangan pengurus dan jawabannya sampai tanpa dibuka ulang', () async {
    final invites = _Invites();
    final c = make(invites: invites);
    c.listen(managerNewsProvider, (_, _) {});
    await wait();
    final before = invites.fetches;
    // Server mengabarkannya lewat baris member orangnya.
    source.controller.add(const RealtimeChange('members', {}));
    await wait();
    expect(invites.fetches, before + 1);
  });

  test('perubahan beruntun digabung jadi satu pemuatan', () async {
    final c = make();
    await c.read(competitionsProvider.future);
    var loads = 0;
    c.listen(competitionsProvider, (_, next) {
      if (next.hasValue) loads++;
    });
    for (var i = 0; i < 5; i++) {
      source.controller.add(const RealtimeChange('competitions', {}));
    }
    await wait();
    expect(loads, 1);
  });

  /// App diminimalkan selama [away], lalu dibuka lagi. Sementara itu semua
  /// artikel dihapus di server, yang tidak mengirim kabarnya.
  Future<void> leave(Duration away) async {
    void go(List<AppLifecycleState> states) =>
        states.forEach(binding.handleAppLifecycleStateChanged);
    go([
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
    await store.write(CacheKeys.articles, jsonEncode(<Object>[]));
    now = now.add(away);
    go([
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    await wait();
  }

  test('kembali dari latar belakang mengambil yang terlewat', () async {
    final c = make();
    await c.read(articlesProvider.future);
    await leave(const Duration(minutes: 5));
    expect(await c.read(articlesProvider.future), isEmpty);
  });

  test('ditinggal sebentar: artikel dan lomba tidak dimuat ulang', () async {
    final c = make();
    await c.read(articlesProvider.future);
    await leave(const Duration(seconds: 20));
    expect(await c.read(articlesProvider.future), isNotEmpty);
  });

  test('gangguan sebentar tanpa diminimalkan tidak memuat ulang', () async {
    final c = make();
    await c.read(competitionsProvider.future);
    var loads = 0;
    c.listen(competitionsProvider, (_, next) {
      if (next.hasValue) loads++;
    });
    // Misalnya Pusat Kontrol dibuka lalu ditutup.
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await wait();
    expect(loads, 0);
  });

  group('tersambung ke server', () {
    JoinRequestStatus status(ProviderContainer c) =>
        c.read(joinRequestsProvider).single.status;

    test(
      'diterima sebelum sambungannya siap: statusnya tetap berubah',
      () async {
        final joins = _Joins();
        final c = make(joins: joins);
        c.listen(joinRequestsProvider, (_, _) {});
        await wait();
        expect(status(c), JoinRequestStatus.menunggu);
        // Diterima di sela data dimuat dan sambungan siap: tidak ada kabarnya.
        joins.status = JoinRequestStatus.diterima;
        source.connect();
        await wait();
        expect(status(c), JoinRequestStatus.diterima);
      },
    );

    test('app baru dibuka: hanya permintaan gabung yang dibaca lagi', () async {
      final joins = _Joins();
      final c = make(joins: joins);
      c.listen(joinRequestsProvider, (_, _) {});
      await c.read(articlesProvider.future);
      await wait();
      await store.write(CacheKeys.articles, jsonEncode(<Object>[]));
      final before = joins.fetches;
      source.connect();
      await wait();
      expect(joins.fetches, before + 1);
      expect(await c.read(articlesProvider.future), isNotEmpty);
    });

    testWidgets('gagal dibaca: dicoba lagi sampai berhasil', (tester) async {
      final joins = _Joins();
      final c = make(joins: joins);
      c.listen(joinRequestsProvider, (_, _) {});
      await tester.pump();
      joins
        ..status = JoinRequestStatus.diterima
        ..failures = 2;
      source.connect();
      await tester.pump(realtimeDebounce);
      await tester.pump(realtimeRetry);
      expect(status(c), JoinRequestStatus.menunggu);
      await tester.pump(realtimeRetry);
      await tester.pump(realtimeDebounce);
      expect(status(c), JoinRequestStatus.diterima);
    });

    testWidgets('gagal terus: berhenti sesudah beberapa kali', (tester) async {
      final joins = _Joins();
      final c = make(joins: joins);
      c.listen(joinRequestsProvider, (_, _) {});
      await tester.pump();
      final before = joins.fetches;
      joins.failures = 99;
      source.connect();
      await tester.pump(realtimeDebounce);
      for (var i = 0; i < 10; i++) {
        await tester.pump(realtimeRetry);
      }
      expect(joins.fetches, before + 4);
    });

    test('putus saat app dipakai: semua yang terlewat dibaca lagi', () async {
      final c = make();
      source.connect();
      await c.read(articlesProvider.future);
      await wait();
      await store.write(CacheKeys.articles, jsonEncode(<Object>[]));
      now = now.add(const Duration(minutes: 5));
      source.connect();
      await wait();
      expect(await c.read(articlesProvider.future), isEmpty);
    });

    test('baru kembali ke app: tidak memuat semuanya dua kali', () async {
      final c = make();
      source.connect();
      await c.read(competitionsProvider.future);
      await leave(const Duration(minutes: 5));
      var loads = 0;
      c.listen(competitionsProvider, (_, _) => loads++);
      source.connect();
      await wait();
      expect(loads, 0);
    });
  });

  test('tabel lain tidak memuat ulang lomba', () async {
    final c = make();
    await c.read(competitionsProvider.future);
    var loads = 0;
    c.listen(competitionsProvider, (_, _) => loads++);
    source.controller.add(const RealtimeChange('payments', {}));
    await wait();
    expect(loads, 0);
  });
}
