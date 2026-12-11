import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../app/theme_mode.dart';
import '../../app/tours.dart';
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
import '../shop/pages/shop_plan_page.dart' show ShopPlanRow;
import '../manage/data/manage_models.dart' show DuesSystemLabel;
import '../manage/pages/manage_widgets.dart'
    show confirmDestructive, confirmProceed;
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

    final days = prefs.weekdays.toList()..sort();
    final dayText = days.isEmpty
        ? 'hari belum dipilih'
        : days.map((d) => dayShort[d]).join(', ');
    final levelText = 'Level ${prefs.playLevel.label}';

    final modeLine = switch (mode) {
      AccountMode.player => 'Mode pemain · $levelText',
      AccountMode.manager => 'Mode pengurus · ${manage.pb?.name ?? '-'}',
      AccountMode.shop => 'Mode toko · ${shop.shop?.name ?? '-'}',
      AccountMode.admin => 'Mode admin · YukBadmin',
    };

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

    Widget role({
      Key? key,
      required AccountMode target,
      required String title,
      required String subtitle,
      required bool registered,
      required String registerLabel,
    }) {
      final active = target == mode;
      return YbListRow(
        key: key,
        title: title,
        subtitle: subtitle,
        trailing: SizedBox(
          width: 104,
          // Mode aktif: label limau dengan centang. Mode lain: tombol putih
          // bertepi tegas, senada dengan kartu di sekitarnya.
          child: active
              ? Container(
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: YbColors.accentSoft,
                    borderRadius: BorderRadius.circular(YbRadius.pill),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  // Mengecil sendiri di layar sempit dengan teks besar.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_rounded,
                          size: 18,
                          color: YbColors.ink,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Aktif',
                          style: YbText.body(size: 14, weight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                )
              : DecoratedBox(
                  decoration: YbDepth.pop(
                    YbColors.surface,
                    radius: YbRadius.pill,
                    offset: Offset.zero,
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () => switchTo(target),
                      child: Container(
                        height: 40,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          registered ? 'Beralih' : registerLabel,
                          style: YbText.body(size: 14, weight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      );
    }

    // Semua mode ada di satu daftar pilihan (bottom sheet), jadi Admin
    // dengan empat mode tetap muat di layar kecil.
    final modeOptions = <_ModeOption>[
      (
        mode: AccountMode.player,
        title: 'Pemain',
        subtitle: 'Cari dan simpan PB',
        icon: Icons.sports_tennis_outlined,
      ),
      (
        mode: AccountMode.manager,
        title: 'Pengurus PB',
        subtitle: manage.hasPb
            ? manage.pb?.name ?? 'Kelola PB-mu'
            : 'Belum ada PB · daftarkan dulu',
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
    final (panelLabel, panelValue) = switch (mode) {
      AccountMode.player => ('Level pemain', prefs.playLevel.label),
      AccountMode.manager => ('PB-mu', manage.pb?.name ?? '-'),
      AccountMode.shop => ('Tokomu', shop.shop?.name ?? '-'),
      AccountMode.admin => ('Peran', 'Admin'),
    };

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
              slashes: false,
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
                    children: [
                      _AvatarButton(initials: user?.initials ?? '?'),
                      const SizedBox(width: 14),
                      Expanded(
                        child: _NameBlock(
                          name: user?.name ?? '-',
                          email: user?.email ?? '-',
                          modeLine: modeLine,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _ModePanel(
                    label: panelLabel,
                    value: panelValue,
                    onGuide: mode == AccountMode.player
                        ? () => showLevelGuide(context)
                        : null,
                    options: modeOptions,
                    selected: mode,
                    onSelect: (m) async {
                      if (m == mode) return;
                      // Belum punya PB: tanya dulu, jangan langsung membuka
                      // formulir pendaftaran.
                      if (m == AccountMode.manager && !manage.hasPb) {
                        final ok = await confirmProceed(
                          context,
                          title: 'Belum punya PB',
                          message: 'Mode pengurus butuh PB yang terdaftar. Daftarkan PB-mu sekarang? Prosesnya tiga langkah.',
                          confirmLabel: 'Daftarkan',
                        );
                        if (!ok || !context.mounted) return;
                      }
                      switchTo(m);
                    },
                  ),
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
                            subtitle: '$levelText · ${prefs.area} · $dayText',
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
                            key: TourKeys.profileManagers,
                            icon: Icons.storefront_outlined,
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
                      const SizedBox(height: 24),
                      YbSectionTitle('Admin YukBadmin'),
                      const SizedBox(height: 10),
                      YbGroup(
                        look: YbCardLook.edged,
                        children: [
                          YbListRow(
                            icon: Icons.receipt_long_outlined,
                            title: 'Riwayat pembayaran',
                            subtitle: 'Promosi lomba dan langganan toko',
                            onTap: () => context.push('/admin/pembayaran'),
                          ),
                          YbListRow(
                            icon: Icons.article_outlined,
                            title: 'Konten',
                            subtitle: 'Tips dan edukasi di Beranda',
                            onTap: () => context.go('/admin/konten'),
                          ),
                          YbListRow(
                            icon: Icons.emoji_events_outlined,
                            title: 'Lomba',
                            subtitle:
                                'Info lomba yang tayang dan menunggu bayar',
                            onTap: () => context.go('/admin/lomba'),
                          ),
                          YbListRow(
                            icon: Icons.storefront_outlined,
                            title: 'Toko',
                            subtitle: 'Langganan toko partner',
                            onTap: () => context.go('/admin/toko'),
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
                  const SizedBox(height: 24),
                  YbSectionTitle('Peran lain'),
                  const SizedBox(height: 10),
                  YbGroup(
                    look: YbCardLook.edged,
                    children: [
                      role(
                        target: AccountMode.player,
                        title: 'Pemain',
                        subtitle: 'Cari dan simpan PB',
                        registered: true,
                        registerLabel: 'Beralih',
                      ),
                      role(
                        key: TourKeys.accountManagerRole,
                        target: AccountMode.manager,
                        title: 'Pengurus PB',
                        subtitle: 'Kelola PB-mu',
                        registered: manage.hasPb,
                        registerLabel: 'Daftarkan',
                      ),
                      // Toko partner hanya untuk toko yang diundang tim, jadi
                      // peran ini baru muncul setelah toko terdaftar.
                      if (shop.hasShop)
                        role(
                          target: AccountMode.shop,
                          title: 'Toko partner',
                          subtitle: 'Tampilkan produk tokomu',
                          registered: true,
                          registerLabel: 'Beralih',
                        ),
                      // Hanya untuk akun yang ditandai admin.
                      if (isAdmin)
                        role(
                          target: AccountMode.admin,
                          title: 'Admin',
                          subtitle: 'Kelola konten, lomba, dan toko',
                          registered: true,
                          registerLabel: 'Beralih',
                        ),
                    ],
                  ),
                  if (!shop.hasShop) ...[
                    const SizedBox(height: 10),
                    const _ShopInvite(),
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
                    options: const [
                      (ThemeMode.system, 'Sistem', Icons.phone_iphone),
                      (ThemeMode.light, 'Terang', Icons.light_mode_outlined),
                      (ThemeMode.dark, 'Gelap', Icons.dark_mode_outlined),
                    ],
                    selected: themeMode,
                    onChanged: (m) =>
                        ref.read(themeModeProvider.notifier).set(m),
                  ),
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

/// Kartu di kepala Akun: identitas mode sekarang (level, PB, toko) dan
/// tombol mode berbentuk dropdown. Mode jarang diganti, jadi cukup satu
/// tombol yang membuka daftar, bukan tab yang makan tempat.
/// Nama, email, dan mode di kepala Akun. Tombol pensil mengubah nama di
/// tempat: nama berganti jadi kolom isian dengan tombol Batal dan Simpan.
class _NameBlock extends ConsumerStatefulWidget {
  const _NameBlock({
    required this.name,
    required this.email,
    required this.modeLine,
  });

  final String name;
  final String email;
  final String modeLine;

  @override
  ConsumerState<_NameBlock> createState() => _NameBlockState();
}

class _NameBlockState extends ConsumerState<_NameBlock> {
  final _form = GlobalKey<FormState>();
  final _controller = TextEditingController();
  var _editing = false;
  var _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _start() => setState(() {
    _controller.text = widget.name;
    _editing = true;
  });

  void _cancel() => setState(() => _editing = false);

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final name = _controller.text.trim();
    if (name == widget.name) return _cancel();
    setState(() => _saving = true);
    try {
      await ref.read(authServiceProvider).updateName(name);
      if (mounted) setState(() => _editing = _saving = false);
    } on Object {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Nama gagal disimpan. Periksa koneksi, lalu coba lagi.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final soft = YbColors.onNight.withValues(alpha: 0.75);
    final details = [
      Text(widget.email, style: YbText.body(size: 14, color: soft)),
      Text(
        widget.modeLine,
        style: YbText.body(size: 12, weight: FontWeight.w600, color: soft),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ];
    if (!_editing) {
      return Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.name,
                  style: YbText.display(size: 21, color: YbColors.onNight),
                ),
                ...details,
              ],
            ),
          ),
          YbNightIconButton(
            icon: Icons.edit_outlined,
            tooltip: 'Ubah nama',
            onPressed: _start,
          ),
        ],
      );
    }
    // Mode ubah gaya iOS: kolom isian, lalu aksi teks "Batal" dan "Simpan"
    // (aksi utama ditebalkan), bukan ikon yang mudah disalahartikan.
    final onNightButton = TextButton.styleFrom(
      foregroundColor: YbColors.onNight,
      minimumSize: const Size(44, 44),
      textStyle: YbText.body(size: 16),
    );
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextFormField(
            controller: _controller,
            autofocus: true,
            enabled: !_saving,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            textInputAction: TextInputAction.done,
            maxLength: 80,
            style: YbText.body(size: 16),
            decoration: InputDecoration(
              hintText: 'Namamu',
              counterText: '',
              isDense: true,
              // Pesan galat di atas latar biru malam harus terbaca.
              errorStyle: YbText.body(
                size: 13,
                weight: FontWeight.w600,
                color: YbColors.onNight,
              ),
            ),
            validator: (v) => nameError(v ?? ''),
            onFieldSubmitted: (_) => _save(),
          ),
          // Di layar sempit dengan teks besar, tombol bertumpuk ke bawah.
          OverflowBar(
            alignment: MainAxisAlignment.end,
            overflowAlignment: OverflowBarAlignment.end,
            spacing: 4,
            children: [
              TextButton(
                style: onNightButton,
                onPressed: _saving ? null : _cancel,
                child: const Text('Batal'),
              ),
              TextButton(
                style: onNightButton.copyWith(
                  textStyle: WidgetStatePropertyAll(
                    YbText.body(size: 16, weight: FontWeight.w700),
                  ),
                ),
                onPressed: _saving ? null : _save,
                child: const Text('Simpan'),
              ),
            ],
          ),
          ...details,
        ],
      ),
    );
  }
}

class _ModePanel extends StatelessWidget {
  const _ModePanel({
    required this.label,
    required this.value,
    required this.onGuide,
    required this.options,
    required this.selected,
    required this.onSelect,
  });

  final String label;
  final String value;
  final VoidCallback? onGuide;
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
    final faint = YbColors.onNight.withValues(alpha: 0.8);
    final current = options.where((o) => o.mode == selected).firstOrNull;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      decoration: BoxDecoration(
        color: YbBrand.nightGlow.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(YbRadius.lg),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: YbText.body(size: 12, color: faint)),
                Text(
                  value,
                  style: YbText.hero(size: 24, color: YbColors.onNight),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (onGuide != null)
                  InkWell(
                    onTap: onGuide,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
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
              ],
            ),
          ),
          const SizedBox(width: 12),
          MenuAnchor(
            alignmentOffset: const Offset(0, 6),
            style: ybPullDownMenuStyle(),
            menuChildren: _menuItems(),
            builder: (context, menu, _) => Semantics(
              button: true,
              label: 'Ganti mode, sekarang ${current?.title ?? '-'}',
              excludeSemantics: true,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: YbColors.onNight,
                  // Tema bawaan memberi latar putih; di panel biru malam
                  // tombol ini kapsul kaca supaya teks putihnya terbaca.
                  backgroundColor: Colors.white.withValues(alpha: 0.1),
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.3)),
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.fromLTRB(14, 0, 8, 0),
                ),
                onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(current?.icon ?? Icons.swap_horiz, size: 18),
                    const SizedBox(width: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 110),
                      child: Text(
                        current?.title ?? 'Mode',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: YbText.body(
                          size: 14,
                          weight: FontWeight.w600,
                          color: YbColors.onNight,
                        ),
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down_rounded, size: 22),
                  ],
                ),
              ),
            ),
          ),
        ],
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

