import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/look.dart';
import '../../app/platform.dart';
import '../../app/theme.dart';
import '../../app/theme_mode.dart';
import '../../app/tours.dart';
import '../../core/widgets/covers.dart' show PbCover;
import '../../core/widgets/discard_guard.dart';
import '../../core/widgets/fit_text.dart';
import '../../core/widgets/yb_brand.dart';
import '../../core/widgets/yb_widgets.dart';
import '../../core/widgets/photo.dart' show YbPhoto, changePhoto;
import '../../core/widgets/pull_down.dart'
    show ybPullDownDivider, ybPullDownMenuStyle;
import '../admin/pages/admin_summary.dart';
import '../admin/state/admin_providers.dart';
import 'invite_art.dart';
import 'manager_invite_card.dart' show ManagerInviteCards;
import 'state/avatar.dart';
import '../club/data/club_models.dart' show memberDues;
import '../club/state/club_providers.dart';
import '../gear/data/gear_models.dart' show GearCategory, Shop;
import '../gear/pages/product_art.dart';
import '../gear/state/gear_providers.dart';
import '../pb_plus/pb_plus_models.dart';
import '../pb_plus/pb_plus_providers.dart';
import '../shop/data/shop_offer.dart' show ShopOffer, latestPaidOffer;
import '../shop/pages/shop_plan_page.dart' show ShopPlanRow, shopPlanSummary;
import '../manage/data/manage_models.dart' show DuesSystemLabel, formatLongDate;
import '../manage/pages/pb_picker.dart';
import '../manage/pages/manage_widgets.dart'
    show FieldError, LabeledField, confirmDestructive;
import '../manage/state/manage_providers.dart';
import '../pb/data/pb_models.dart';
import '../pb/pages/level_guide.dart';
import '../pb/pages/pb_card.dart' show pbBandShade;
import '../auth/state/auth_providers.dart' show authServiceProvider, nameError;
import '../pb/state/providers.dart';
import '../moderation/pages/close_shop_page.dart' show ShopStanding;
import '../../core/widgets/delete_button.dart' show YbDeleteButton;

/// Mode akun yang sedang dipakai. Halaman Akun sama untuk ketiganya, hanya
/// bagian atas dan menunya yang berbeda (P14, K25, T5 di Final Design v4).
enum AccountMode { player, manager, shop, admin }

/// P14 Akun pemain, K25 Akun pengurus, T5 Akun toko.
class AccountPage extends ConsumerWidget {
  const AccountPage({super.key, this.mode = AccountMode.player});

