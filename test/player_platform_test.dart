import 'dart:async';
import 'dart:convert';
import 'dart:ui' show SemanticsAction;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthClientOptions, AuthFlowType, SupabaseClient;
import 'package:yukbadmin/app/platform.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/app/tours.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/core/data/supabase_config.dart';
import 'package:yukbadmin/core/widgets/mascot.dart';
import 'package:yukbadmin/core/widgets/paywall.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/auth/data/local_accounts.dart';
import 'package:yukbadmin/features/auth/intro_page.dart';
import 'package:yukbadmin/features/club/data/club_repository.dart';
import 'package:yukbadmin/features/club/pages/club_view.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart'
    show nowProvider;
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

const ios = TargetPlatformVariant({TargetPlatform.iOS});
const android = TargetPlatformVariant({TargetPlatform.android});
const both = TargetPlatformVariant({
  TargetPlatform.iOS,
  TargetPlatform.android,
});

const _pbId = 'pb-smash-surabaya';

/// Repository yang bisa dibuat gagal, lalu pulih lagi.
class _FlakyRepository implements PbRepository {
  var fail = true;

  @override
  Future<List<Pb>> fetchAll() async {
    if (fail) throw Exception('tidak ada koneksi');
    return const SeedPbRepository().fetchAll();
  }
}

/// Repository yang tidak pernah selesai menjawab.
class _SlowRepository implements PbRepository {
  @override
  Future<List<Pb>> fetchAll() => Completer<List<Pb>>().future;
}

class _Reduced extends FakeAccessibilityFeatures {
  const _Reduced() : super(disableAnimations: true);
}