/// Ajakan kerja sama toko: satu-satunya kartu stiker limau di Akun, dengan
/// cap ikon miring dan panah bulat supaya jelas bisa ditekan.
class _ShopInvite extends StatelessWidget {
  const _ShopInvite();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Punya toko perlengkapan? Ajukan kerja sama',
      excludeSemantics: true,
      child: Container(
        margin: const EdgeInsets.only(right: 3, bottom: 5),
        decoration: YbDepth.pop(YbColors.accent),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned.fill(
              child: YbNetPattern(
                color: YbColors.onAccent.withValues(alpha: 0.07),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: () => context.push('/daftar-toko'),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: YbDepth.pop(
                          YbColors.surface,
                          radius: YbRadius.md,
                          offset: Offset.zero,
                        ),
                        child: Icon(
                          Icons.storefront_outlined,
                          color: YbColors.ink,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Punya toko perlengkapan?',
                              style: YbText.display(
                                size: 16,
                                color: YbColors.onAccent,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Tampilkan produkmu di YukBadmin',
                              style: YbText.body(
                                size: 13,
                                color: YbColors.onAccent.withValues(alpha: 0.8),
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
                          color: YbColors.onAccent,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.arrow_forward_rounded,
                          size: 18,
                          color: YbColors.accent,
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
