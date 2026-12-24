import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/look.dart';
import '../../app/platform.dart';
import '../../app/theme.dart';
import '../../app/theme_mode.dart';
import '../../app/tours.dart';
import '../../core/widgets/discard_guard.dart';
import '../../core/widgets/yb_brand.dart';
import '../../core/widgets/yb_widgets.dart';
import '../../core/widgets/photo.dart' show YbPhoto, changePhoto;
import '../../core/widgets/pull_down.dart'
    show ybPullDownDivider, ybPullDownMenuStyle;
import '../admin/pages/admin_summary.dart';
import '../admin/state/admin_providers.dart';
import 'state/avatar.dart';
import '../club/state/club_providers.dart';
import '../gear/state/gear_providers.dart';
import '../competition/data/competition_models.dart' show shortDate;
import '../pb_plus/pb_plus_models.dart';
import '../pb_plus/pb_plus_providers.dart';
import '../shop/pages/shop_plan_page.dart' show ShopPlanRow;
import '../manage/data/manage_models.dart' show DuesSystemLabel;
import '../manage/pages/pb_picker.dart';
import '../manage/pages/manage_widgets.dart' show confirmDestructive;
import '../manage/state/manage_providers.dart';
import '../pb/data/pb_models.dart';
import '../pb/pages/level_guide.dart';
import '../auth/state/auth_providers.dart' show authServiceProvider, nameError;
import '../pb/state/providers.dart';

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

    void switchTo(AccountMode target) => switch (target) {
      AccountMode.player => context.go('/beranda'),
      AccountMode.manager =>
        manage.hasPb
            ? context.go('/kelola/beranda')
            : context.push('/daftar-pb'),
      AccountMode.shop =>
        shop.hasShop
            ? context.go('/toko-saya/produk')
            : context.push('/daftar-toko'),
      AccountMode.admin => context.go('/admin/konten'),
    };

    // Semua mode ada di satu daftar pilihan (bottom sheet), jadi Admin
    // dengan empat mode tetap muat di layar kecil.
    final modeOptions = <_ModeOption>[
      (
        mode: AccountMode.player,
        title: 'Pemain',
        subtitle: 'Cari dan simpan PB',
        icon: Icons.sports_tennis_outlined,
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
                        icon: Icons.help_outline,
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
            Padding(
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
                            icon: Icons.tune,
                            title: 'Preferensi main',
                            subtitle: '${prefs.area} · $dayText',
                            onTap: () => context.push('/preferensi/ubah'),
                          ),
                          YbListRow(
                            icon: Icons.play_circle_outline,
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
                            subtitle: manage.coManagers.isEmpty
                                ? 'Baru kamu sendiri'
                                : 'Kamu dan ${manage.coManagers.length} pengurus lain',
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
                            icon: Icons.visibility_outlined,
                            title: 'Lihat sebagai member',
                            subtitle: 'Coba tampilan member PB-mu',
                            onTap: () => context.push('/kelola/lihat-member'),
                          ),
                          YbListRow(
                            icon: Icons.play_circle_outline,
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
                        ],
                      ),
                    ],
                  },
                  if (mode != AccountMode.admin &&
                      (!manage.hasPb || !shop.hasShop)) ...[
                    const SizedBox(height: 24),
                    _RoleCourt([
                      if (!manage.hasPb)
                        (
                          key: roleKey,
                          title: 'Punya PB sendiri?',
                          subtitle: 'Atur member, jadwal, dan iuran',
                          semanticLabel: 'Punya PB sendiri? Daftarkan PB',
                          onTap: () => context.push('/daftar-pb'),
                        ),
                      if (!shop.hasShop)
                        (
                          key: null,
                          title: 'Punya toko perlengkapan?',
                          subtitle: 'Tampilkan produkmu di YukBadmin',
                          semanticLabel:
                              'Punya toko perlengkapan? Ajukan kerja sama',
                          onTap: () => context.push('/daftar-toko'),
                        ),
                    ]),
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
                            'Nama, level, dan area. Kontak tetap rahasia.',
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
                        ybIos ? Icons.phone_iphone : Icons.smartphone,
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
                        (YbLook.system, 'Sistem', Icons.smartphone),
                        (YbLook.ios, 'iOS', Icons.phone_iphone),
                        (YbLook.android, 'Android', Icons.android),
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
                    icon: const Icon(Icons.logout, size: 20),
                    label: const Text('Keluar'),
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
              Text(email, style: YbText.body(size: 14, color: soft)),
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
                TextFormField(
                  controller: _controller,
                  autofocus: true,
                  enabled: !_saving,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  textInputAction: TextInputAction.done,
                  maxLength: 80,
                  decoration: const InputDecoration(
                    labelText: 'Namamu',
                    counterText: '',
                  ),
                  validator: (v) => nameError(v ?? ''),
                  onFieldSubmitted: (_) => _save(),
                ),
                if (_error case final error?) ...[
                  const SizedBox(height: 6),
                  Text(
                    error,
                    style: YbText.body(size: 13, color: YbColors.error),
                  ),
                ],
                const SizedBox(height: 16),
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
    final scaler = MediaQuery.textScalerOf(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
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
              Text(
                'Level ${level.label}',
                style: YbText.hero(size: 24, color: YbColors.onNight),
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
            levelDescriptions[level]!,
            style: YbText.body(
              size: 14,
              color: YbColors.onNight.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 14),
          Semantics(
            label: 'Urutan level: F, E, D, C, B, A, lalu S',
            excludeSemantics: true,
            child: Row(
              spacing: 4,
              children: [
                for (final l in Level.values)
                  Expanded(
                    child: Container(
                      height: scaler.scale(34),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: l == level
                            ? YbColors.accent
                            : YbColors.onNight.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(YbRadius.sm),
                      ),
                      child: Text(
                        l.label,
                        style: YbText.score(
                          size: 20,
                          color: l == level
                              ? YbColors.onAccent
                              : YbColors.onNight.withValues(alpha: 0.8),
                        ),
                      ),
                    ),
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
                Icon(current?.icon ?? Icons.swap_horiz, size: 18),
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
                      : YbPhoto(path: avatar, fallback: initialsView),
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

/// Satu sisi [_RoleCourt].
typedef _CourtSide = ({
  Key? key,
  String title,
  String subtitle,
  String semanticLabel,
  VoidCallback onTap,
});

/// Ajakan membuka peran baru, digambar sebagai satu lapangan dilihat dari
/// atas: satu sisi untuk PB, satu sisi untuk toko, dan net di tengahnya. Di
/// layar sempit lapangannya diputar, jadi netnya mendatar. Kalau salah satunya
/// sudah ada, yang tersisa tampil sendiri di depan net.
class _RoleCourt extends StatelessWidget {
  const _RoleCourt(this.sides);

  final List<_CourtSide> sides;

  @override
  Widget build(BuildContext context) {
    final roomy =
        MediaQuery.sizeOf(context).width /
            MediaQuery.textScalerOf(context).scale(1) >=
        350;
    final split = sides.length > 1 && roomy;

    Widget side(_CourtSide s) {
      final arrow = Icon(
        Icons.arrow_forward_rounded,
        size: 24,
        color: YbColors.accent,
      );
      final text = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            s.title,
            style: YbText.display(size: 17, color: YbColors.onNight),
          ),
          const SizedBox(height: 4),
          Text(
            s.subtitle,
            style: YbText.body(
              size: 14,
              color: YbColors.onNight.withValues(alpha: 0.78),
            ),
          ),
        ],
      );
      return Semantics(
        key: s.key,
        button: true,
        label: s.semanticLabel,
        excludeSemantics: true,
        onTap: s.onTap,
        child: InkWell(
          onTap: s.onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 16, 18),
            child: split
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [text, const SizedBox(height: 14), arrow],
                  )
                : Row(
                    children: [
                      Expanded(child: text),
                      const SizedBox(width: 12),
                      arrow,
                      if (sides.length > 1) const SizedBox(width: 4),
                    ],
                  ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: YbColors.night,
        borderRadius: BorderRadius.circular(YbRadius.lg),
        border: Border.all(color: YbDepth.popEdge, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: CustomPaint(
          painter: _CourtLines(YbColors.onNight.withValues(alpha: 0.22)),
          child: sides.length > 1 && !split
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    side(sides.first),
                    const _CourtNet(axis: Axis.horizontal),
                    side(sides.last),
                  ],
                )
              : IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: side(sides.first)),
                      const _CourtNet(axis: Axis.vertical),
                      if (split)
                        Expanded(child: side(sides.last))
                      else
                        const SizedBox(width: 26),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

/// Net di [_RoleCourt], dilihat dari atas.
class _CourtNet extends StatelessWidget {
  const _CourtNet({required this.axis});

  /// Arah bentangannya.
  final Axis axis;

  @override
  Widget build(BuildContext context) {
    final side = BorderSide(color: YbColors.accent, width: 1.5);
    final upright = axis == Axis.vertical;
    return Container(
      width: upright ? 14 : null,
      height: upright ? null : 14,
      decoration: BoxDecoration(
        color: YbColors.night,
        border: upright
            ? Border.symmetric(vertical: side)
            : Border.symmetric(horizontal: side),
      ),
      child: ClipRect(
        child: YbNetPattern(
          color: YbColors.accent.withValues(alpha: 0.7),
          cell: 7,
        ),
      ),
    );
  }
}

/// Garis batas lapangan di [_RoleCourt].
class _CourtLines extends CustomPainter {
  const _CourtLines(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRect((Offset.zero & size).deflate(8), line);
  }

  @override
  bool shouldRepaint(_CourtLines old) => old.color != color;
}

/// Ajakan mendaftar peran baru (PB atau toko). Bentuknya sama supaya terbaca
/// sebagai satu kelompok dengan pola net; warnanya berbeda supaya gampang
/// dibedakan: toko limau, PB biru malam beraksen limau.
class _RoleInvite extends StatelessWidget {
  const _RoleInvite({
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
                    : ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (rect) => const LinearGradient(
                          colors: [Colors.transparent, Colors.black],
                          stops: [0.45, 1],
                        ).createShader(rect),
                        child: YbNetPattern(color: netColor!),
                      ),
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
                            Text(
                              title,
                              style: YbText.display(
                                size: 16,
                                color: foreground,
                              ),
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
                    icon: Icons.help_outline,
                    title: 'Bantuan',
                    subtitle: 'Pertanyaan yang sering muncul',
                    onTap: () => context.push('/bantuan'),
                  ),
                  YbListRow(
                    icon: Icons.play_circle_outline,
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