  final AccountMode mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider);
    final prefs = ref.watch(preferencesProvider);
    final savedCount = ref.watch(savedProvider).length;
    final clubCount = ref.watch(membershipProvider).length;
    final manage = ref.watch(manageProvider);
    final shop = ref.watch(ownShopProvider);
    final themeMode = ref.watch(themeModeProvider);
    final profilePublic = ref.watch(profilePublicProvider);
    final shareInterest = ref.watch(shareInterestProvider);
    final isAdmin = ref.watch(isAdminProvider).value ?? false;
    final pbs = ref.watch(myPbsProvider);
    final ownsPb =
        pbs.where((p) => p.id == manage.pb?.id).firstOrNull?.owner ?? true;
    if (user == null && mode == AccountMode.player) {
      return const _GuestAccount();
    }

    final unpaid = ref
        .watch(membershipProvider)
        .fold(0, (n, m) => n + memberDues(m.events, m.memberId).unpaid.length);

    // Ganti mode tetap di tab Akun, supaya tidak terasa dilempar ke tempat lain.
    void switchTo(AccountMode target) => switch (target) {
      AccountMode.player => context.go('/akun'),
      AccountMode.manager =>
        manage.hasPb ? context.go('/kelola/akun') : context.push('/daftar-pb'),
      AccountMode.shop =>
        shop.hasShop
            ? context.go('/toko-saya/akun')
            : context.push('/daftar-toko'),
      AccountMode.admin => context.go('/admin/akun'),
    };

    // Semua mode ada di satu daftar pilihan (bottom sheet), jadi Admin
    // dengan empat mode tetap muat di layar kecil.
    final modeOptions = <_ModeOption>[
      (
        mode: AccountMode.player,
        title: 'Pemain',
        subtitle: 'Cari dan simpan PB',
        icon: Icons.sports_tennis_rounded,
      ),
      if (manage.hasPb || mode == AccountMode.manager)
        (
          mode: AccountMode.manager,
          title: 'Pengurus PB',
          subtitle: manage.pb?.name ?? 'Kelola PB-mu',
          icon: Icons.groups_outlined,
        ),
      if (shop.hasShop)
        (
          mode: AccountMode.shop,
          title: 'Toko',
          subtitle: shop.shop?.name ?? 'Tokomu',
          icon: Icons.storefront_outlined,
        ),
      if (isAdmin || mode == AccountMode.admin)
        (
          mode: AccountMode.admin,
          title: 'Admin',
          subtitle: 'Kelola konten dan toko YukBadmin',
          icon: Icons.admin_panel_settings_outlined,
        ),
    ];
    // Tur hanya menyorot Akun pemain. Akun mode lain bisa sempat tampil
    // bersamaan saat berpindah mode, jadi kuncinya tidak dipasang di sana.
    final roleKey = mode == AccountMode.player
        ? TourKeys.accountManagerRole
        : null;

    // Bukan ListView, supaya semua bagian sudah dibangun dan bisa disorot tur.
    return YbCollapsingTitle(
      title: 'Akun',
      child: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            YbArcHero(
              // Baris gantinya sudah membawa ruang sentuh di bawahnya.
              padding: EdgeInsets.fromLTRB(
                20,
                12,
                20,
                modeOptions.length < 2 || mode == AccountMode.player ? 20 : 4,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            'Akun',
                            style: YbText.hero(
                              size: 32,
                              color: YbColors.onNight,
                            ),
                          ),
                        ),
                      ),
                      YbNightIconButton(
                        icon: Icons.help_outline_rounded,
                        tooltip: 'Bantuan',
                        onPressed: () => context.push('/bantuan'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: modeOptions.length < 2
                        ? CrossAxisAlignment.center
                        : CrossAxisAlignment.start,
                    children: [
                      _AvatarButton(initials: user?.initials ?? '?'),
                      const SizedBox(width: 14),
                      Expanded(
                        child: _NameBlock(
                          name: user?.name ?? '-',
                          email: user?.email ?? '-',
                          // Mode sekarang sekaligus tombol gantinya. Yang
                          // hanya punya satu mode tidak perlu melihatnya.
                          mode: modeOptions.length < 2
                              ? null
                              : _ModeSwitch(
                                  key: manage.hasPb ? roleKey : null,
                                  options: modeOptions,
                                  selected: mode,
                                  onSelect: (m) {
                                    if (m != mode) switchTo(m);
                                  },
                                ),
                        ),
                      ),
                    ],
                  ),
                  if (mode == AccountMode.player) ...[
                    SizedBox(height: modeOptions.length < 2 ? 20 : 4),
                    _LevelPanel(prefs),
                  ],
                ],
              ),
            ),
            if (mode == AccountMode.manager)
              if (manage.pb case final pb?)
                _PbBand(pb: pb, plan: ref.watch(pbPlusStatusProvider).value),
            if (mode == AccountMode.shop)
              if (shop.shop case final s?)
                _ShopBand(
                  shop: s,
                  products: shop.products.length,
                  plan: shopPlanSummary(shop, ref.watch(nowProvider)()),
                  offers: shop.offers,
                ),
            _PageBody(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (mode == AccountMode.player &&
                      user != null &&
                      !user.emailVerified) ...[
                    const SizedBox(height: 16),
                    _VerifyBanner(email: user.email),
                  ],
                  const ManagerInviteCards(padding: EdgeInsets.only(top: 16)),
                  const SizedBox(height: 18),
                  ...switch (mode) {
                    AccountMode.player => [
                      YbSectionTitle('Aktivitas saya'),
                      const SizedBox(height: 10),
                      YbGroup(
                        children: [
                          YbListRow(
                            key: TourKeys.accountClub,
                            icon: Icons.calendar_month_outlined,
                            title: 'PB-ku',
                            subtitle: clubCount == 0
                                ? 'PB tempat kamu jadi member atau pengurus'
                                : 'Jadwal dan iuran di $clubCount PB',
                            onTap: () => context.push('/pb-ku'),
                          ),
                          YbListRow(
                            icon: Icons.receipt_long_outlined,
                            title: 'Riwayat transaksi',
                            subtitle: 'Semua iuranmu',
                            tag: unpaid == 0
                                ? null
                                : YbStatusText(
                                    '$unpaid belum',
                                    tone: YbTagTone.warning,
                                  ),
                            onTap: () => context.push('/riwayat'),
                          ),
                          YbListRow(
                            icon: Icons.campaign_outlined,
                            title: 'Lombaku',
                            subtitle: 'Lihat status pengajuanmu',
                            onTap: () => context.push('/lombaku'),
                          ),
                          YbListRow(
                            icon: Icons.star_outline_rounded,
                            title: 'PB tersimpan',
                            subtitle: savedCount == 0
                                ? 'Lihat PB yang kamu simpan'
                                : '$savedCount PB kamu simpan',
                            onTap: () => context.push('/tersimpan'),
                          ),
                          YbListRow(
                            icon: Icons.tune_rounded,
                            title: 'Preferensi main',
                            subtitle: [
                              'Level ${prefs.playLevel.label}',
                              if (prefs.weekdays.isNotEmpty)
                                dayList(prefs.weekdays),
                            ].join(', '),
                            onTap: () => context.push('/preferensi/ubah'),
                          ),
                          YbListRow(
                            icon: Icons.play_circle_outline_rounded,
                            title: 'Tur aplikasi',
                            subtitle: 'Lihat lagi cara memakai YukBadmin',
                            onTap: () => startPlayerTour(context, ref),
                          ),
                        ],
                      ),
                    ],
                    AccountMode.manager => [
                      const YbSectionTitle('PB ini'),
                      const SizedBox(height: 10),
                      YbGroup(
                        children: [
                          YbListRow(
                            icon: Icons.swap_horiz_rounded,
                            title: 'Ganti PB',
                            subtitle: pbs.length > 1
                                ? '${pbs.length} PB yang kamu urus'
                                : 'Atau daftarkan PB baru',
                            onTap: () => showPbPicker(context),
                          ),
                          YbListRow(
                            icon: Icons.badge_outlined,
                            title: 'Profil PB',
                            subtitle: 'Nama, lokasi, jadwal, foto',
                            onTap: () => context.push('/kelola/profil'),
                          ),
                          YbListRow(
                            key: TourKeys.profileManagers,
                            icon: Icons.groups_outlined,
                            title: 'Pengurus PB',
                            subtitle: manage.helpers == 0
                                ? 'Baru kamu sendiri'
                                : 'Kamu dan ${manage.helpers} pengurus lain',
                            onTap: () => context.push('/kelola/pengurus'),
                          ),
                          YbListRow(
                            icon: Icons.account_balance_wallet_outlined,
                            title: 'Sistem iuran',
                            subtitle: manage.duesSystem.summary(
                              manage.pb?.feePerSession ?? 0,
                            ),
                            onTap: () => context.push('/kelola/sistem-iuran'),
                          ),
                          YbListRow(
                            icon: Icons.bolt_rounded,
                            title: 'Paket PB',
                            subtitle: _planSubtitle(
                              ref.watch(pbPlusStatusProvider).value,
                            ),
                            onTap: () => context.push('/kelola/paket'),
                          ),
                          // Hanya pemiliknya, dan belum sedang dihapus.
                          if (ownsPb && manage.pb?.deleteAt == null)
                            YbListRow(
                              icon: YbDeleteButton.icon,
                              title: 'Hapus PB',
                              subtitle: 'Bisa dibatalkan selama 7 hari.',
                              onTap: () => context.push('/kelola/hapus-pb'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 26),
                      const YbSectionTitle('Lainnya'),
                      const SizedBox(height: 10),
                      YbGroup(
                        children: [
                          YbListRow(
                            icon: Icons.visibility_outlined,
                            title: 'Lihat sebagai member',
                            subtitle: 'Coba tampilan member PB-mu',
                            onTap: () => context.push('/kelola/lihat-member'),
                          ),
                          YbListRow(
                            icon: Icons.campaign_outlined,
                            title: 'Lombaku',
                            subtitle: 'Lihat status pengajuanmu',
                            onTap: () => context.push('/lombaku'),
                          ),
                          YbListRow(
                            icon: Icons.play_circle_outline_rounded,
                            title: 'Tur pengurus',
                            subtitle: 'Lihat lagi cara mengelola PB',
                            onTap: () {
                              context.go('/kelola/beranda');
                              startManagerTour(context, ref);
                            },
                          ),
                        ],
                      ),
                    ],
                    AccountMode.admin => [const AdminSummaryCard()],
                    AccountMode.shop => [
                      const ShopStanding(),
                      const YbSectionTitle('Toko ini'),
                      const SizedBox(height: 10),
                      YbGroup(
                        children: [
                          YbListRow(
                            icon: Icons.storefront_outlined,
                            title: 'Profil toko',
                            subtitle: 'Alamat, jam buka, WhatsApp',
                            onTap: () => context.push('/toko-saya/profil'),
                          ),
                          const ShopPlanRow(),
                          if (shop.shop?.deleteAt == null)
                            YbListRow(
                              icon: YbDeleteButton.icon,
                              title: 'Hapus toko',
                              subtitle: 'Akunmu tetap ada.',
                              onTap: () => context.push('/toko-saya/hapus'),
                            ),
                        ],
                      ),
                    ],
                  },
                  if (mode != AccountMode.admin &&
                      (!manage.hasPb || !shop.hasShop)) ...[
                    const SizedBox(height: 24),
                    if (!manage.hasPb) ...[
                      _RoleInvite(
                        key: roleKey,
                        art: const CourtArtMini(),
                        title: 'Punya PB sendiri?',
                        subtitle: 'Atur member, jadwal, iuran',
                        semanticLabel: 'Punya PB sendiri? Daftarkan PB',
                        night: true,
                        onTap: () => context.push('/daftar-pb'),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (!shop.hasShop)
                      _RoleInvite(
                        art: const GripArtMini(),
                        title: 'Punya toko perlengkapan?',
                        subtitle: 'Tampilkan produkmu di YukBadmin',
                        semanticLabel:
                            'Punya toko perlengkapan? Ajukan kerja sama',
                        onTap: () => context.push('/daftar-toko'),
                      ),
                  ],
                  if (mode == AccountMode.player) ...[
                    const SizedBox(height: 24),
                    YbSectionTitle('Privasi'),
                    const SizedBox(height: 10),
                    YbGroup(
                      children: [
                        _PrivacySwitch(
                          title: 'Profilku terlihat member lain',
                          note: 'Nama, level, dan kecamatan. Kontak tetap rahasia.',
                          value: profilePublic,
                          onChanged: ref
                              .read(profilePublicProvider.notifier)
                              .set,
                        ),
                        _PrivacySwitch(
                          title: 'Toko boleh tahu minatku',
                          note: 'Nama dan jumlah tekan saja. Email, nomor HP, dan PB tidak dibagikan.',
                          value: shareInterest,
                          onChanged: ref
                              .read(shareInterestProvider.notifier)
                              .set,
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 24),
                  YbSectionTitle('Tampilan'),
                  const SizedBox(height: 10),
                  YbSegmented<ThemeMode>(
                    options: const [
                      (ThemeMode.system, 'Ikut HP', null),
                      (ThemeMode.light, 'Terang', null),
                      (ThemeMode.dark, 'Gelap', null),
                    ],
                    selected: themeMode,
                    onChanged: (m) =>
                        ref.read(themeModeProvider.notifier).set(m),
                  ),
                  // Hanya admin: memeriksa gaya iOS dan Android di satu HP.
                  if (isAdmin) ...[
                    const SizedBox(height: 24),
                    YbSectionTitle('Gaya app'),
                    const SizedBox(height: 10),
                    YbSegmented<YbLook>(
                      options: const [
                        (YbLook.system, 'Ikut HP', null),
                        (YbLook.ios, 'iOS', null),
                        (YbLook.android, 'Android', null),
                      ],
                      selected: ref.watch(lookProvider),
                      onChanged: (look) =>
                          ref.read(lookProvider.notifier).set(look),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Hanya di HP ini. App akan dimulai ulang.',
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                  ],
                  const SizedBox(height: 16),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      foregroundColor: YbColors.error,
                    ),
                    onPressed: () async {
                      final ok = await confirmDestructive(
                        context,
                        title: 'Keluar dari YukBadmin?',
                        message: 'PB, toko, dan simpananmu tetap ada di HP ini. Semuanya muncul lagi saat kamu masuk dengan akun yang sama.',
                        confirmLabel: 'Keluar',
                      );
                      if (!ok || !context.mounted) return;
                      // Data tiap akun disimpan terpisah, jadi akun berikutnya tetap
                      // mulai bersih tanpa menghapus apa pun.
                      ref.read(sessionProvider.notifier).signOut();
                    },
                    child: const Text('Keluar'),
                  ),
                  // Lebih tenang dari Keluar supaya tidak tertukar. Akunnya
                  // baru dihapus di halaman berikutnya.
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      foregroundColor: YbColors.muted,
                    ),
                    onPressed: () => context.push('/hapus-akun'),
                    child: const Text('Hapus akun'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Isi halaman di bawah kepala, di lapisannya sendiri: saat digulir cukup
/// digeser, tidak digambar ulang.
class _PageBody extends StatelessWidget {
  const _PageBody({required this.padding, required this.child});

  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Padding(padding: padding, child: child),
  );
}

/// Satu pilihan mode di daftar Ganti mode.
typedef _ModeOption = ({
  AccountMode mode,
  String title,
  String subtitle,
  IconData icon,
});

/// Keterangan baris Paket PB di Akun.
String _planSubtitle(PbPlusStatus? status) {
  if (status == null) return 'Gratis atau PB Plus';
  if (status.plus) return 'PB Plus sampai ${formatLongDate(status.planUntil!)}';
  return 'PB Gratis';
}

/// PB yang sedang diurus, selebar layar di bawah kepala: sampulnya, namanya,
/// dan paketnya. Ditekan untuk melihat halamannya seperti pemain.
class _PbBand extends StatelessWidget {
  const _PbBand({required this.pb, required this.plan});

  final Pb pb;

  /// Null selama belum terbaca.
  final PbPlusStatus? plan;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    hint: 'Lihat halaman PB',
    child: Material(
      color: YbBrand.courtDeep,
      clipBehavior: Clip.hardEdge,
      child: Stack(
        children: [
          Positioned.fill(
            child: ExcludeSemantics(child: PbCover(pb: pb, showLamps: false)),
          ),
          Positioned.fill(child: DecoratedBox(decoration: pbBandShade())),
          InkWell(
            onTap: () => context.push('/pb/${pb.id}'),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 96),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          YbFitText(
                            pb.name,
                            minSize: 22,
                            maxLines: 2,
                            style: YbText.score(size: 29, color: Colors.white),
                          ),
                          if (plan case final plan?)
                            Text(
                              '${plan.plus ? 'PB Plus' : 'PB Gratis'} · '
                              '${plan.activeMembers} dari '
                              '${plan.memberLimit} member aktif',
                              style: YbText.body(size: 13, color: Colors.white),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Text(
                      'Lihat',
                      style: YbText.body(
                        size: 13,
                        weight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Toko yang sedang dikelola, di bawah kepala Akun.
class _ShopBand extends StatelessWidget {
  const _ShopBand({
    required this.shop,
    required this.products,
    required this.plan,
    required this.offers,
  });

  final Shop shop;
  final int products;
  final ({String text, bool needsAction}) plan;
  final List<ShopOffer> offers;

  @override
  Widget build(BuildContext context) {
    final running = plan.needsAction ? null : latestPaidOffer(offers);
    final shown = products.clamp(0, shop.maxProducts);
    return Semantics(
      button: true,
      hint: 'Lihat halaman toko',
      child: Material(
        color: YbColors.isDark ? YbBrand.nightRaised : YbBrand.nightOut,
        child: InkWell(
          onTap: () => context.push('/toko/${shop.id}'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox.square(
                    dimension: 64,
                    child: YbPhoto(
                      path: shop.logoPath ?? shop.coverPath,
                      thumb: true,
                      fallback: const ProductArt(category: GearCategory.raket),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      YbFitText(
                        shop.name,
                        minSize: 18,
                        maxLines: 2,
                        style: YbText.score(size: 25, color: YbColors.onNight),
                      ),
                      Text(
                        running == null
                            ? plan.text
                            : 'Paket ${running.plan.label} · $shown dari '
                                  '${shop.maxProducts} produk',
                        style: YbText.body(size: 13, color: YbColors.onNight),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'Lihat',
                  style: YbText.body(
                    size: 13,
                    weight: FontWeight.w600,
                    color: YbColors.onNight,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Nama, email, dan mode di kepala Akun. Tombol pensil membuka lembar ubah
/// nama.
class _NameBlock extends StatelessWidget {
  const _NameBlock({
    required this.name,
    required this.email,
    required this.mode,
  });

  final String name;
  final String email;
  final Widget? mode;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: mode == null
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: YbText.display(size: 21, color: YbColors.onNight),
              ),
              YbFitText(
                email,
                style: YbText.body(size: 13, color: YbBrand.nightMuted),
                minSize: 12,
                maxLines: 2,
              ),
              ?mode,
            ],
          ),
        ),
        IconButton(
          icon: Icon(Icons.edit_outlined, size: 22, color: YbColors.onNight),
          tooltip: 'Ubah nama',
          alignment: Alignment.centerRight,
          padding: EdgeInsets.zero,
          constraints: BoxConstraints(minWidth: ybMinTap, minHeight: ybMinTap),
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            useRootNavigator: true,
            // Menarik lembar turun menutupnya tanpa bertanya (lihat
            // DiscardGuard).
            enableDrag: false,
            showDragHandle: false,
            builder: (_) => _NameSheet(name: name),
          ),
        ),
      ],
    );
  }
}

/// Lembar ubah nama. Kolomnya di lembar tersendiri supaya susunan kepala
/// halaman Akun tidak bergeser saat papan ketik muncul.
class _NameSheet extends ConsumerStatefulWidget {
  const _NameSheet({required this.name});

  final String name;

  @override
  ConsumerState<_NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends ConsumerState<_NameSheet> {
  final _form = GlobalKey<FormState>();
  late final _controller = TextEditingController(text: widget.name);
  var _saving = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final name = _controller.text.trim();
    if (name == widget.name) return Navigator.of(context).pop();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(authServiceProvider).updateName(name);
      if (mounted) Navigator.of(context).pop();
    } on Object {
      if (!mounted) return;
      // Galat ditulis di lembar: snackbar akan tertutup lembar ini.
      setState(() {
        _saving = false;
        _error = 'Nama gagal disimpan. Periksa koneksi, lalu coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, child) => DiscardGuard(
      dirty: _controller.text.trim() != widget.name,
      busy: _saving,
      child: child!,
    ),
    child: _sheet(context),
  );

  Widget _sheet(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Ubah nama', style: YbText.display(size: 20)),
                const SizedBox(height: 16),
                LabeledField(
                  label: 'Namamu',
                  child: TextFormField(
                    controller: _controller,
                    autofocus: true,
                    enabled: !_saving,
                    textCapitalization: TextCapitalization.words,
                    autofillHints: const [AutofillHints.name],
                    textInputAction: TextInputAction.done,
                    maxLength: 80,
                    decoration: const InputDecoration(counterText: ''),
                    autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                    validator: (v) => nameError(v ?? ''),
                    onFieldSubmitted: (_) => _save(),
                  ),
                ),
                if (_error case final error?) ...[
                  FieldError(error),
                  const SizedBox(height: 12),
                ],
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: const Text('Simpan'),
                ),
                const SizedBox(height: 4),
                TextButton(
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                  child: const Text('Batal'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Level pemain sebesar papan skor, dengan artinya, lokasi, dan hari mainnya.
/// Hurufnya tidak berdiri sendiri: "F" saja mudah terbaca sebagai nilai jelek,
/// padahal artinya langkah pertama.
class _LevelPanel extends StatelessWidget {
  const _LevelPanel(this.prefs);

  final PlayerPreferences prefs;

  @override
  Widget build(BuildContext context) {
    final level = prefs.playLevel;
    final compact = ybCompact(context);
    final area = prefs.area ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ExcludeSemantics(
              child: Container(
                width: compact ? 66 : 92,
                height: compact ? 76 : 106,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: YbColors.accent,
                  borderRadius: BorderRadius.circular(YbRadius.lg),
                ),
                child: Text(
                  level.label,
                  textScaler: TextScaler.noScaling,
                  style: YbText.score(
                    size: compact ? 68 : 96,
                    color: YbColors.onAccent,
                  ).copyWith(height: 0.9),
                ),
              ),
            ),
            SizedBox(width: compact ? 14 : 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Wrap: di layar sempit berhuruf besar tautannya turun
                  // sebaris.
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    children: [
                      Text(
                        'Level ${level.label}',
                        style: YbText.display(
                          size: 20,
                          color: YbColors.onNight,
                        ),
                      ),
                      InkWell(
                        onTap: () => showLevelGuide(context, highlight: level),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: ybMinTap),
                          child: Align(
                            widthFactor: 1,
                            heightFactor: 1,
                            child: Text(
                              'Arti level',
                              style: YbText.body(
                                size: 13,
                                weight: FontWeight.w600,
                                color: YbColors.accent,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    levelMeanings[level]!.$2,
                    style: YbText.body(size: 13, color: YbBrand.nightMuted),
                  ),
                  if (area.isNotEmpty) ...[
                    const SizedBox(height: 9),
                    _fact(Icons.place_outlined, area),
                  ],
                  if (prefs.weekdays.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    _fact(
                      Icons.calendar_month_outlined,
                      dayList(prefs.weekdays),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Semantics(
          label:
              'Urutan level dari F untuk pemula sampai S untuk atlet. '
              'Levelmu ${level.label}.',
          excludeSemantics: true,
          child: LevelScale(level),
        ),
      ],
    );
  }

  Widget _fact(IconData icon, String text) => Row(
    children: [
      Icon(icon, size: 17, color: YbColors.accent),
      const SizedBox(width: 7),
      Expanded(
        child: Text(
          text,
          style: YbText.body(size: 13, color: YbColors.onNight),
        ),
      ),
    ],
  );
}

/// Satu sakelar di kartu Privasi.
class _PrivacySwitch extends StatelessWidget {
  const _PrivacySwitch({
    required this.title,
    required this.note,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String note;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => YbSwitchTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    value: value,
    onChanged: onChanged,
    title: Text(title, style: YbText.body(size: 15, weight: FontWeight.w600)),
    subtitle: Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text(note, style: YbText.body(size: 13, color: YbColors.muted)),
    ),
  );
}

/// Mode akun sekarang, sekaligus tombol untuk menggantinya. Mode jarang
/// diganti, jadi cukup satu tombol yang membuka daftar.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelect,
  });

  final List<_ModeOption> options;
  final AccountMode selected;
  final ValueChanged<AccountMode> onSelect;

  /// Pilihan mode di menu yang menempel di tombolnya (pull-down gaya iOS),
  /// lengkap dengan ikon dan keterangan singkat tiap mode.
  List<Widget> _menuItems() => [
    for (final (i, o) in options.indexed) ...[
      if (i > 0) ybPullDownDivider(),
      Semantics(
        selected: o.mode == selected,
        child: MenuItemButton(
          onPressed: () {
            if (o.mode != selected) onSelect(o.mode);
          },
          style: ButtonStyle(
            minimumSize: const WidgetStatePropertyAll(Size(280, 60)),
            maximumSize: const WidgetStatePropertyAll(
              Size(320, double.infinity),
            ),
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            ),
            foregroundColor: WidgetStatePropertyAll(YbColors.ink),
            overlayColor: WidgetStatePropertyAll(
              YbColors.ink.withValues(alpha: 0.06),
            ),
          ),
          // Ruang centang selalu ada supaya teks tetap sejajar.
          leadingIcon: SizedBox(
            width: 20,
            child: o.mode == selected
                ? Icon(Icons.check_rounded, size: 18, color: YbColors.ink)
                : null,
          ),
          trailingIcon: Icon(
            o.icon,
            size: 22,
            color: o.mode == selected ? YbColors.primary : YbColors.muted,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                o.title,
                style: YbText.body(
                  size: 16,
                  weight: o.mode == selected
                      ? FontWeight.w700
                      : FontWeight.w500,
                ),
              ),
              Text(
                o.subtitle,
                style: YbText.body(size: 13, color: YbColors.muted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final current = options.where((o) => o.mode == selected).firstOrNull;
    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      style: ybPullDownMenuStyle(),
      menuChildren: _menuItems(),
      builder: (context, menu, _) => Semantics(
        button: true,
        label: 'Ganti mode, sekarang ${current?.title ?? '-'}',
        excludeSemantics: true,
        onTap: () => menu.isOpen ? menu.close() : menu.open(),
        child: InkWell(
          onTap: () => menu.isOpen ? menu.close() : menu.open(),
          child: Container(
            constraints: BoxConstraints(minHeight: ybMinTap),
            padding: const EdgeInsets.only(top: 2),
            alignment: Alignment.topLeft,
            child: Text.rich(
              TextSpan(
                text: 'Mode ${current?.title ?? '-'}',
                children: [
                  TextSpan(
                    text: '  Ganti',
                    style: TextStyle(color: YbColors.accent),
                  ),
                ],
              ),
              style: YbText.body(
                size: 13,
                weight: FontWeight.w600,
                color: YbColors.onNight,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// P14b: email belum diverifikasi. Belum ada server pengirim email, jadi
/// banner ini hanya memberi tahu, tanpa tombol "Kirim ulang" yang tidak
/// benar-benar mengirim apa pun.
class _VerifyBanner extends StatelessWidget {
  const _VerifyBanner({required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: YbColors.warningSoft,
        borderRadius: BorderRadius.circular(YbRadius.lg),
      ),
      child: Row(
        children: [
          Icon(Icons.mark_email_unread_outlined, color: YbColors.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Email belum diverifikasi',
                  style: YbText.body(
                    size: 15,
                    weight: FontWeight.w600,
                    color: YbColors.warning,
                  ),
                ),
                Text(
                  'Buka tautan verifikasi yang kami kirim ke $email, lalu masuk lagi.',
                  style: YbText.body(size: 13, color: YbColors.warning),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Foto profil. Ditekan untuk mengambil, memilih, atau menghapus foto; tanpa
/// foto tampil inisial.
class _AvatarButton extends ConsumerWidget {
  const _AvatarButton({required this.initials});

  final String initials;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final avatar = ref.watch(avatarProvider);
    final initialsView = Container(
      alignment: Alignment.center,
      color: YbColors.accent,
      // Kotaknya tidak ikut membesar, jadi hurufnya juga tidak.
      child: Text(
        initials,
        textScaler: TextScaler.noScaling,
        style: YbText.score(size: 27, color: YbColors.onAccent),
      ),
    );

    Future<void> edit() async {
      final change = await changePhoto(
        context,
        ref,
        title: 'Foto profil',
        current: avatar,
      );
      if (change == null || !context.mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      try {
        await ref.read(avatarProvider.notifier).change(change.path);
      } on Object {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Foto profil belum terkirim. Periksa koneksi, lalu coba lagi.',
            ),
          ),
        );
      }
    }

    return Semantics(
      button: true,
      label: avatar == null ? 'Tambah foto profil' : 'Ubah foto profil',
      excludeSemantics: true,
      onTap: edit,
      child: GestureDetector(
        onTap: edit,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: SizedBox(
            width: 64,
            height: 64,
            child: avatar == null
                ? initialsView
                : YbPhoto(path: avatar, fallback: initialsView, thumb: true),
          ),
        ),
      ),
    );
  }
}

/// Ajakan mendaftar peran baru: PB di biru malam berbayangan limau, toko di
/// limau berbayangan gelap.
class _RoleInvite extends StatelessWidget {
  const _RoleInvite({
    super.key,
    required this.art,
    required this.title,
    required this.subtitle,
    required this.semanticLabel,
    required this.onTap,
    this.artWidth = 84,
    this.night = false,
  });

  final Widget art;
  final double artWidth;
  final String title;
  final String subtitle;
  final String semanticLabel;
  final VoidCallback onTap;

  /// Biru malam, bukan limau.
  final bool night;

  @override
  Widget build(BuildContext context) {
    final ink = night ? YbColors.onNight : YbColors.onAccent;
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 4, bottom: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(YbRadius.lg),
          boxShadow: [
            BoxShadow(
              color: night ? YbColors.accent : YbDepth.popEdge,
              offset: const Offset(4, 4),
            ),
          ],
        ),
        child: Material(
          color: night ? YbColors.night : YbColors.accent,
          borderRadius: BorderRadius.circular(YbRadius.lg),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  SizedBox(
                    width: ybCompact(context) ? artWidth * 0.7 : artWidth,
                    child: art,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        YbFitText(
                          title,
                          style: YbText.display(size: 16, color: ink),
                          minSize: 14,
                          maxLines: 4,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: YbText.body(
                            size: 13,
                            color: night ? YbBrand.nightMuted : ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 22,
                    color: night ? YbColors.accent : ink,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Akun untuk tamu: ajakan masuk, lalu bantuan dan tur yang bisa dipakai tanpa
/// akun.
class _GuestAccount extends ConsumerWidget {
  const _GuestAccount();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return YbCollapsingTitle(
      title: 'Akun',
      child: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            YbArcHero(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Akun',
                      style: YbText.hero(size: 32, color: YbColors.onNight),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Kamu sedang memakai YukBadmin sebagai tamu.',
                    style: YbText.body(
                      color: YbColors.onNight.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
              child: _RoleInvite(
                art: Icon(
                  Icons.person_add_alt_1_outlined,
                  size: 30,
                  color: YbColors.accent,
                ),
                artWidth: 34,
                title: 'Masuk atau buat akun',
                subtitle: 'Gabung PB, bayar iuran, ikut lomba',
                semanticLabel: 'Masuk atau buat akun',
                night: true,
                onTap: () => context.push('/masuk'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
              child: YbGroup(
                children: [
                  YbListRow(
                    icon: Icons.help_outline_rounded,
                    title: 'Bantuan',
                    subtitle: 'Pertanyaan yang sering muncul',
                    onTap: () => context.push('/bantuan'),
                  ),
                  YbListRow(
                    icon: Icons.play_circle_outline_rounded,
                    title: 'Tur aplikasi',
                    subtitle: 'Lihat cara memakai YukBadmin',
                    onTap: () => startPlayerTour(context, ref),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
