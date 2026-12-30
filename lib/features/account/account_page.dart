import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/look.dart';
import '../../app/platform.dart';
import '../../app/theme.dart';
import '../../app/theme_mode.dart';
import '../../app/tours.dart';
import '../../core/widgets/discard_guard.dart';
import '../../core/widgets/fit_text.dart' show YbFitText;
import '../../core/widgets/yb_brand.dart';
import '../../core/widgets/yb_widgets.dart';
import '../../core/widgets/photo.dart' show YbPhoto, changePhoto;
import '../../core/widgets/pull_down.dart'
    show ybPullDownDivider, ybPullDownMenuStyle;
import '../admin/pages/admin_summary.dart';
import '../admin/state/admin_providers.dart';
import 'manager_invite_card.dart' show ManagerInviteCards;
import 'state/avatar.dart';
import '../club/state/club_providers.dart';
import '../gear/state/gear_providers.dart';
import '../competition/data/competition_models.dart' show shortDate;
import '../pb_plus/pb_plus_models.dart';
import '../pb_plus/pb_plus_providers.dart';
import '../shop/pages/shop_plan_page.dart' show ShopPlanRow;
import '../manage/data/manage_models.dart' show DuesSystemLabel;
import '../manage/pages/pb_picker.dart';
import '../manage/pages/manage_widgets.dart'
    show FieldError, LabeledField, confirmDestructive;
