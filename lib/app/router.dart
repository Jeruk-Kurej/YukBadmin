import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/nav_area.dart';
import '../features/pb_plus/attendance_recap_page.dart';
import '../features/pb_plus/cash_report_page.dart';
import '../features/pb_plus/pb_plus_page.dart';
import '../features/pb_plus/pb_plus_report_pages.dart';
import '../features/account/account_page.dart';
import '../features/account/activity_pages.dart';
import '../features/account/delete_account_page.dart';
import '../features/account/notifications_page.dart';
import '../features/account/help_page.dart';
import '../features/admin/pages/admin_competitions_page.dart';
import '../features/admin/pages/admin_content_page.dart';
import '../features/admin/pages/admin_shop_detail_page.dart';
import '../features/admin/pages/admin_shops_page.dart';
import '../features/admin/pages/admin_summary.dart';
import '../features/admin/pages/admin_pbs_page.dart';
import '../features/admin/pages/admin_shell.dart';
import '../features/admin/pages/article_form_page.dart';
import '../features/admin/state/admin_providers.dart';
import '../features/auth/intro_page.dart';
import '../features/auth/login_page.dart';
import '../features/auth/signing_in.dart' show signingInProvider;
import '../features/auth/state/auth_providers.dart'
    show
        afterLoginProvider,
        signInLandingProvider,
        pendingPreferencesProvider,
        guestProvider;
import '../features/auth/preferences_page.dart';
import '../features/club/pages/club_pages.dart';
import '../features/competition/pages/competition_form_page.dart';
import '../features/competition/pages/competition_pages.dart';
import '../features/content/data/content_models.dart';
import '../features/content/pages/article_pages.dart';
import '../features/gear/pages/advisor_page.dart';
import '../features/gear/pages/gear_feed_page.dart';
import '../features/gear/pages/product_detail_page.dart';
import '../features/shop/data/stats_models.dart';
import '../features/gear/pages/shop_detail_page.dart';
import '../features/gear/state/gear_providers.dart';
import '../features/home/home_page.dart';
import '../features/home/home_shell.dart';
import '../features/manage/pages/expenses_page.dart';
import '../features/manage/pages/dues_page.dart';
import '../features/manage/pages/dues_system_page.dart';
import '../features/manage/pages/dues_note_page.dart';
import '../features/manage/pages/import_page.dart';
import '../features/manage/pages/dashboard_page.dart';
import '../features/manage/pages/manage_shell.dart';
import '../features/manage/pages/manager_notices_page.dart';
import '../features/manage/pages/managers_page.dart';
import '../features/manage/pages/members_page.dart';
import '../features/manage/pages/profile_page.dart';
import '../features/manage/pages/refunds_page.dart';
import '../features/manage/pages/register_pb_page.dart';
import '../features/manage/pages/reminder_page.dart' show ReminderPage;
import '../features/manage/pages/attendance_page.dart';
import '../features/manage/pages/session_page.dart';
import '../features/manage/pages/sessions_page.dart';
import '../features/manage/pages/usage_page.dart';
import '../features/manage/state/manage_providers.dart';
import '../features/pb/pages/detail_page.dart';
import '../features/location/pages/location_map_page.dart';
import '../features/location/pages/location_page.dart';
import '../features/pb/pages/saved_page.dart';
import '../features/pb/pages/search_page.dart';
import '../features/pb/state/providers.dart';
import '../features/shop/pages/customer_detail_pages.dart';
import '../features/shop/pages/customer_forms.dart';
import '../features/shop/pages/customers_page.dart';
import '../features/shop/pages/product_form_page.dart';
import '../features/shop/pages/shop_review_page.dart';
import '../features/shop/pages/customer_widgets.dart' show ShopProPage;
import '../features/shop/pages/shop_form.dart';
import '../features/shop/pages/shop_pages.dart';
import '../features/shop/pages/shop_plan_page.dart';
import '../features/shop/pages/shop_paywall.dart';
import '../features/shop/pages/shop_stats_page.dart';
import '../features/moderation/pages/close_pb_page.dart';
import '../features/moderation/pages/close_shop_page.dart';

