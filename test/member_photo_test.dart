import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

const _pb = Pb(
  id: 'pb-foto',
  name: 'PB Foto',
  venue: 'GOR Uji',
  district: 'Gubeng',
  area: 'Surabaya Timur',
  memberCount: 0,
  quota: 30,
  minLevel: Level.d,
  maxLevel: Level.b,
  memberTypes: {MemberType.tetap, MemberType.insidental},
  feePerSession: 150000,
  sessions: [],
  about: '',
  rules: [],
  manager: PbManager(name: 'Bryan Carlie', whatsapp: '6281234567890'),
  openForNewMembers: true,
  artSeed: 0,
);

/// Foto member yang punya akun mengikuti foto profilnya; pengurus hanya
/// mengisi foto member yang dicatat tanpa akun.
void main() {
  Future<ProviderContainer> start(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: YukBadminApp()));
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    await tester.pumpAndSettle();
    c.read(manageProvider.notifier).registerPb(_pb);
    await tester.pumpAndSettle();
    return c;
  }

  /// Member yang tertaut ke akun, berfoto [photo].
  String addLinked(ProviderContainer c, {String? photo}) {
    final n = c.read(manageProvider.notifier);
    final m = n.addMember(
      name: 'Brian Carlo',
      type: MemberType.tetap,
      photoPath: photo,
    );
    n.acceptJoin(
      account: 'brian@contoh.id',
      name: m.name,
      whatsapp: null,
      level: null,
      type: MemberType.tetap,
      existingId: m.id,
    );
    return m.id;
  }

  Member member(ProviderContainer c, String id) =>
      c.read(manageProvider).memberById(id)!;

  testWidgets('punya akun: foto tampil tanpa tombol ubah', (tester) async {
    final c = await start(tester);
    final id = addLinked(c, photo: '/hp/foto/brian.jpg');
    c.read(routerProvider).push('/member/$id');
    await tester.pumpAndSettle();

    expect(find.text('Foto mengikuti akunnya'), findsOneWidget);
    expect(find.text('Ubah foto'), findsNothing);
    expect(find.byType(PhotoCircle), findsNothing);
    expect(find.byIcon(Icons.photo_camera_outlined), findsNothing);
    expect(
      tester
          .widgetList<YbAvatar>(find.byType(YbAvatar))
          .any((a) => a.photoPath == '/hp/foto/brian.jpg'),
      isTrue,
    );
  });

  testWidgets('punya akun: foto yang baru datang tampil dan tidak tertimpa', (
    tester,
  ) async {
    final c = await start(tester);
    final id = addLinked(c, photo: '/hp/foto/lama.jpg');
    c.read(routerProvider).push('/member/$id');
    await tester.pumpAndSettle();

    // Foto profil diganti selagi formulir terbuka.
    c
        .read(manageProvider.notifier)
        .updateMember(member(c, id).copyWith(photoPath: '/hp/foto/baru.jpg'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<YbAvatar>(find.byType(YbAvatar))
          .any((a) => a.photoPath == '/hp/foto/baru.jpg'),
      isTrue,
    );

    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(member(c, id).photoPath, '/hp/foto/baru.jpg');
    expect(member(c, id).account, 'brian@contoh.id');
  });

  testWidgets('tanpa akun: foto tetap diisi pengurus', (tester) async {
    final c = await start(tester);
    final m = c
        .read(manageProvider.notifier)
        .addMember(name: 'Tanpa Akun', type: MemberType.tetap);
    c.read(routerProvider).push('/member/${m.id}');
    await tester.pumpAndSettle();

    expect(find.text('Tambah foto'), findsOneWidget);
    expect(find.text('Foto mengikuti akunnya'), findsNothing);
    await tester.tap(find.byType(PhotoCircle));
    await tester.pumpAndSettle();
    expect(find.text('Pilih dari galeri'), findsOneWidget);
  });

  testWidgets('pencarian mengembalikan daftar ke halaman pertama', (
    tester,
  ) async {
    // Layar tinggi supaya pencarian, daftar, dan nomor halaman tampil sekaligus.
    final c = await start(tester, size: const Size(390, 2000));
    for (var i = 1; i <= 25; i++) {
      c
          .read(manageProvider.notifier)
          .addMember(
            name: 'Orang ${i.toString().padLeft(2, '0')}',
            type: MemberType.tetap,
          );
    }
    c.read(routerProvider).go('/kelola/member');
    await tester.pumpAndSettle();
    tester.widget<YbPager>(find.byType(YbPager)).onChanged(2);
    await tester.pumpAndSettle();
    expect(tester.widget<YbPager>(find.byType(YbPager)).page, 2);

    await tester.enterText(find.byType(TextField).first, 'orang');
    await tester.pumpAndSettle();
    expect(tester.widget<YbPager>(find.byType(YbPager)).page, 0);
    expect(find.text('Orang 01'), findsOneWidget);
    expect(find.text('Orang 21'), findsNothing);
  });

  testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final c = await start(tester, size: const Size(320, 640));
    final id = addLinked(c);
    c.read(routerProvider).push('/member/$id');
    await tester.pumpAndSettle();
    expect(find.text('Foto mengikuti akunnya'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
