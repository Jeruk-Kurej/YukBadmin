import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/half_sheet.dart' show YbSheetTitle;
import 'package:yukbadmin/core/widgets/level_bar.dart';
import 'package:yukbadmin/core/widgets/motion.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/pages/location_field.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart'
    show YbFormHeader;
import 'package:yukbadmin/features/manage/pages/sessions_page.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

import 'test_helpers.dart';

const _both = TargetPlatformVariant({
  TargetPlatform.iOS,
  TargetPlatform.android,
});

/// Isian di layar pengurus tidak boleh hilang tanpa bertanya. Yang belum
/// diubah atau sudah disimpan langsung tertutup.
void main() {
  Future<ProviderContainer> start(
    WidgetTester tester, {
    String? open,
    bool withPb = true,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTilesEnabledProvider.overrideWithValue(false),
          geocodingProvider.overrideWithValue(const FakeGeocoding()),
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
    c.read(routerProvider).go(withPb ? '/kelola/jadwal' : '/akun');
    await tester.pumpAndSettle();
    if (open != null) {
      unawaited(c.read(routerProvider).push(open));
      await tester.pumpAndSettle();
      expect(c.read(routerProvider).state.matchedLocation, open);
    }
    return c;
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  String where(ProviderContainer c) =>
      c.read(routerProvider).state.matchedLocation;
  final question = find.text('Buang perubahan?');

  /// Menekan kembali harus bertanya. "Lanjut mengedit" tetap di layar, "Buang"
  /// menutupnya.
  Future<void> expectAsks(
    WidgetTester tester, {
    required bool Function() closed,
  }) async {
    await back(tester);
    expect(question, findsOneWidget);
    expect(closed(), isFalse);
    await tap(tester, find.text('Lanjut mengedit'));
    expect(question, findsNothing);
    expect(closed(), isFalse);
    await back(tester);
    await tap(tester, find.text('Buang'));
    expect(closed(), isTrue);
  }

  group('Profil PB', () {
    testWidgets('belum diubah: langsung tertutup', (tester) async {
      final c = await start(tester, open: '/kelola/profil');
      await back(tester);
      expect(question, findsNothing);
      expect(where(c), '/kelola/jadwal');
    }, variant: _both);

    testWidgets('nama diubah: bertanya dulu', (tester) async {
      final c = await start(tester, open: '/kelola/profil');
      await tester.ensureVisible(find.byType(TextFormField).first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'PB Baru');
      await tester.pumpAndSettle();
      await expectAsks(tester, closed: () => where(c) != '/kelola/profil');
    }, variant: _both);

    testWidgets('sakelar diubah: bertanya dulu', (tester) async {
      final c = await start(tester, open: '/kelola/profil');
      await tap(tester, find.text('Pakai tes level'));
      await expectAsks(tester, closed: () => where(c) != '/kelola/profil');
    });

    testWidgets('sudah disimpan: tidak bertanya', (tester) async {
      final c = await start(tester, open: '/kelola/profil');
      await tap(tester, find.text('Pakai tes level'));
      await tap(tester, find.text('Simpan perubahan'));
      await back(tester);
      expect(question, findsNothing);
      expect(where(c), '/kelola/jadwal');
    });

    testWidgets('menyimpan profil tidak menghapus foto pengurus', (
      tester,
    ) async {
      final c = await start(tester);
      final pb = c.read(manageProvider).pb!;
      c
          .read(manageProvider.notifier)
          .updatePb(
            copyPb(
              pb,
              manager: PbManager(
                name: pb.manager.name,
                whatsapp: pb.manager.whatsapp,
                photoPath: 'foto-pengurus.jpg',
              ),
            ),
          );
      unawaited(c.read(routerProvider).push('/kelola/profil'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Pakai tes level'));
      await tap(tester, find.text('Simpan perubahan'));
      expect(c.read(manageProvider).pb!.manager.photoPath, 'foto-pengurus.jpg');
    });

    testWidgets('tombol kembali di kepala sampul juga bertanya', (tester) async {
      final c = await start(tester, open: '/kelola/profil');
      await tap(tester, find.text('Pakai tes level'));
      await tap(tester, find.byTooltip('Kembali').last);
      expect(question, findsOneWidget);
      await tap(tester, find.text('Lanjut mengedit'));
      expect(where(c), '/kelola/profil');
      await tap(tester, find.byTooltip('Kembali').last);
      await tap(tester, find.text('Buang'));
      expect(where(c), isNot('/kelola/profil'));
    });
  });

  group('Member', () {
    testWidgets('form kosong langsung tertutup', (tester) async {
      final c = await start(tester, open: '/member/baru');
      await back(tester);
      expect(question, findsNothing);
      expect(where(c), '/kelola/jadwal');
    }, variant: _both);

    testWidgets('pilihan level saja sudah dihitung isian', (tester) async {
      final c = await start(tester, open: '/member/baru');
      await tap(
        tester,
        find.descendant(of: find.byType(YbLevelBar), matching: find.text('D')),
      );
      await expectAsks(tester, closed: () => where(c) != '/member/baru');
    }, variant: _both);

    testWidgets('memilih jenis yang sudah aktif bukan perubahan', (
      tester,
    ) async {
      final c = await start(tester, open: '/member/baru');
      await tap(
        tester,
        find.descendant(
          of: find.byType(YbSegmented<MemberType>),
          matching: find.text('Tetap'),
        ),
      );
      await back(tester);
      expect(question, findsNothing);
      expect(where(c), '/kelola/jadwal');
    });

    testWidgets('menyimpan tidak bertanya', (tester) async {
      final c = await start(tester, open: '/member/baru');
      await tester.enterText(find.byType(TextFormField).first, 'Andi');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Simpan'));
      expect(question, findsNothing);
      expect(where(c), '/kelola/jadwal');
      expect(c.read(manageProvider).members.single.name, 'Andi');
    });
  });

  group('Sistem iuran', () {
    testWidgets('memilih yang sudah aktif bukan perubahan', (tester) async {
      final c = await start(tester, open: '/kelola/sistem-iuran');
      await tap(tester, find.text(DuesTiming.sebelum.label));
      await back(tester);
      expect(question, findsNothing);
      expect(where(c), '/kelola/jadwal');
    });

    testWidgets('cara bayar diubah: bertanya dulu', (tester) async {
      final c = await start(tester, open: '/kelola/sistem-iuran');
      await tap(tester, find.text(DuesTiming.perOrang.label));
      await expectAsks(
        tester,
        closed: () => where(c) != '/kelola/sistem-iuran',
      );
    }, variant: _both);

    testWidgets('menyimpan tidak bertanya', (tester) async {
      final c = await start(tester, open: '/kelola/sistem-iuran');
      // Tanpa menggulir: tombol Simpan selalu terlihat di bar bawah.
      await tester.tap(find.text(DuesTiming.perOrang.label));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(question, findsNothing);
      expect(where(c), '/kelola/jadwal');
      expect(c.read(manageProvider).duesSystem.timing, DuesTiming.perOrang);
    });

    testWidgets('batas bayar hanya dipilih kalau dibayar setelah main', (
      tester,
    ) async {
      final c = await start(tester, open: '/kelola/sistem-iuran');
      expect(find.text('Batas bayar'), findsNothing);
      await tap(tester, find.text(DuesTiming.setelahTetap.label));
      expect(find.text('Batas bayar'), findsOneWidget);
      for (final days in DuesSystem.payDayChoices) {
        expect(find.text('$days hari'), findsOneWidget);
      }
      await tap(tester, find.text('7 hari'));
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(c.read(manageProvider).duesSystem.payDays, 7);
    });
  });

  group('Buat sesi', () {
    Future<ProviderContainer> openSheet(WidgetTester tester) async {
      final c = await start(tester);
      unawaited(
        showCreateSessionSheet(tester.element(find.byType(SchedulePage))),
      );
      await tester.pumpAndSettle();
      return c;
    }

    bool closed() => find.text('Jenis sesi').evaluate().isEmpty;

    testWidgets('belum diubah: tombol Tutup langsung menutup', (tester) async {
      await openSheet(tester);
      await tap(tester, find.byTooltip('Tutup'));
      expect(question, findsNothing);
      expect(closed(), isTrue);
    }, variant: _both);

    testWidgets('jenis sesi diubah: bertanya dulu', (tester) async {
      await openSheet(tester);
      await tap(tester, find.widgetWithText(YbChoiceChip, 'Sparing'));
      await expectAsks(tester, closed: closed);
    }, variant: _both);

    testWidgets('menekan di luar dan menarik lembar tidak membuang isian', (
      tester,
    ) async {
      await openSheet(tester);
      // Layar tinggi, supaya ada bagian di luar lembar yang bisa ditekan.
      tester.view.physicalSize = const Size(390, 1400);
      await tester.pumpAndSettle();
      await tap(tester, find.widgetWithText(YbChoiceChip, 'Sparing'));
      await tester.tapAt(const Offset(195, 10));
      await tester.pumpAndSettle();
      expect(question, findsOneWidget);
      await tap(tester, find.text('Lanjut mengedit'));
      await tester.fling(
        find.descendant(
          of: find.byType(YbSheetTitle),
          matching: find.text('Buat sesi'),
        ),
        const Offset(0, 500),
        2000,
      );
      await tester.pumpAndSettle();
      expect(closed(), isFalse);
    });

    testWidgets('menyimpan tidak bertanya', (tester) async {
      final c = await openSheet(tester);
      final before = c.read(manageProvider).events.length;
      await tap(tester, find.widgetWithText(YbChoiceChip, 'Sparing'));
      await tap(tester, find.widgetWithText(FilledButton, 'Buat sesi').last);
      expect(question, findsNothing);
      expect(closed(), isTrue);
      expect(c.read(manageProvider).events, hasLength(before + 1));
    });
  });

  group('Kehadiran', () {
    // Nama di daftarnya satu tulisan dengan jenis membernya.
    final andi = find.byKey(const ValueKey('baris-Andi Pratama'));

    Future<(ProviderContainer, String)> open(WidgetTester tester) async {
      final c = await start(tester);
      c
          .read(manageProvider.notifier)
          .addMember(name: 'Andi Pratama', type: MemberType.tetap);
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
      return (c, id);
    }

    testWidgets('belum dicentang: langsung tertutup', (tester) async {
      final (c, _) = await open(tester);
      await back(tester);
      expect(question, findsNothing);
      expect(where(c), '/kelola/jadwal');
    });

    testWidgets('centang yang belum disimpan tidak hilang diam-diam', (
      tester,
    ) async {
      final (c, _) = await open(tester);
      await tap(tester, andi);
      await expectAsks(tester, closed: () => where(c) == '/kelola/jadwal');
    }, variant: _both);

    testWidgets('menyimpan tidak bertanya', (tester) async {
      final (c, id) = await open(tester);
      await tap(tester, andi);
      await tap(tester, find.byType(YbSubmitButton));
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(question, findsNothing);
      expect(where(c), '/sesi/$id/iuran');
    });
  });

  group('Daftarkan PB', () {
    Finder field(String hint) => find.widgetWithText(TextFormField, hint);

    testWidgets('belum diisi: langsung tertutup', (tester) async {
      final c = await start(tester, open: '/daftar-pb', withPb: false);
      await back(tester);
      expect(question, findsNothing);
      expect(where(c), '/akun');
    }, variant: _both);

    testWidgets('sudah diisi: tombol kembali di layar juga bertanya', (
      tester,
    ) async {
      final c = await start(tester, open: '/daftar-pb', withPb: false);
      await tester.enterText(field('Misal: PB Garuda Muda'), 'PB Uji');
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Kembali'));
      expect(question, findsOneWidget);
      await tap(tester, find.text('Lanjut mengedit'));
      // Isiannya utuh. Namanya juga tampil di kepala halaman.
      expect(find.widgetWithText(TextFormField, 'PB Uji'), findsOneWidget);
      await expectAsks(tester, closed: () => where(c) != '/daftar-pb');
    }, variant: _both);

    testWidgets('mundur antar langkah tidak bertanya', (tester) async {
      final c = await start(tester, open: '/daftar-pb', withPb: false);
      await tester.enterText(field('Misal: PB Garuda Muda'), 'PB Uji');
      await pickLocation(tester);
      await renameVenue(tester, 'GOR Uji');
      await tester.ensureVisible(field('Misal: 0812 3456 7890'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Misal: 0812 3456 7890'), '081234567890');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Lanjut'));
      Finder inHeader(String title) => find.descendant(
        of: find.byType(YbFormHeader),
        matching: find.text(title),
      );
      expect(inHeader('Jadwal dan biaya'), findsOneWidget);
      await back(tester);
      expect(question, findsNothing);
      expect(inHeader('Daftarkan PB'), findsOneWidget);
      await expectAsks(tester, closed: () => where(c) != '/daftar-pb');
    });
  });

  group('Impor catatan', () {
    Finder input() => find.byType(TextField);

    testWidgets('belum diisi: langsung tertutup', (tester) async {
      final c = await start(tester, open: '/impor');
      await back(tester);
      expect(question, findsNothing);
      expect(where(c), '/kelola/jadwal');
    }, variant: _both);

    testWidgets('catatan yang ditempel tidak dibuang diam-diam', (
      tester,
    ) async {
      final c = await start(tester, open: '/impor');
      await tester.enterText(input(), 'Andi Pratama\nBella Kusuma');
      await tester.pumpAndSettle();
      await expectAsks(tester, closed: () => where(c) != '/impor');
    }, variant: _both);

    testWidgets('contoh tidak menimpa catatan tanpa bertanya', (tester) async {
      await start(tester, open: '/impor');
      await tester.enterText(input(), 'Andi Pratama');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Isi dengan contoh'));
      expect(find.text('Ganti catatanmu dengan contoh?'), findsOneWidget);
      await tap(tester, find.text('Batal'));
      expect(find.text('Andi Pratama'), findsOneWidget);
    });

    testWidgets('hasil yang belum diperbaiki boleh ditinggal, yang sudah '
        'diperbaiki bertanya dulu', (tester) async {
      await start(tester, open: '/impor');
      await tester.enterText(input(), 'Andi Pratama\nBella Kusuma');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Baca catatan'));
      expect(find.text('Ulangi dari awal'), findsOneWidget);
      await back(tester);
      expect(question, findsNothing);
      expect(find.text('Baca catatan'), findsOneWidget);

      await tap(tester, find.text('Baca catatan'));
      await tap(tester, find.byTooltip('Buang Bella Kusuma'));
      for (final leave in [
        () => back(tester),
        () => tap(tester, find.text('Ulangi dari awal')),
        () => tap(tester, find.byTooltip('Kembali').hitTestable()),
      ]) {
        await leave();
        expect(question, findsOneWidget);
        await tap(tester, find.text('Lanjut mengedit'));
        expect(find.text('Ulangi dari awal'), findsOneWidget);
      }
      await back(tester);
      await tap(tester, find.text('Buang'));
      expect(find.text('Baca catatan'), findsOneWidget);
    });

    testWidgets('nama yang terlalu pendek diberi penjelasan', (tester) async {
      await start(tester, open: '/impor');
      await tester.enterText(input(), 'Andi Pratama');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Baca catatan'));
      await tap(tester, find.byTooltip('Perbaiki Andi Pratama'));
      await tester.enterText(input().last, 'A');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Pakai nama ini'));
      expect(find.text('Isi nama member, minimal 2 huruf.'), findsOneWidget);
      await tester.enterText(input().last, 'Andi P');
      await tester.pumpAndSettle();
      expect(find.text('Isi nama member, minimal 2 huruf.'), findsNothing);
      await tap(tester, find.text('Pakai nama ini'));
      expect(find.text('Andi P'), findsOneWidget);
    });
  });
}