import '../manage/state/manage_providers.dart';
import '../pb/data/pb_models.dart';
import '../pb/pages/level_guide.dart';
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
    if (user == null && mode == AccountMode.player) {
      return const _GuestAccount();
    }

    final days = prefs.weekdays.toList()..sort();
    final dayText = days.isEmpty
        ? 'hari belum dipilih'
        : days.map((d) => dayShort[d]).join(', ');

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
              depth: 26,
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
                    const SizedBox(height: 14),
                    _LevelPanel(prefs.playLevel),
                  ],
                  const SizedBox(height: 4),
                ],
              ),
            ),
            _PageBody(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (mode == AccountMode.player &&
                      user != null &&
                      !user.emailVerified) ...[
                    const SizedBox(height: 12),
                    _VerifyBanner(email: user.email),
                  ],
                  const ManagerInviteCards(padding: EdgeInsets.only(top: 12)),
                  const SizedBox(height: 24),
                  ...switch (mode) {
                    AccountMode.player => [
                      YbSectionTitle('Aktivitas saya'),
                      const SizedBox(height: 10),
                      YbGroup(
                        look: YbCardLook.edged,
                        children: [
                          YbListRow(
                            key: TourKeys.accountClub,
                            icon: Icons.calendar_today_outlined,
                            title: 'PB-ku',
                            subtitle: clubCount == 0
                                ? 'PB tempat kamu jadi member atau pengurus'
                                : 'Jadwal dan iuran di $clubCount PB',
                            onTap: () => context.push('/pb-ku'),
                          ),
                          YbListRow(
                            icon: Icons.receipt_long_outlined,
                            title: 'Riwayat transaksi',
                            subtitle: 'Iuran yang sudah dan belum dibayar',
                            onTap: () => context.push('/riwayat'),
                          ),
                          YbListRow(
                            icon: Icons.campaign_outlined,
                            title: 'Lombaku',
                            subtitle: 'Promosikan lomba dan lihat statusnya',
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
                            subtitle: [?prefs.area, dayText].join(' · '),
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
                      YbSectionTitle(manage.pb?.name ?? 'PB-mu'),
                      const SizedBox(height: 10),
                      YbGroup(
                        look: YbCardLook.edged,
                        children: [
                          YbListRow(
                            icon: Icons.swap_horiz_rounded,
                            title: 'Ganti PB',
                            subtitle: ref.watch(myPbsProvider).length > 1
                                ? '${ref.watch(myPbsProvider).length} PB yang kamu urus'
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
                            icon: Icons.account_balance_wallet_outlined,
                            title: 'Sistem iuran',
                            subtitle: manage.duesSystem.summary(
                              manage.pb?.feePerSession ?? 0,
                            ),
                            onTap: () => context.push('/kelola/sistem-iuran'),
                          ),
                          YbListRow(
                            icon: Icons.groups_outlined,
                            title: 'Pengurus PB',
                            subtitle: manage.helpers == 0
                                ? 'Baru kamu sendiri'
                                : 'Kamu dan ${manage.helpers} pengurus lain',
                            onTap: () => context.push('/kelola/pengurus'),
                          ),
                          YbListRow(
                            icon: Icons.bolt_rounded,
                            title: 'Paket PB',
                            subtitle: _planSubtitle(
                              ref.watch(pbPlusStatusProvider).value,
                            ),
                            onTap: () => context.push('/kelola/paket'),
                          ),
                          YbListRow(
                            icon: Icons.campaign_outlined,
                            title: 'Lombaku',
                            subtitle: 'Promosikan lomba dan lihat statusnya',
                            onTap: () => context.push('/lombaku'),
                          ),
                          YbListRow(
                            icon: Icons.visibility_outlined,
                            title: 'Lihat sebagai member',
                            subtitle: 'Coba tampilan member PB-mu',
                            onTap: () => context.push('/kelola/lihat-member'),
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
                    AccountMode.admin => [
                      const AdminSummaryCard(),
                      const SizedBox(height: 16),
                      YbGroup(
                        look: YbCardLook.edged,
                        children: [
                          YbListRow(
                            icon: Icons.receipt_long_outlined,
                            title: 'Riwayat pembayaran',
                            subtitle: 'Lomba, paket toko, dan PB Plus',
                            onTap: () => context.push('/admin/pembayaran'),
                          ),
                        ],
                      ),
                    ],
                    AccountMode.shop => [
                      const ShopStanding(),
                      YbSectionTitle(shop.shop?.name ?? 'Tokomu'),
                      const SizedBox(height: 10),
                      YbGroup(
                        look: YbCardLook.edged,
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
                              iconTone: YbTagTone.error,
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
                        icon: Icons.groups_outlined,
                        title: 'Punya PB sendiri?',
                        subtitle: 'Atur member, jadwal, iuran',
                        semanticLabel: 'Punya PB sendiri? Daftarkan PB',
                        background: YbColors.night,
                        foreground: YbColors.onNight,
                        accent: YbColors.accent,
                        onAccent: YbColors.onAccent,
                        // Aksen limau di bayangan, tepi ikon, dan net supaya
                        // setema dengan kartu toko di atas latar biru malam.
                        shadow: YbColors.accent,
                        iconEdge: YbColors.accent,
                        net: true,
                        netColor: YbColors.accent.withValues(alpha: 0.35),
                        onTap: () => context.push('/daftar-pb'),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (!shop.hasShop)
                      _RoleInvite(
                        icon: Icons.storefront_outlined,
                        title: 'Punya toko perlengkapan?',
                        subtitle: 'Tampilkan produkmu di YukBadmin',
                        semanticLabel:
                            'Punya toko perlengkapan? Ajukan kerja sama',
                        background: YbColors.accent,
                        foreground: YbColors.onAccent,
                        accent: YbColors.onAccent,
                        onAccent: YbColors.accent,
                        net: true,
                        onTap: () => context.push('/daftar-toko'),
                      ),
                  ],
                  if (mode == AccountMode.player) ...[
                    const SizedBox(height: 24),
                    YbSectionTitle('Privasi'),
                    const SizedBox(height: 10),
                    YbGroup(
                      look: YbCardLook.edged,
                      children: [
                        YbSwitchTile(
                          // Ruang lega di dalam kartu stiker, setara baris
                          // daftar lain.
                          contentPadding: const EdgeInsets.fromLTRB(
                            16,
                            14,
                            12,
                            14,
                          ),
                          value: profilePublic,
                          onChanged: (v) =>
                              ref.read(profilePublicProvider.notifier).set(v),
                          title: Text(
                            'Profilku terlihat member lain',
                            style: YbText.body(
                              size: 16,
                              weight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            'Nama, level, dan kecamatanmu. Kontak tetap rahasia.',
                            style: YbText.body(size: 13, color: YbColors.muted),
                          ),
                        ),
                        YbSwitchTile(
                          contentPadding: const EdgeInsets.fromLTRB(
                            16,
                            14,
                            12,
                            14,
                          ),
                          value: shareInterest,
                          onChanged: (v) =>
                              ref.read(shareInterestProvider.notifier).set(v),
                          title: Text(
                            'Izinkan toko melihat produk yang kamu minati',
                            style: YbText.body(
                              size: 16,
                              weight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            'Toko hanya melihat namamu dan jumlah tekan. '
                            'Email, nomor HP, dan PB-mu tidak dibagikan.',
                            style: YbText.body(size: 13, color: YbColors.muted),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 24),
                  YbSectionTitle('Tampilan'),
                  const SizedBox(height: 10),
                  YbSegmented<ThemeMode>(
                    options: [
                      (
                        ThemeMode.system,
                        'Sistem',
                        ybIos
                            ? Icons.phone_iphone_rounded
                            : Icons.smartphone_rounded,
                      ),
                      const (
                        ThemeMode.light,
                        'Terang',
                        Icons.light_mode_outlined,
                      ),
                      const (ThemeMode.dark, 'Gelap', Icons.dark_mode_outlined),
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
                        (YbLook.system, 'Sistem', Icons.smartphone_rounded),
                        (YbLook.ios, 'iOS', Icons.phone_iphone_rounded),
                        (YbLook.android, 'Android', Icons.android_rounded),
                      ],
                      selected: ref.watch(lookProvider),
                      onChanged: (look) =>
                          ref.read(lookProvider.notifier).set(look),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Khusus admin dan hanya di HP ini. App dimulai ulang '
                      'dengan gaya yang dipilih.',
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                  ],
                  const SizedBox(height: 28),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      foregroundColor: YbColors.error,
                      side: BorderSide(color: YbColors.line),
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
                    icon: const Icon(Icons.logout_rounded, size: 20),
                    label: const Text('Keluar'),
                  ),
                  const SizedBox(height: 8),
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
  if (status.plus) return 'PB Plus sampai ${shortDate(status.planUntil!)}';
  return 'PB Gratis · ${status.activeMembers} dari ${status.memberLimit} member aktif';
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
    final soft = YbColors.onNight.withValues(alpha: 0.75);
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
                style: YbText.body(size: 14, color: soft),
                minSize: 14,
                maxLines: 2,
              ),
              if (mode case final mode?) ...[const SizedBox(height: 8), mode],
            ],
          ),
        ),
        YbNightIconButton(
          icon: Icons.edit_outlined,
          tooltip: 'Ubah nama',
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
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 20),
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

/// Level pemain di antara tujuh level, dengan artinya. Hurufnya tidak berdiri
/// sendiri: "F" saja mudah terbaca sebagai nilai jelek, padahal artinya
/// langkah pertama.
class _LevelPanel extends StatelessWidget {
  const _LevelPanel(this.level);

  final Level level;

  @override
  Widget build(BuildContext context) {
    final soft = YbText.body(
      size: 12,
      color: YbColors.onNight.withValues(alpha: 0.75),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      decoration: BoxDecoration(
        color: YbBrand.nightGlow.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(YbRadius.lg),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Wrap: di layar sempit berhuruf besar panduannya turun sebaris.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Text(
                  'Level ${level.label}',
                  style: YbText.hero(size: 24, color: YbColors.onNight),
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
                      'Panduan level ›',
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
            levelDescription(level),
            style: YbText.body(
              size: 14,
              color: YbColors.onNight.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 12),
          Semantics(
            label:
                'Urutan level dari F untuk pemula sampai S untuk atlet. '
                'Levelmu ${level.label}.',
            excludeSemantics: true,
            child: Column(
              children: [
                LevelScale(from: level),
                const SizedBox(height: 5),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(child: Text('Pemula', style: soft)),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        'Atlet',
                        textAlign: TextAlign.end,
                        style: soft,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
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
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: YbColors.onNight,
            // Tema bawaan memberi latar putih; di atas biru malam tombol ini
            // kapsul kaca supaya teks putihnya terbaca.
            backgroundColor: Colors.white.withValues(alpha: 0.1),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.3)),
            minimumSize: Size(0, ybMinTap),
            padding: const EdgeInsets.fromLTRB(14, 0, 8, 0),
          ),
          onPressed: () => menu.isOpen ? menu.close() : menu.open(),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(current?.icon ?? Icons.swap_horiz_rounded, size: 18),
                const SizedBox(width: 6),
                Text(
                  current?.title ?? 'Mode',
                  style: YbText.body(
                    size: 14,
                    weight: FontWeight.w600,
                    color: YbColors.onNight,
                  ),
                ),
                const Icon(Icons.arrow_drop_down_rounded, size: 22),
              ],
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

/// Foto profil di hero Akun. Ditekan untuk mengambil, memilih, atau
/// menghapus foto; tanpa foto tampil inisial.
class _AvatarButton extends ConsumerWidget {
  const _AvatarButton({required this.initials});

  final String initials;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final avatar = ref.watch(avatarProvider);
    final initialsView = Container(
      alignment: Alignment.center,
      color: YbBrand.nightRaised,
      child: Text(
        initials,
        style: YbText.body(
          size: 20,
          weight: FontWeight.w800,
          color: YbColors.onNight,
        ),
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
        child: SizedBox(
          width: 64,
          height: 64,
          child: Stack(
            children: [
              Container(
                width: 60,
                height: 60,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: YbColors.onNight.withValues(alpha: 0.55),
                    width: 2,
                  ),
                ),
                child: ClipOval(
                  child: avatar == null
                      ? initialsView
                      : YbPhoto(
                          path: avatar,
                          fallback: initialsView,
                          thumb: true,
                        ),
                ),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: YbColors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: YbColors.night, width: 2),
                  ),
                  child: Icon(
                    Icons.photo_camera_outlined,
                    size: 13,
                    color: YbColors.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ajakan mendaftar peran baru (PB atau toko). Bentuknya sama supaya terbaca
/// sebagai satu kelompok dengan pola net; warnanya berbeda supaya gampang
/// dibedakan: toko limau, PB biru malam beraksen limau.
class _RoleInvite extends StatelessWidget {
  const _RoleInvite({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.semanticLabel,
    required this.background,
    required this.foreground,
    required this.accent,
    required this.onAccent,
    required this.onTap,
    this.net = false,
    this.netColor,
    this.shadow,
    this.iconEdge,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String semanticLabel;
  final Color background;
  final Color foreground;

  /// Warna bulatan panah dan isinya.
  final Color accent;
  final Color onAccent;
  final VoidCallback onTap;
  final bool net;

  /// Warna garis net; bawaannya samar dari [foreground].
  final Color? netColor;

  /// Warna bayangan padat dan tepi kotak ikon; bawaannya tepi stiker biasa.
  final Color? shadow;
  final Color? iconEdge;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 3, bottom: 5),
        decoration: YbDepth.pop(background).copyWith(
          boxShadow: shadow == null
              ? null
              : [BoxShadow(color: shadow!, offset: const Offset(3, 5))],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            if (net)
              Positioned.fill(
                child: netColor == null
                    ? YbNetPattern(color: foreground.withValues(alpha: 0.07))
                    // Net berwarna hanya di sisi kanan dan memudar ke kiri,
                    // supaya tidak menabrak tulisan.
                    : YbNetPattern(color: netColor!, fadeInFrom: 0.45),
              ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration:
                            YbDepth.pop(
                              YbColors.surface,
                              radius: YbRadius.md,
                              offset: Offset.zero,
                            ).copyWith(
                              border: iconEdge == null
                                  ? null
                                  : Border.all(color: iconEdge!, width: 2.5),
                            ),
                        child: Icon(icon, color: YbColors.ink, size: 24),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            YbFitText(
                              title,
                              style: YbText.display(
                                size: 16,
                                color: foreground,
                              ),
                              minSize: 16,
                              maxLines: 4,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: YbText.body(
                                size: 13,
                                color: foreground.withValues(alpha: 0.8),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.arrow_forward_rounded,
                          size: 18,
                          color: onAccent,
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
              depth: 26,
              // Teks tamu hanya dua baris, jadi sisi bawah busur yang
              // melengkung ke atas di tepi kiri hampir menyentuh kalimat.
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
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
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
              child: _RoleInvite(
                icon: Icons.person_add_alt_1_outlined,
                title: 'Masuk atau buat akun',
                subtitle: 'Gabung PB, bayar iuran, ikut lomba',
                semanticLabel: 'Masuk atau buat akun',
                background: YbColors.night,
                foreground: YbColors.onNight,
                accent: YbColors.accent,
                onAccent: YbColors.onAccent,
                shadow: YbColors.accent,
                iconEdge: YbColors.accent,
                net: true,
                netColor: YbColors.accent.withValues(alpha: 0.35),
                onTap: () => context.push('/masuk'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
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