/// Layar pemain: keadaan gagal, menu foto, tombol kembali, formulir, dan
/// aksesibilitas di iPhone dan Android.
void main() {
  Future<ProviderContainer> start(
    WidgetTester tester, {
    String? route,
    List<Override> overrides = const [],
    Size size = const Size(390, 844),
    double textScale = 1,
    bool signIn = true,
    bool settle = true,
    bool reduceMotion = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    if (reduceMotion) {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const _Reduced();
    }
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      ProviderScope(
        // Tanpa percobaan ulang otomatis, supaya keadaan gagal menetap.
        retry: (_, _) => null,
        overrides: [
          mapTilesEnabledProvider.overrideWithValue(false),
          nowProvider.overrideWithValue(() => DateTime(2026, 11, 16, 10)),
          ...overrides,
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    if (signIn) c.read(sessionProvider.notifier).signInDemo();
    Future<void> wait() async {
      if (settle) {
        await tester.pumpAndSettle();
      } else {
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }
    }

    await wait();
    if (route != null) {
      c.read(routerProvider).push(route);
      await wait();
    }
    return c;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  String where(ProviderContainer c) =>
      c.read(routerProvider).state.matchedLocation;

  /// Menekan kembali. True kalau app keluar.
  Future<bool> back(WidgetTester tester) async {
    var exited = false;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') exited = true;
      return null;
    });
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    return exited;
  }

  /// Simpul berlabel [label] bisa ditekan lewat pembaca layar.
  void expectTappable(WidgetTester tester, Pattern label) {
    final found = find.bySemanticsLabel(label);
    expect(found, findsWidgets);
    final node = tester.getSemantics(found.first);
    expect(
      node.getSemanticsData().hasAction(SemanticsAction.tap),
      isTrue,
      reason: '$label tidak bisa ditekan lewat pembaca layar',
    );
  }

  group('gagal memuat bukan berarti kosong', () {
    testWidgets('Detail PB: gagal, coba lagi, lalu tampil', (tester) async {
      final repo = _FlakyRepository();
      await start(
        tester,
        route: '/pb/$_pbId',
        overrides: [pbRepositoryProvider.overrideWithValue(repo)],
      );
      expect(find.text('PB ini tidak ditemukan'), findsNothing);
      expect(find.text('PB gagal dimuat'), findsOneWidget);
      expect(find.byTooltip('Kembali'), findsOneWidget);
      repo.fail = false;
      await tap(tester, find.text('Coba lagi'));
      expect(find.text('PB gagal dimuat'), findsNothing);
      expect(find.text('PB Smash Surabaya'), findsWidgets);
    });

    testWidgets('Detail PB: selama memuat tetap bisa kembali', (tester) async {
      await start(
        tester,
        route: '/pb/$_pbId',
        settle: false,
        overrides: [pbRepositoryProvider.overrideWithValue(_SlowRepository())],
      );
      expect(find.text('PB ini tidak ditemukan'), findsNothing);
      expect(find.byType(YbLoading), findsOneWidget);
      expect(find.byTooltip('Kembali'), findsOneWidget);
    });

    testWidgets('Detail PB: memang tidak ada', (tester) async {
      await start(tester, route: '/pb/tidak-ada');
      expect(find.text('PB ini tidak ditemukan'), findsOneWidget);
    });

    testWidgets('daftar Cari PB yang gagal tidak menulis "Memuat"', (
      tester,
    ) async {
      final c = await start(
        tester,
        overrides: [pbRepositoryProvider.overrideWithValue(_FlakyRepository())],
      );
      c.read(routerProvider).go('/cari');
      await tester.pumpAndSettle();
      expect(find.text('Memuat PB…'), findsNothing);
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    for (final (name, route) in [
      ('PB-ku', '/pb-ku'),
      ('halaman satu PB', '/pb-ku/$_pbId'),
      ('PB tersimpan', '/tersimpan'),
    ]) {
      testWidgets('$name: gagal lalu coba lagi', (tester) async {
        final repo = _FlakyRepository();
        await start(
          tester,
          route: route,
          overrides: [pbRepositoryProvider.overrideWithValue(repo)],
        );
        expect(find.text('Belum jadi member PB mana pun'), findsNothing);
        expect(find.text('Kamu tidak tercatat di PB ini'), findsNothing);
        expect(find.text('Belum ada PB tersimpan'), findsNothing);
        repo.fail = false;
        await tap(tester, find.text('Coba lagi'));
        expect(find.text('Coba lagi'), findsNothing);
      });
    }

    const emptyTexts = [
      'Belum jadi member PB mana pun',
      'Kamu tidak tercatat di PB ini',
      'Belum ada transaksi',
      'Belum ada notifikasi',
    ];
    for (final (name, route) in [
      ('PB-ku', '/pb-ku'),
      ('halaman satu PB', '/pb-ku/$_pbId'),
      ('Riwayat', '/riwayat'),
      ('Notifikasi', '/notifikasi'),
    ]) {
      testWidgets('$name: keanggotaan masih dimuat atau gagal', (tester) async {
        final c = await start(tester);
        // Akun tanpa data tersimpan di HP.
        c
            .read(sessionProvider.notifier)
            .signInEmail(name: 'Rina Pratiwi', email: 'rina@contoh.id');
        await tester.pumpAndSettle();
        c.read(membershipLoadProvider.notifier).set(MembershipLoad.loading);
        c.read(routerProvider).push(route);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(YbLoading), findsOneWidget);
        for (final text in emptyTexts) {
          expect(find.text(text), findsNothing);
        }

        c.read(membershipLoadProvider.notifier).set(MembershipLoad.failed);
        await tester.pumpAndSettle();
        expect(find.byType(YbLoading), findsNothing);
        expect(find.text('Coba lagi'), findsOneWidget);
        for (final text in emptyTexts) {
          expect(find.text(text), findsNothing);
        }

        c.read(membershipLoadProvider.notifier).set(MembershipLoad.ready);
        await tester.pumpAndSettle();
        expect(find.text('Coba lagi'), findsNothing);
      });
    }

    test('PB-ku dari server mencatat gagal, lalu pulih', () async {
      var fail = true;
      final client = SupabaseClient(
        'http://localhost:1',
        'kunci-uji',
        authOptions: const AuthClientOptions(
          autoRefreshToken: false,
          authFlowType: AuthFlowType.implicit,
        ),
        httpClient: MockClient(
          (r) async => fail
              ? http.Response('{"message":"rusak"}', 500, request: r)
              : http.Response(
                  '[]',
                  200,
                  request: r,
                  headers: {'content-type': 'application/json'},
                ),
        ),
      );
      await client.auth.setInitialSession(
        jsonEncode({
          'access_token': 'token-uji',
          'token_type': 'bearer',
          'user': {
            'id': 'uji',
            'aud': 'authenticated',
            'app_metadata': <String, Object>{},
            // Akun yang sama dengan signInDemo.
            'email': 'bryan@contoh.id',
            'email_confirmed_at': '2026-01-01T00:00:00Z',
            'user_metadata': {'name': 'Bryan Carlie'},
            'created_at': '2026-01-01T00:00:00Z',
          },
        }),
      );
      final c = ProviderContainer(
        overrides: [supabaseClientProvider.overrideWithValue(client)],
      );
      addTearDown(c.dispose);
      c.read(sessionProvider.notifier).signInDemo();
      c.listen(membershipProvider, (_, _) {});
      final reload = c.read(membershipProvider.notifier).reload();
      expect(c.read(membershipLoadProvider), MembershipLoad.loading);
      await reload;
      expect(c.read(membershipLoadProvider), MembershipLoad.failed);
      fail = false;
      await c.read(membershipProvider.notifier).reload();
      expect(c.read(membershipLoadProvider), MembershipLoad.ready);
      expect(c.read(membershipProvider), isEmpty);
    });
  });

  group('menu foto', () {
    late PhotoChange? result;
    late bool done;

    Future<void> open(WidgetTester tester, {String? current}) async {
      result = null;
      done = false;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildYbTheme(),
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () async {
                    result = await changePhoto(
                      context,
                      ref,
                      title: 'Foto profil',
                      current: current,
                    );
                    done = true;
                  },
                  child: const Text('Buka menu'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Buka menu'));
      await tester.pumpAndSettle();
    }

    Color? colorOf(WidgetTester tester, String text) =>
        tester.widget<Text>(find.text(text)).style?.color;

    testWidgets('memakai lembar pilihan platform, hanya hapus yang merah', (
      tester,
    ) async {
      await open(tester, current: '/foto/a.jpg');
      expect(
        find.byType(CupertinoActionSheet),
        ybIos ? findsOneWidget : findsNothing,
      );
      expect(find.byType(BottomSheet), ybIos ? findsNothing : findsOneWidget);
      expect(colorOf(tester, 'Hapus foto'), YbColors.error);
      for (final text in ['Lihat foto', 'Ambil foto', 'Pilih dari galeri']) {
        expect(colorOf(tester, text), isNot(YbColors.error), reason: text);
      }

      await tester.tap(find.text('Hapus foto'));
      await tester.pumpAndSettle();
      expect(find.text('Hapus foto ini?'), findsOneWidget);
      // Tombolnya menyebut apa yang terjadi, bukan "Ya" atau "Hapus" saja.
      await tester.tap(find.text('Hapus foto'));
      await tester.pumpAndSettle();
      expect(done, isTrue);
      expect(result, (path: null));
    }, variant: both);

    testWidgets('tanpa foto tidak menawarkan lihat atau hapus', (tester) async {
      await open(tester);
      expect(find.text('Lihat foto'), findsNothing);
      expect(find.text('Hapus foto'), findsNothing);
      expect(find.text('Ambil foto'), findsOneWidget);
    }, variant: both);

    testWidgets('deretan foto: hapus mudah ditekan dan tombolnya jelas', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var paths = ['/foto/a.jpg', '/foto/b.jpg'];
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildYbTheme(),
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) => PhotoStrip(
                  paths: paths,
                  onChanged: (p) => setState(() => paths = p),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final remove = find.byTooltip('Hapus foto 2');
      final size = tester.getSize(remove);
      expect(size.width, greaterThanOrEqualTo(ybMinTap));
      expect(size.height, greaterThanOrEqualTo(ybMinTap));

      expectTappable(tester, RegExp('^Foto 2. Tekan untuk menjadikan'));
      // Tengah foto memilih sampul, bukan menghapus.
      await tester.tap(find.byType(YbPhoto).at(1));
      await tester.pumpAndSettle();
      expect(find.text('Ya'), findsNothing);
      await tester.tap(find.text('Jadikan sampul'));
      await tester.pumpAndSettle();
      expect(paths, ['/foto/b.jpg', '/foto/a.jpg']);

      // Ujung luar area sentuh, di luar lingkaran kecilnya.
      await tester.tapAt(tester.getBottomLeft(remove) + const Offset(4, -4));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus foto'));
      await tester.pumpAndSettle();
      expect(paths, ['/foto/b.jpg']);
      handle.dispose();
    }, variant: both);

    testWidgets('galeri dan foto profil bisa ditekan lewat pembaca layar', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildYbTheme(),
          home: Scaffold(
            body: Column(
              children: [
                PhotoCircle(
                  path: null,
                  fallback: const Text('BC'),
                  tooltip: 'Ubah foto profil',
                  onTap: () {},
                ),
                const PhotoGallery(paths: ['/foto/a.jpg', '/foto/b.jpg']),
                const SizedBox(
                  height: 200,
                  child: PhotoCarousel(
                    paths: ['/foto/a.jpg'],
                    fallback: SizedBox(),
                    semanticLabel: 'Sampul',
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expectTappable(tester, 'Ubah foto profil');
      expectTappable(tester, RegExp('^Foto 1 dari 2'));
      expectTappable(tester, RegExp('^Sampul, 1 dari 1'));
      handle.dispose();
    });
  });

  group('tombol kembali', () {
    testWidgets('menutup tur, bukan meninggalkan halaman', (tester) async {
      final c = await start(tester);
      await tap(tester, find.text('Mulai tur'));
      expect(find.text('Langkah 1 dari 5'), findsOneWidget);
      expect(await back(tester), isFalse);
      expect(find.text('Langkah 1 dari 5'), findsNothing);
      expect(where(c), '/beranda');
      expect(c.read(playerTourSeenProvider), isTrue);
      expect(await back(tester), isTrue, reason: 'tur sudah tertutup');
    }, variant: android);

    testWidgets('menutup tur di tab lain tanpa pindah tab', (tester) async {
      final c = await start(tester);
      await tap(tester, find.text('Mulai tur'));
      await tester.tap(
        find.descendant(
          of: find.byType(OverflowBar),
          matching: find.text('Lanjut'),
        ),
      );
      await tester.pumpAndSettle();
      expect(where(c), '/cari');
      expect(await back(tester), isFalse);
      expect(where(c), '/cari');
      expect(find.text('Langkah 2 dari 5'), findsNothing);
    }, variant: android);

    testWidgets('sistem Android menyerahkan tombol kembali selama tur', (
      tester,
    ) async {
      final calls = <Object?>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
          calls.add(call.arguments);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await start(tester);
      await tap(tester, find.text('Mulai tur'));
      expect(calls.last, isTrue);
    }, variant: android);

    testWidgets('halaman di belakang tur tidak dibaca pembaca layar', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await start(tester);
      // Dari pohon semantik yang benar-benar dibaca, bukan dari widget.
      final page = find.semantics.byLabel(RegExp('Jadwalmu'));
      expect(page, findsWidgets);
      await tap(tester, find.text('Mulai tur'));
      expect(page, findsNothing);
      expect(find.semantics.byLabel(RegExp('Lanjut')), findsWidgets);
      handle.dispose();
    });

    testWidgets('pengenalan: ke langkah sebelumnya dulu, baru keluar', (
      tester,
    ) async {
      await start(
        tester,
        signIn: false,
        overrides: [
          localStoreProvider.overrideWithValue(MemoryLocalStore()),
          introEnabledProvider.overrideWithValue(true),
        ],
      );
      await tap(tester, find.text('Lanjut'));
      expect(find.textContaining('Ikut sesi lebih'), findsOneWidget);
      expect(await back(tester), isFalse);
      expect(find.textContaining('Temukan PB'), findsOneWidget);
      expect(await back(tester), isTrue);
    }, variant: android);

    testWidgets('pengenalan dengan Kurangi Gerakan juga mundur', (
      tester,
    ) async {
      await start(
        tester,
        signIn: false,
        reduceMotion: true,
        overrides: [
          localStoreProvider.overrideWithValue(MemoryLocalStore()),
          introEnabledProvider.overrideWithValue(true),
        ],
      );
      await tap(tester, find.text('Lanjut'));
      expect(await back(tester), isFalse);
      expect(find.textContaining('Temukan PB'), findsOneWidget);
    }, variant: android);
  });

  group('Kurangi Gerakan', () {
    Widget paywall({required bool reduce}) => ProviderScope(
      overrides: [mascotLoopProvider.overrideWithValue(true)],
      child: MaterialApp(
        theme: buildYbTheme(),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
            child: YbPaywall(
              badge: 'PB Plus',
              freeLabel: 'Tanpa Plus',
              paidLabel: 'Dengan Plus',
              scenes: [
                for (final n in ['satu', 'dua'])
                  PaywallScene(
                    headline: 'Adegan $n',
                    caption: 'Penjelasan $n',
                    demo: (_, _) => const SizedBox(height: 40),
                  ),
              ],
              ctaLabel: 'Lanjut',
              onCta: () {},
              onClose: () {},
            ),
          ),
        ),
      ),
    );

    testWidgets('paywall tidak berganti adegan sendiri', (tester) async {
      await tester.pumpWidget(paywall(reduce: true));
      await tester.pump(const Duration(seconds: 7));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Penjelasan satu'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('dinyalakan di tengah jalan menghentikan paywall', (
      tester,
    ) async {
      await tester.pumpWidget(paywall(reduce: false));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpWidget(paywall(reduce: true));
      await tester.pump(const Duration(seconds: 7));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Penjelasan satu'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('isian tidak hilang diam-diam', () {
    /// Mundur bertanya dulu, "Lanjut mengedit" menahan isian, dan "Buang"
    /// menutupnya.
    Future<void> expectGuarded(WidgetTester tester, Finder form) async {
      await back(tester);
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await tester.tap(find.text('Lanjut mengedit'));
      await tester.pumpAndSettle();
      expect(form, findsOneWidget);
      await back(tester);
      await tester.tap(find.text('Buang'));
      await tester.pumpAndSettle();
      expect(form, findsNothing);
    }

    testWidgets('ubah nama', (tester) async {
      final c = await start(tester);
      c.read(routerProvider).go('/akun');
      await tester.pumpAndSettle();
      final form = find.text('Namamu');

      // Belum diubah: langsung tertutup.
      await tap(tester, find.byTooltip('Ubah nama'));
      await back(tester);
      expect(find.text('Buang perubahan?'), findsNothing);
      expect(form, findsNothing);

      await tap(tester, find.byTooltip('Ubah nama'));
      await tester.enterText(find.byType(TextFormField), 'Nama Lain');
      await tester.pumpAndSettle();
      // Menarik lembar turun tidak menutupnya tanpa bertanya.
      await tester.fling(find.text('Ubah nama'), const Offset(0, 500), 2000);
      await tester.pumpAndSettle();
      expect(form, findsOneWidget);
      await expectGuarded(tester, form);
    }, variant: both);

    testWidgets('ubah preferensi', (tester) async {
      final c = await start(tester);
      c.read(routerProvider).go('/akun');
      await tester.pumpAndSettle();
      c.read(routerProvider).push('/preferensi/ubah');
      await tester.pumpAndSettle();
      final form = find.text('Ubah preferensi main');
      await back(tester);
      expect(form, findsNothing, reason: 'belum diubah');

      c.read(routerProvider).push('/preferensi/ubah');
      await tester.pumpAndSettle();
      await tap(tester, find.text('S').first);
      await expectGuarded(tester, form);

      // Menyimpan tidak bertanya.
      c.read(routerProvider).push('/preferensi/ubah');
      await tester.pumpAndSettle();
      await tap(tester, find.text('S').first);
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsNothing);
      expect(form, findsNothing);
      expect(c.read(preferencesProvider).level, Level.s);
    });

    Future<ProviderContainer> openAsNewcomer(WidgetTester tester) async {
      final c = await start(tester, signIn: false);
      c
          .read(sessionProvider.notifier)
          .signInEmail(name: 'Rina Pratiwi', email: 'rina@contoh.id');
      await tester.pumpAndSettle();
      c.read(routerProvider).go('/beranda');
      await tester.pumpAndSettle();
      c.read(routerProvider).push('/pb/$_pbId');
      await tester.pumpAndSettle();
      return c;
    }

    testWidgets('permintaan gabung, lalu batalkan dengan tombol yang jelas', (
      tester,
    ) async {
      await openAsNewcomer(tester);
      await tap(tester, find.text('Gabung'));
      final form = find.text('Kirim permintaan');
      final whatsapp = find.widgetWithText(
        TextFormField,
        'Misal: 0812 3456 7890',
      );
      await tester.enterText(whatsapp, '0822 2222 2222');
      await tester.pumpAndSettle();
      await expectGuarded(tester, form);

      await tap(tester, find.text('Gabung'));
      await tester.enterText(whatsapp, '0822 2222 2222');
      await tester.pumpAndSettle();
      await tap(tester, form);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Menunggu diterima'));
      expect(find.text('Ya'), findsNothing);
      expect(find.text('Tetap menunggu'), findsOneWidget);
      await tester.tap(find.text('Batalkan permintaan'));
      await tester.pumpAndSettle();
      expect(find.text('Gabung'), findsOneWidget);
    }, variant: both);

    testWidgets('pengajuan pengembalian iuran', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final now = DateTime(2026, 11, 16, 10);
      final m = const SeedMembershipRepository()
          .forUser(demoEmail, now)
          .firstWhere((m) => m.events.isNotEmpty);
      final event = m.events.first.copyWith(
        dues: {
          m.memberId: Due(
            amount: 50000,
            paid: true,
            refund: Refund(status: RefundStatus.tidakKembali, cancelledAt: now),
          ),
        },
      );
      final pb = (await const SeedPbRepository().fetchAll()).first;
      final sent = <String>[];
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildYbTheme(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: ClubMemberView(
                  pb: pb,
                  memberId: m.memberId,
                  type: m.type,
                  events: [event],
                  now: now,
                  onRsvp: (_, _) async => true,
                  onProof: (_, _) async => true,
                  onRefundRequest: (_, reason) async {
                    sent.add(reason);
                    return true;
                  },
                  onJoinPaid: (_, _) async => JoinPaid.joined,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('Ajukan pengembalian'));
      final form = find.text('Kirim pengajuan');
      await tap(tester, find.text('Sakit'));
      await expectGuarded(tester, form);
      expect(sent, isEmpty);

      // Mengirim tidak bertanya.
      await tap(tester, find.text('Ajukan pengembalian'));
      await tap(tester, find.text('Sakit'));
      await tap(tester, form);
      expect(find.text('Buang perubahan?'), findsNothing);
      expect(sent, ['Sakit']);
    });

    testWidgets('pesan ke pengurus', (tester) async {
      await openAsNewcomer(tester);
      await tap(tester, find.byTooltip('Tanya pengurus'));
      final form = find.text('Pesan pembuka');
      await tester.enterText(find.byType(TextField), 'Halo, boleh coba main?');
      await tester.pumpAndSettle();
      await expectGuarded(tester, form);
    }, variant: both);
  });

  group('masuk dan bantuan', () {
    testWidgets('isian masuk satu kelompok isi otomatis', (tester) async {
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.textInput,
        (call) async {
          calls.add(call);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.textInput,
          null,
        ),
      );
      final c = await start(tester, signIn: false);
      c.read(routerProvider).go('/masuk/email');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AutofillGroup),
          matching: find.byType(TextFormField),
        ),
        findsNWidgets(2),
      );
      List<String> hints(int i) => tester
          .widgetList<EditableText>(find.byType(EditableText))
          .elementAt(i)
          .autofillHints!
          .toList();
      expect(hints(0), contains(AutofillHints.email));
      expect(hints(0).first, AutofillHints.username);
      expect(hints(1), [AutofillHints.password]);

      // Kata sandi salah: jangan minta HP menyimpannya.
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'bryan@contoh.id');
      await tester.pumpAndSettle();
      await tester.enterText(fields.at(1), 'salahsalah');
      await tester.pumpAndSettle();
      await tap(tester, find.widgetWithText(FilledButton, 'Masuk'));
      Iterable<MethodCall> finished() =>
          calls.where((m) => m.method == 'TextInput.finishAutofillContext');
      expect(finished(), isEmpty);

      await tap(tester, find.text('Daftar').first);
      await tester.enterText(fields.at(0), 'Rina Pratiwi');
      await tester.pumpAndSettle();
      await tester.enterText(fields.at(1), 'rina@contoh.id');
      await tester.pumpAndSettle();
      await tester.enterText(fields.at(2), 'rahasia123');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Buat akun').last);
      expect(c.read(sessionProvider), isNotNull);
      expect(finished().first.arguments, isTrue);
    });

    testWidgets('lupa kata sandi menjelaskan yang bisa dilakukan', (
      tester,
    ) async {
      final c = await start(
        tester,
        signIn: false,
        size: const Size(320, 640),
        textScale: 1.3,
      );
      c.read(routerProvider).go('/masuk/email');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Lupa kata sandi?'));
      expect(find.byType(SnackBar), findsNothing);
      expect(
        find.textContaining('belum bisa diatur ulang di app ini'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Mengerti'));
      await tester.pumpAndSettle();
      expect(find.text('Mengerti'), findsNothing);
    }, variant: both);

    testWidgets('Bantuan jujur soal kontak tim, tanpa tombol buntu', (
      tester,
    ) async {
      await start(tester, route: '/bantuan');
      await tester.scrollUntilVisible(
        find.textContaining('belum punya kontak resmi'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Hubungi tim YukBadmin'), findsNothing);
    });

    testWidgets('ikon mode Sistem sesuai jenis HP', (tester) async {
      final c = await start(tester);
      c.read(routerProvider).go('/akun');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Sistem'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.byIcon(Icons.phone_iphone_rounded),
        ybIos ? findsWidgets : findsNothing,
      );
      expect(
        find.byIcon(Icons.smartphone_rounded),
        ybIos ? findsNothing : findsWidgets,
      );
    }, variant: both);
  });

  group('aksesibilitas', () {
    testWidgets('kartu dan tombol bisa ditekan lewat pembaca layar', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final c = await start(tester);
      expectTappable(tester, RegExp('^Hari ini 16'));
      expectTappable(tester, RegExp('belum lunas'));

      c.read(routerProvider).go('/cari');
      await tester.pumpAndSettle();
      expectTappable(tester, RegExp('^Level C'));

      c.read(routerProvider).go('/cari/peta');
      await tester.pumpAndSettle();
      expectTappable(tester, 'PB Smash Surabaya');

      c.read(routerProvider).go('/akun');
      await tester.pumpAndSettle();
      expectTappable(tester, RegExp('foto profil'));
      expectTappable(tester, RegExp('^Punya (PB|toko)'));

      c.read(routerProvider).push('/riwayat');
      await tester.pumpAndSettle();
      expectTappable(tester, 'Belum lunas');
      handle.dispose();
    });

    testWidgets('area sentuh minimal sesuai platform', (tester) async {
      final c = await start(tester);
      double height(Finder f) => tester.getSize(f).height;

      c.read(routerProvider).go('/akun');
      await tester.pumpAndSettle();
      expect(
        height(
          find
              .ancestor(
                of: find.text('Panduan level ›'),
                matching: find.byType(InkWell),
              )
              .first,
        ),
        greaterThanOrEqualTo(ybMinTap),
      );

      c.read(routerProvider).push('/riwayat');
      await tester.pumpAndSettle();
      expect(
        height(
          find
              .ancestor(
                of: find.text('Belum lunas').first,
                matching: find.byType(GestureDetector),
              )
              .first,
        ),
        greaterThanOrEqualTo(ybMinTap),
      );

      c.read(routerProvider).go('/cari');
      await tester.pumpAndSettle();
      expect(
        height(
          find
              .ancestor(of: find.text('Filter'), matching: find.byType(InkWell))
              .first,
        ),
        greaterThanOrEqualTo(ybMinTap),
      );

      c.read(routerProvider).go('/cari/peta');
      await tester.pumpAndSettle();
      final pin = tester.getSize(
        find
            .ancestor(
              of: find.byIcon(Icons.sports_tennis_rounded).first,
              matching: find.byType(GestureDetector),
            )
            .first,
      );
      expect(pin.width, greaterThanOrEqualTo(ybMinTap));
      expect(pin.height, greaterThanOrEqualTo(ybMinTap));
    }, variant: both);

    testWidgets('kotak level dan nama pin ikut membesar bersama teks', (
      tester,
    ) async {
      final c = await start(tester, textScale: 2);
      c.read(routerProvider).go('/cari');
      await tester.pumpAndSettle();
      final level = find.text('C').first;
      final box = find
          .ancestor(of: level, matching: find.byType(InkWell))
          .first;
      expect(
        tester.getSize(box).height,
        greaterThanOrEqualTo(tester.getSize(level).height + 8),
      );

      c.read(routerProvider).go('/cari/peta');
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.sports_tennis_rounded).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
      final c = await start(tester, size: const Size(320, 640), textScale: 1.3);
      for (final route in ['/beranda', '/cari', '/cari/peta', '/akun']) {
        c.read(routerProvider).go(route);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: route);
      }
      for (final route in [
        '/pb/$_pbId',
        '/pb-ku',
        '/riwayat',
        '/notifikasi',
        '/tersimpan',
        '/bantuan',
        '/preferensi/ubah',
      ]) {
        c.read(routerProvider).push(route);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: route);
      }
    }, variant: both);

    testWidgets('keadaan gagal muat di layar kecil dan teks besar', (
      tester,
    ) async {
      final c = await start(
        tester,
        size: const Size(320, 640),
        textScale: 1.3,
        overrides: [pbRepositoryProvider.overrideWithValue(_FlakyRepository())],
      );
      for (final route in ['/pb/$_pbId', '/pb-ku', '/tersimpan']) {
        c.read(routerProvider).push(route);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: route);
      }
    }, variant: both);
  });
}