/// Rute yang hanya boleh dibuka pengguna yang sudah mendaftarkan PB.
const _managerPrefixes = ['/kelola', '/member', '/sesi', '/impor'];

/// Rute yang butuh akun. Tamu yang membukanya diarahkan ke layar Masuk.
const _guestBlocked = [
  // Garis miring di akhir: halaman detail saja. '/pb-ku' dan '/toko-saya' punya
  // barisnya sendiri.
  '/pb/',
  '/produk/',
  '/toko/',
  '/pb-ku',
  '/riwayat',
  '/notifikasi',
  '/tersimpan',
  '/preferensi',
  '/hapus-akun',
  '/lombaku',
  '/info-lomba/promosi',
  '/daftar-pb',
  '/daftar-toko',
  '/toko-saya',
  '/admin',
  ..._managerPrefixes,
];

/// Rute yang hanya boleh dibuka pengguna yang sudah mendaftarkan toko.
const _shopPrefix = '/toko-saya';

/// Penanda kartu yang ditekan, supaya kartunya membesar menjadi halamannya
/// ([YbShared]). Kosong kalau halamannya dibuka dari notifikasi atau tautan.
String? _cardTag(GoRouterState state) => switch (state.extra) {
  final String tag => tag,
  _ => null,
};

/// Halaman dengan transisi bawaan platform. go_router 18 tidak mengenali
/// MaterialApp dari Flutter, sehingga tanpa ini semua pindah halaman terjadi
/// seketika: tanpa geser, tanpa geser-untuk-kembali, dan foto tidak membesar.
///
/// [YbNavArea] di sini berlaku untuk semua halaman: isinya berhenti di atas
/// tombol HP. [tabs] untuk layar dengan tab bar.
Page<void> _page(GoRouterState state, Widget child, {bool tabs = false}) =>
    MaterialPage<void>(
      key: state.pageKey,
      name: state.name ?? state.path,
      restorationId: state.pageKey.value,
      child: YbNavArea(tabs: tabs, child: child),
    );

