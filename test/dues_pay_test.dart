import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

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
  memberTypes: {MemberType.tetap, MemberType.insidental},
  feePerSession: 35000,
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
  about: '',
  rules: [],
  manager: PbManager(name: 'Bryan Carlie', whatsapp: '6281234567890'),
  openForNewMembers: true,
  artSeed: 0,
);

class _Picker implements PhotoPicker {
  String? result;

  @override
  Future<String?> pick(PhotoSource source) async => result;
}

/// Iuran: satu daftar, cara bayar dipilih setelah "Tandai lunas".
void main() {
  testWidgets('tunai langsung lunas, transfer menunggu bukti', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final picker = _Picker();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [photoPickerProvider.overrideWithValue(picker)],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    final manage = c.read(manageProvider.notifier);
    manage.registerPb(_pb);
    manage.addMember(name: 'Aldo', type: MemberType.insidental);
    final event = c.read(manageProvider).events.first;
    final member = c.read(manageProvider).members.last;
    // Bayar sebelum main: yang menjawab ikut sudah bisa ditandai lunas.
    manage.setRsvp(event.id, member.id, Rsvp.ikut);
    c.read(routerProvider).go('/sesi/${event.id}/iuran');
    await tester.pumpAndSettle();

    Future<void> tap(Finder finder) async {
      if (finder.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          finder,
          120,
          scrollable: find.byType(Scrollable).first,
        );
      }
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    bool paid() =>
        c.read(manageProvider).eventById(event.id)!.dues[member.id]?.paid ??
        false;

    // Tidak ada lagi daftar "Bayar di muka" yang terpisah.
    expect(find.text('Bayar di muka'), findsNothing);

    // Transfer tanpa memilih foto tidak menandai lunas.
    await tap(find.text('Tandai lunas'));
    await tap(find.text('Transfer, lampirkan bukti'));
    await tap(find.text('Pilih dari galeri'));
    expect(paid(), isFalse);

    picker.result = '/bukti.jpg';
    await tap(find.text('Tandai lunas'));
    await tap(find.text('Transfer, lampirkan bukti'));
    await tap(find.text('Pilih dari galeri'));
    final due = c.read(manageProvider).eventById(event.id)!.dues[member.id]!;
    expect(due.paidByTransfer, isTrue);
    expect(due.proof!.path, '/bukti.jpg');
    expect(due.amount, 35000);

    // Dibatalkan lalu dibayar tunai: bukti lama tidak ikut.
    manage.setPaid(event.id, member.id, false);
    // Tunggu pemberitahuan di bawah layar hilang dulu.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    await tap(find.text('Tandai lunas'));
    await tap(find.text('Tunai'));
    final cash = c.read(manageProvider).eventById(event.id)!.dues[member.id]!;
    expect(cash.paid, isTrue);
    expect(cash.paidByTransfer, isFalse);
    expect(cash.proof, isNull);
    expect(tester.takeException(), isNull);
  });
}