class _Route extends GoRoute {
  _Route({
    required super.path,
    required GoRouterWidgetBuilder builder,
    super.routes,
  }) : super(
         pageBuilder: (context, state) => _page(state, builder(context, state)),
       );
}

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/beranda',
    redirect: (context, state) {
      final location = state.matchedLocation;
      final signedIn = ref.read(sessionProvider) != null;
      final atIntro = location.startsWith('/kenalan');
      final atLogin = location.startsWith('/masuk') || atIntro;
      if (!signedIn) {
        // Pengenalan tampil sekali, sebelum layar Masuk yang pertama.
        if (!ref.read(introSeenProvider)) return atIntro ? null : '/kenalan';
        if (atIntro) return '/masuk';
        // Tamu boleh melihat-lihat; yang butuh akun diarahkan ke Masuk.
        if (ref.read(guestProvider)) {
          return _guestBlocked.any(location.startsWith) ? '/masuk' : null;
        }
        return atLogin ? null : '/masuk';
      }
      // Baru masuk (misalnya lewat Google) dan belum pernah mengisi
      // preferensi: tampilkan halaman preferensi sekali.
      if (ref.read(pendingPreferencesProvider) &&
          !location.startsWith('/preferensi') &&
          // Dibuka dari halaman preferensi itu sendiri.
          !location.startsWith('/lokasi')) {
        return '/preferensi';
      }
      if (atLogin) return '/beranda';

      final hasPb = ref.read(manageProvider).hasPb;
      if (!hasPb && _managerPrefixes.any(location.startsWith)) {
        return '/daftar-pb';
      }
      // "?baru=1" dari pemilih PB: mendaftarkan PB tambahan.
      if (hasPb &&
          location == '/daftar-pb' &&
          state.uri.queryParameters['baru'] == null) {
        return '/kelola/beranda';
      }

      final hasShop = ref.read(ownShopProvider).hasShop;
      if (!hasShop && location.startsWith(_shopPrefix)) return '/daftar-toko';
      if (hasShop && location == '/daftar-toko') return '/toko-saya/produk';

      // Mode Admin hanya untuk akun yang ditandai admin di server (atau di
      // ADMIN_EMAILS pada mode lokal).
      if (location.startsWith('/admin') &&
          ref.read(isAdminProvider).value != true) {
        return '/beranda';
      }
      return null;
    },
    routes: [
      _Route(
        path: '/kenalan',
        builder: (_, _) => const IntroPage(),
        routes: [
          _Route(path: 'sekilas', builder: (_, _) => const IntroOverviewPage()),
        ],
      ),
      _Route(
        path: '/masuk',
        builder: (_, _) => const LoginPage(),
        routes: [
          _Route(path: 'email', builder: (_, _) => const EmailSignInPage()),
        ],
      ),
      _Route(
        path: '/preferensi',
        builder: (_, _) => const PreferencesPage(),
        routes: [
          _Route(
            path: 'ubah',
            builder: (_, _) => const PreferencesPage(editing: true),
          ),
        ],
      ),
      _Route(
        path: '/lokasi',
        builder: (_, state) => LocationPage(
          apply: state.uri.queryParameters['untuk'] != 'preferensi',
        ),
        routes: [
          _Route(path: 'peta', builder: (_, _) => const LocationMapPage()),
        ],
      ),
      _Route(path: '/tersimpan', builder: (_, _) => const SavedPage()),
      _Route(path: '/bantuan', builder: (_, _) => const HelpPage()),
      _Route(path: '/hapus-akun', builder: (_, _) => const DeleteAccountPage()),
      _Route(path: '/riwayat', builder: (_, _) => const TransactionsPage()),
      _Route(path: '/notifikasi', builder: (_, _) => const NotificationsPage()),
      _Route(
        path: '/pb-ku',
        builder: (_, _) => const ClubListPage(),
        routes: [
          _Route(
            path: ':pbId',
            builder: (_, state) => ClubDetailPage(
              pbId: state.pathParameters['pbId']!,
              heroTag: _cardTag(state),
            ),
          ),
        ],
      ),
      _Route(
        path: '/pb/:id',
        builder: (_, state) => PbDetailPage(
          pbId: state.pathParameters['id']!,
          heroTag: _cardTag(state),
        ),
      ),
      StatefulShellRoute.indexedStack(
        pageBuilder: (_, state, shell) =>
            _page(state, HomeShell(shell: shell), tabs: true),
        branches: [
          StatefulShellBranch(
            routes: [
              _Route(path: '/beranda', builder: (_, _) => const HomePage()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              _Route(
                path: '/cari',
                builder: (_, _) => const SearchPage(),
                routes: [
                  // Subhalaman: tab bar tetap ada, kembali di kiri atas.
                  _Route(
                    path: 'peta',
                    builder: (_, _) => const SearchPage(mapView: true),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              _Route(
                path: '/perlengkapan',
                builder: (_, _) => const GearFeedPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              _Route(path: '/akun', builder: (_, _) => const AccountPage()),
            ],
          ),
        ],
      ),

      // Perlengkapan dan toko, dilihat pemain.
      _Route(path: '/saran', builder: (_, _) => const AdvisorPage()),
      _Route(
        path: '/produk/:id',
        builder: (_, state) => ProductDetailPage(
          productId: state.pathParameters['id']!,
          source: StatSource.fromQuery(state.uri.queryParameters['dari']),
          heroTag: _cardTag(state),
        ),
      ),
      _Route(
        path: '/toko/:id',
        builder: (_, state) => ShopDetailPage(
          shopId: state.pathParameters['id']!,
          heroTag: _cardTag(state),
        ),
      ),

      // Tips dan Edukasi, dilihat pemain.
      _Route(
        path: '/artikel',
        builder: (_, state) => ArticleListPage(
          kind:
              ArticleKind.values
                  .asNameMap()[state.uri.queryParameters['jenis']] ??
              ArticleKind.tips,
        ),
        routes: [
          _Route(
            path: ':id',
            builder: (_, state) => ArticleDetailPage(
              articleId: state.pathParameters['id']!,
              heroTag: _cardTag(state),
            ),
          ),
        ],
      ),

      // Info Lomba.
      _Route(
        path: '/info-lomba',
        builder: (_, _) => const CompetitionListPage(),
        routes: [
          _Route(
            path: 'promosi',
            builder: (_, _) => const CompetitionFormPage(),
          ),
          _Route(
            path: ':id',
            builder: (_, state) => CompetitionDetailPage(
              competitionId: state.pathParameters['id']!,
              heroTag: _cardTag(state),
            ),
            routes: [
              _Route(
                path: 'ubah',
                builder: (_, state) => CompetitionFormPage(
                  competitionId: state.pathParameters['id'],
                ),
              ),
            ],
          ),
        ],
      ),
      _Route(path: '/lombaku', builder: (_, _) => const MyCompetitionsPage()),

      // Admin.
      _Route(
        path: '/admin/pembayaran',
        builder: (_, _) => const PaymentHistoryPage(),
      ),
      _Route(
        path: '/admin/lomba/baru',
        builder: (_, _) => const CompetitionFormPage(admin: true),
      ),
      _Route(
        path: '/admin/lomba/:id',
        builder: (_, state) => CompetitionFormPage(
          competitionId: state.pathParameters['id'],
          admin: true,
        ),
      ),
      _Route(
        path: '/admin/pb/:id',
        builder: (_, state) =>
            AdminPbDetailPage(pbId: state.pathParameters['id']!),
      ),
      _Route(
        path: '/admin/toko/:id',
        builder: (_, state) =>
            AdminShopDetailPage(shopId: state.pathParameters['id']!),
      ),
      _Route(
        path: '/admin/konten/baru',
        builder: (_, state) => ArticleFormPage(
          kind:
              ArticleKind.values
                  .asNameMap()[state.uri.queryParameters['jenis']] ??
              ArticleKind.tips,
        ),
      ),
      _Route(
        path: '/admin/konten/:id',
        builder: (_, state) =>
            ArticleFormPage(articleId: state.pathParameters['id']),
      ),
      StatefulShellRoute.indexedStack(
        pageBuilder: (_, state, shell) =>
            _page(state, AdminShell(shell: shell), tabs: true),
        branches: [
          StatefulShellBranch(
            routes: [
              _Route(
                path: '/admin/konten',
                builder: (_, _) => const AdminContentPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              _Route(
                path: '/admin/pb',
                builder: (_, _) => const AdminPbsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              _Route(
                path: '/admin/lomba',
                builder: (_, _) => const AdminCompetitionsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              _Route(
                path: '/admin/toko',
                builder: (_, _) => const AdminShopsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              _Route(
                path: '/admin/akun',
                builder: (_, _) => const AccountPage(mode: AccountMode.admin),
              ),
            ],
          ),
        ],
      ),

      // Toko partner.
      _Route(path: '/daftar-toko', builder: (_, _) => const RegisterShopPage()),
      _Route(
        path: '/toko-saya/produk/baru',
        builder: (_, _) => const ProductFormPage(),
      ),
      _Route(
        path: '/toko-saya/produk/:id',
        builder: (_, state) =>
            ProductFormPage(productId: state.pathParameters['id']),
      ),
      _Route(
        path: '/toko-saya/profil',
        builder: (_, _) => const ShopProfilePage(),
      ),
      _Route(path: '/toko-saya/paket', builder: (_, _) => const ShopPlanPage()),
      _Route(
        path: '/toko-saya/hapus',
        builder: (_, _) => const CloseShopPage(),
      ),
      _Route(
        path: '/toko-saya/kenalan',
        builder: (_, _) => const ShopPaywallPage(),
      ),
      _Route(
        path: '/toko-saya/statistik',
        builder: (_, _) => const ShopStatsPage(),
      ),
      _Route(
        path: '/toko-saya/saran',
        builder: (_, _) => const ShopAdvicePage(),
      ),
      _Route(
        path: '/toko-saya/pengajuan',
        builder: (_, _) => const ShopReviewPage(),
      ),
      _Route(path: '/toko-saya/pro', builder: (_, _) => const ShopProPage()),
      _Route(
        path: '/toko-saya/cari-pelanggan',
        builder: (_, _) => const CustomerSearchPage(),
      ),
      _Route(
        path: '/toko-saya/menunggu/baru',
        builder: (_, _) => const WaitFormPage(),
      ),
      _Route(
        path: '/toko-saya/servis/baru',
        builder: (_, state) =>
            ServiceFormPage(customerId: state.uri.queryParameters['pelanggan']),
      ),
      _Route(
        path: '/toko-saya/servis/:id',
        builder: (_, state) =>
            ServiceDetailPage(serviceId: state.pathParameters['id']!),
      ),
      _Route(
        path: '/toko-saya/servis/:id/ubah',
        builder: (_, state) =>
            ServiceFormPage(serviceId: state.pathParameters['id']),
      ),
      _Route(
        path: '/toko-saya/pelanggan/:id',
        builder: (_, state) =>
            CustomerPage(customerId: state.pathParameters['id']!),
      ),
      _Route(
        path: '/toko-saya/pelanggan/:id/ubah',
        builder: (_, state) =>
            CustomerFormPage(customerId: state.pathParameters['id']!),
      ),
      _Route(
        path: '/toko-saya/pelanggan/:id/pembelian',
        builder: (_, state) =>
            PurchaseFormPage(customerId: state.pathParameters['id']!),
      ),
      StatefulShellRoute.indexedStack(
        pageBuilder: (_, state, shell) =>
            _page(state, ShopShell(shell: shell), tabs: true),
        branches: [
          StatefulShellBranch(
            routes: [
              _Route(
                path: '/toko-saya/produk',
                builder: (_, _) => const ShopProductsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              _Route(
                path: '/toko-saya/pelanggan',
                builder: (_, _) => const CustomersPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              _Route(
                path: '/toko-saya/akun',
                builder: (_, _) => const AccountPage(mode: AccountMode.shop),
              ),
            ],
          ),
        ],
      ),

      // Pengurus PB.
      _Route(path: '/daftar-pb', builder: (_, _) => const RegisterPbPage()),
      _Route(path: '/impor', builder: (_, _) => const ImportPage()),
      _Route(path: '/kelola/pengurus', builder: (_, _) => const ManagersPage()),
      _Route(
        path: '/kelola/notifikasi',
        builder: (_, _) => const ManagerNoticesPage(),
      ),
      _Route(path: '/kelola/hapus-pb', builder: (_, _) => const ClosePbPage()),
      _Route(path: '/kelola/paket', builder: (_, _) => const PbPlusPage()),
      _Route(
        path: '/kelola/laporan-kas',
        builder: (_, _) => const CashReportPage(),
      ),
      _Route(
        path: '/kelola/rekap-kehadiran',
        builder: (_, _) => const AttendanceRecapPage(),
      ),
      _Route(
        path: '/kelola/pengingat-otomatis',
        builder: (_, _) => const AutoReminderPage(),
      ),
      _Route(path: '/kelola/profil', builder: (_, _) => const PbProfilePage()),
      _Route(
        path: '/kelola/sistem-iuran',
        builder: (_, _) => const DuesSystemPage(),
      ),
      _Route(
        path: '/kelola/pembatalan',
        builder: (_, _) => const RefundsPage(),
      ),
      _Route(
        path: '/sesi/:id/pemakaian',
        builder: (_, state) => UsagePage(eventId: state.pathParameters['id']!),
      ),
      _Route(
        path: '/sesi/:id/tagihan',
        builder: (_, state) =>
            BillSummaryPage(eventId: state.pathParameters['id']!),
      ),
      _Route(
        path: '/kelola/lihat-member',
        builder: (_, _) => const MemberPreviewPickPage(),
        routes: [
          _Route(
            path: ':id',
            builder: (_, state) =>
                MemberPreviewPage(memberId: state.pathParameters['id']!),
          ),
        ],
      ),
      _Route(path: '/member/baru', builder: (_, _) => const MemberFormPage()),
      _Route(
        path: '/member/:id',
        builder: (_, state) =>
            MemberFormPage(memberId: state.pathParameters['id']),
      ),
      _Route(
        path: '/sesi/:id',
        builder: (_, state) =>
            SessionPage(eventId: state.pathParameters['id']!),
      ),
      _Route(
        path: '/sesi/:id/ikut',
        builder: (_, state) => GoingPage(eventId: state.pathParameters['id']!),
      ),
      _Route(
        path: '/sesi/:id/kehadiran',
        builder: (_, state) =>
            AttendancePage(eventId: state.pathParameters['id']!),
      ),
      _Route(
        path: '/sesi/:id/iuran',
        builder: (_, state) =>
            SessionDuesPage(eventId: state.pathParameters['id']!),
      ),
      _Route(
        path: '/sesi/:id/pengeluaran',
        builder: (_, state) =>
            SessionExpensesPage(eventId: state.pathParameters['id']!),
      ),
      _Route(
        path: '/sesi/:id/catat-iuran',
        builder: (_, state) =>
            DuesNotePage(eventId: state.pathParameters['id']!),
      ),
      _Route(
        path: '/sesi/:id/pengingat',
        builder: (_, state) =>
            ReminderPage(eventId: state.pathParameters['id']!),
      ),
      StatefulShellRoute.indexedStack(
        pageBuilder: (_, state, shell) =>
            _page(state, ManageShell(shell: shell), tabs: true),
        branches: [
          StatefulShellBranch(
            routes: [
              _Route(
                path: '/kelola/beranda',
                builder: (_, _) => const DashboardPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              _Route(
                path: '/kelola/member',
                builder: (_, _) => const MembersPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              _Route(
                path: '/kelola/jadwal',
                builder: (_, _) => const SchedulePage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              _Route(
                path: '/kelola/iuran',
                builder: (_, _) => const DuesTabPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              _Route(
                path: '/kelola/akun',
                builder: (_, _) => const AccountPage(mode: AccountMode.manager),
              ),
            ],
          ),
        ],
      ),
    ],
  );

  // Masuk atau keluar memicu pengecekan ulang redirect.
  // Hanya masuk atau keluar yang mengubah arah; perubahan lain di sesi
  // (misalnya ganti nama) tidak boleh menyusun ulang rute yang sedang dibuka.
  ref.listen(sessionProvider.select((user) => user != null), (_, signedIn) {
    router.refresh();
    // Layar Masuk yang dibuka tamu bertumpuk di atas Beranda; setelah masuk,
    // tumpukan itu diganti Beranda pemain.
    if (signedIn && router.state.matchedLocation.startsWith('/masuk')) {
      router.go('/beranda');
    }
  });
  ref.listen(pendingPreferencesProvider, (_, _) => router.refresh());
  ref.listen(guestProvider, (_, _) => router.refresh());
  ref.listen(isAdminProvider, (_, _) => router.refresh());
  // PB terakhirnya diserahkan, mungkin dari HP lain, selagi halaman pengurus
  // terbuka. Tanpa ini yang tersisa layar kosong.
  ref.listen(manageProvider.select((s) => s.hasPb), (_, hasPb) {
    if (!hasPb &&
        _managerPrefixes.any(router.state.matchedLocation.startsWith)) {
      router.go('/beranda');
    }
  });
  // Menyalakan pendengar masuk (termasuk tautan balik Google dan verifikasi).
  ref.read(signInLandingProvider);
  // Tujuan yang ditekan tamu dibuka setelah masuk selesai, di atas Beranda
  // supaya tombol kembali tetap punya tempat pulang. Ditunggu satu bingkai
  // karena layar Masuk dan Preferensi juga masih mengarahkan ke Beranda.
  void openAfterLogin() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!ref.mounted) return;
    final destination = ref.read(afterLoginProvider);
    if (destination == null) return;
    final location = router.state.matchedLocation;
    if (ref.read(sessionProvider) == null) {
      // Batal masuk: tujuannya dilupakan.
      if (!location.startsWith('/masuk')) {
        ref.read(afterLoginProvider.notifier).set(null);
      }
      return;
    }
    // Masih di layar yang mengarahkan ke Beranda sendiri setelah selesai.
    if (location.startsWith('/masuk') ||
        location.startsWith('/preferensi') ||
        location.startsWith('/lokasi') ||
        ref.read(pendingPreferencesProvider) ||
        ref.read(signingInProvider)) {
      return;
    }
    ref.read(afterLoginProvider.notifier).set(null);
    if (destination.savePb case final pbId?) {
      ref.read(savedProvider.notifier).add(pbId);
    }
    router.push(destination.location);
  });
  router.routerDelegate.addListener(openAfterLogin);
  ref.listen(signingInProvider, (_, _) => openAfterLogin());
  ref.onDispose(router.dispose);
  return router;
});
