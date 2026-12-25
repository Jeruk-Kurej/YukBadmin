import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_brand.dart'
    show
        YbCollapsingTitle,
        YbNightBar,
        YbNightHeader,
        YbNightLayout,
        YbSheetHeader;
import '../../../core/widgets/yb_widgets.dart';
import '../../admin/state/admin_providers.dart';
import '../../manage/pages/manage_widgets.dart'
    show
        BottomActionBar,
        YbGlassBottomLayout,
        openExternal,
        openWhatsApp,
        webUri;
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../payment/payment.dart';
import '../../payment/purchase_channel.dart';
import '../../payment/payment_log.dart';
import '../../payment/pending_payments.dart';
import '../data/competition_models.dart';
import '../state/competition_providers.dart';
import '../widgets/competition_board.dart';
import '../widgets/competition_card.dart';
import 'competition_review.dart';
import '../../auth/guest_gate.dart';

/// Tag status lomba untuk pembuat dan admin.
class CompetitionStatusTag extends ConsumerWidget {
  const CompetitionStatusTag({
    super.key,
    required this.competition,
    this.plain = false,
  });

  final Competition competition;

  /// Teks berwarna tanpa pil, untuk baris daftar.
  final bool plain;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider)();
    if (competition.isFinished(now)) {
      return _status('Selesai', tone: YbTagTone.neutral);
    }
    if (competition.isExpired(now)) {
      return _status('Lewat batas bayar', tone: YbTagTone.neutral);
    }
    return switch (competition.status) {
      CompetitionStatus.tayang => _status('Tayang', tone: YbTagTone.success),
      CompetitionStatus.menungguTinjauan => _status(
        'Menunggu tinjauan',
        tone: YbTagTone.pending,
      ),
      CompetitionStatus.ditolak => _status('Ditolak', tone: YbTagTone.warning),
      CompetitionStatus.menungguBayar => _status(
        'Disetujui, menunggu bayar',
        tone: YbTagTone.primarySoft,
      ),
      CompetitionStatus.dibatalkan => _status(
        'Dibatalkan',
        tone: YbTagTone.neutral,
      ),
      CompetitionStatus.diturunkan => _status(
        'Diturunkan',
        tone: YbTagTone.neutral,
      ),
    };
  }

  Widget _status(String text, {required YbTagTone tone}) =>
      plain ? YbStatusText(text, tone: tone) : YbTag(text, tone: tone);
}

/// Semua lomba yang tayang, terdekat dulu, dan ajakan mempromosikan lomba.
class CompetitionListPage extends ConsumerWidget {
  const CompetitionListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(publicCompetitionsProvider);
    final list = async.value ?? const <Competition>[];
    return Scaffold(
      body: YbNightLayout(
        header: const YbNightHeader(
          title: 'Info lomba',
          bottom: Text('Lomba terdekat tampil paling atas.'),
        ),
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
            children: [
              if (async.isLoading && !async.hasValue)
                const YbListSkeleton(itemHeight: 120)
              else if (async.hasError && !async.hasValue)
                YbEmptyState(
                  icon: Icons.cloud_off_outlined,
                  title: 'Info lomba gagal dimuat',
                  message: 'Periksa koneksi internet, lalu coba lagi.',
                  actionLabel: 'Coba lagi',
                  onAction: () => ref.invalidate(competitionsProvider),
                )
              else if (list.isEmpty)
                const YbEmptyState(
                  icon: Icons.emoji_events_outlined,
                  title: 'Belum ada lomba',
                  message: 'Lomba yang akan datang muncul di sini.',
                )
              else
                for (final (i, c) in list.indexed) ...[
                  if (i > 0) const SizedBox(height: 12),
                  CompetitionCard(competition: c),
                ],
              const SizedBox(height: 24),
              YbGroup(
                children: [
                  YbListRow(
                    icon: Icons.campaign_outlined,
                    title: 'Promosikan lombamu',
                    subtitle:
                        'Tampil di Beranda pemain, '
                        '${formatRupiah(Pricing.competitionPromo)} sekali bayar',
                    onTap: () => context.push('/info-lomba/promosi'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Detail lomba. Pembuatnya juga melihat status dan kartu bayar; pemain lain
/// hanya bisa membuka lomba yang tayang.
class CompetitionDetailPage extends ConsumerWidget {
  const CompetitionDetailPage({
    super.key,
    required this.competitionId,
    this.heroTag,
  });

  final String competitionId;

  /// Penanda kartu yang dibuka (lihat [YbShared]).
  final String? heroTag;

  Future<void> _openRegistration(BuildContext context, String url) async {
    if (!await requireLogin(context, 'mendaftar lomba')) return;
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(url), mode: LaunchMode.inAppBrowserView);
    } catch (_) {
      ok = false;
    }
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Situs pendaftaran tidak bisa dibuka.')),
      );
    }
  }

  Future<void> _openMap(BuildContext context, Competition c) async {
    final ok = await openExternal(webUri(c.mapsLink));
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Google Maps tidak bisa dibuka di perangkat ini.'),
        ),
      );
    }
  }

  Future<void> _contact(BuildContext context, Competition c) async {
    if (!await requireLogin(context, 'bertanya tentang lomba')) return;
    final ok = await openWhatsApp(
      c.contactWhatsapp,
      'Halo, saya lihat "${c.title}" di YukBadmin. '
      'Saya mau tanya soal pendaftarannya.',
    );
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('WhatsApp tidak bisa dibuka di perangkat ini.'),
        ),
      );
    }
  }

  /// Tombol di bawah layar. Pendaftaran lewat situs didahulukan selama masih
  /// buka; selain itu tinggal menghubungi penyelenggara.
  Widget _actions(BuildContext context, Competition c, DateTime now) {
    final url = c.registrationUrl;
    if (url != null && c.registrationOpen(now)) {
      return BottomActionBar(
        children: [
          Expanded(
            flex: 2,
            child: OutlinedButton(
              onPressed: () => _contact(context, c),
              child: const _BarLabel('Tanya'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: FilledButton(
              onPressed: () => _openRegistration(context, url),
              child: const _BarLabel('Daftar di situs'),
            ),
          ),
        ],
      );
    }
    return BottomActionBar(
      children: [
        Expanded(
          child: c.status == CompetitionStatus.tayang
              ? FilledButton.icon(
                  onPressed: () => _contact(context, c),
                  icon: const Icon(Icons.chat_bubble_outline_rounded),
                  label: const _BarLabel('Hubungi penyelenggara'),
                )
              // Belum tayang: yang utama tinjauannya, bukan tombol ini.
              : OutlinedButton.icon(
                  onPressed: () => _contact(context, c),
                  icon: const Icon(Icons.chat_bubble_outline_rounded),
                  label: const _BarLabel('Hubungi penyelenggara'),
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(competitionByIdProvider(competitionId));
    final c = async.value;
    final now = ref.watch(nowProvider)();
    final me = ref.watch(myUserKeyProvider);
    final admin = ref.watch(isAdminProvider);
    final isAdmin = admin.value ?? false;
    final mine = c != null && me != null && c.createdBy == me;
    final visible =
        c != null && (c.status == CompetitionStatus.tayang || mine || isAdmin);

    const title = 'Info lomba';
    Widget header = const YbSheetHeader(child: YbNightBar(title: title));
    Widget? bar;
    final Widget body;
    // Lomba yang belum tayang mungkin boleh dilihat admin, jadi status admin
    // ditunggu dulu sebelum menyatakan lombanya tidak tersedia.
    final checkingAdmin = c != null && !visible && !admin.hasValue;
    if ((async.isLoading && !async.hasValue) || checkingAdmin) {
      body = const Center(child: YbLoading());
    } else if (async.hasError && !async.hasValue) {
      body = YbEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Lomba gagal dimuat',
        message: 'Periksa koneksi internet, lalu coba lagi.',
        actionLabel: 'Coba lagi',
        onAction: () => ref.invalidate(competitionsProvider),
      );
    } else if (!visible) {
      body = const YbEmptyState(
        icon: Icons.emoji_events_outlined,
        title: 'Lomba ini tidak tersedia',
        message:
            'Mungkin sudah diturunkan atau belum tayang. Lihat lomba lain.',
      );
    } else {
      header = CompetitionHeader(
        competition: c,
        now: now,
        title: title,
        tag: heroTag,
      );
      if (!c.isFinished(now) && !mine) bar = _actions(context, c, now);
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isAdmin && c.status == CompetitionStatus.menungguTinjauan) ...[
            AdminReviewCard(competition: c),
            const SizedBox(height: 20),
          ] else if (mine && c.status != CompetitionStatus.tayang) ...[
            OrganizerStatusCard(competition: c),
            const SizedBox(height: 20),
          ] else if (mine || isAdmin) ...[
            // Kartu di atas sudah menyebut statusnya; tag ini untuk lomba yang
            // tidak punya kartu.
            Align(
              alignment: Alignment.centerLeft,
              child: CompetitionStatusTag(competition: c),
            ),
            const SizedBox(height: 12),
          ],
          CompetitionEntryCard(
            competition: c,
            now: now,
            onMap: () => _openMap(context, c),
          ),
          const SizedBox(height: 28),
          CompetitionEvents(c.categories),
          const SizedBox(height: 20),
          Text(
            'Info ini dari penyelenggara. YukBadmin tidak menerima '
            'pendaftaran atau biaya lomba.',
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
          if (mine || isAdmin) ...[
            const SizedBox(height: 24),
            DeleteCompetitionRow(competition: c, mine: mine),
          ],
        ],
      );
    }

    return Scaffold(
      body: YbCollapsingTitle(
        title: title,
        back: true,
        child: YbGlassBottomLayout(
          bar: bar,
          // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
          body: Builder(
            // Bukan ListView: kepala yang tergulir dibuang olehnya, lalu pembaca
            // layar galat saat isinya berubah di belakang formulir.
            builder: (context) => SingleChildScrollView(
              padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  SafeArea(
                    top: false,
                    bottom: false,
                    minimum: const EdgeInsets.symmetric(horizontal: 16),
                    child: body,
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

/// Tulisan tombol bilah bawah: tetap satu baris di layar sempit berhuruf
/// besar.
class _BarLabel extends StatelessWidget {
  const _BarLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(text, softWrap: false));
}

/// Kartu bayar promosi untuk pembuat lomba yang belum membayar.
class PromoPayCard extends ConsumerStatefulWidget {
  const PromoPayCard({super.key, required this.competition});

  final Competition competition;

  @override
  ConsumerState<PromoPayCard> createState() => _PromoPayCardState();
}

class _PromoPayCardState extends ConsumerState<PromoPayCard> {
  bool _busy = false;

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pay() async {
    setState(() => _busy = true);
    final id = widget.competition.id;
    final outcome = await ref
        .read(paymentGatewayProvider)
        .start(PaymentKind.promosiLomba, id);
    if (!mounted) return;
    switch (outcome) {
      case PaymentPaid():
        await ref.read(competitionsProvider.notifier).confirmPaid(id);
        _say('Pembayaran diterima. Lombamu sudah tayang.');
      case PaymentPending():
        ref
            .read(pendingPaymentsProvider.notifier)
            .start(PaymentKind.promosiLomba, id);
      case PaymentFailed(:final message):
        _say(message);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _check() async {
    setState(() => _busy = true);
    try {
      await ref
          .read(paymentGatewayProvider)
          .check(PaymentKind.promosiLomba, widget.competition.id);
      await ref.read(competitionsProvider.notifier).reload();
      ref.invalidate(paymentLogProvider);
      final c = ref.read(competitionByIdProvider(widget.competition.id)).value;
      if (c?.status == CompetitionStatus.tayang) {
        ref
            .read(pendingPaymentsProvider.notifier)
            .done(PaymentKind.promosiLomba, widget.competition.id);
        _say('Pembayaran diterima. Lombamu sudah tayang.');
      } else {
        _say(
          'Pembayaran belum kami terima. Selesaikan di halaman Midtrans, '
          'lalu cek lagi.',
        );
      }
    } on Exception {
      _say('Status gagal dicek. Periksa koneksi, lalu coba lagi.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final demo = ref.watch(paymentGatewayProvider).isDemo;
    ref.watch(pendingPaymentsProvider);
    final waiting = ref
        .read(pendingPaymentsProvider.notifier)
        .has(PaymentKind.promosiLomba, widget.competition.id);
    final price = formatRupiah(Pricing.competitionPromo);
    // Rilis App Store di iOS: status saja, tanpa tombol beli dan tanpa
    // menyebut tempat bayar lain (lihat purchase_channel.dart).
    final canBuy =
        ref.watch(purchaseChannelProvider(PaymentKind.promosiLomba)) ==
        PurchaseChannel.inApp;
    if (!canBuy) {
      return YbCard(
        highlight: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Disetujui, menunggu pembayaran',
              style: YbText.display(size: 17),
            ),
            const SizedBox(height: 6),
            Text(
              'Lombamu tampil di Info lomba dan Beranda pemain setelah '
              'pembayaran diterima.',
              style: YbText.body(size: 14, color: YbColors.muted),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _busy ? null : _check,
              child: const Text('Cek status'),
            ),
          ],
        ),
      );
    }
    return YbCard(
      highlight: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Disetujui, tinggal bayar', style: YbText.display(size: 17)),
          const SizedBox(height: 6),
          Text(
            waiting
                ? 'Selesaikan pembayaran di halaman Midtrans, lalu tekan '
                      'Cek status.'
                : 'Lombamu tampil di Info lomba dan Beranda pemain setelah '
                      'biaya promosi $price diterima.',
            style: YbText.body(size: 14, color: YbColors.muted),
          ),
          if (demo) ...[
            const SizedBox(height: 6),
            Text(
              'Mode demo: pembayaran disimulasikan, tanpa uang sungguhan.',
              style: YbText.body(size: 12, color: YbColors.muted),
            ),
          ],
          const SizedBox(height: 14),
          if (waiting) ...[
            FilledButton(
              onPressed: _busy ? null : _check,
              child: const Text('Cek status'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _busy ? null : _pay,
              child: const Text('Buka lagi halaman bayar'),
            ),
          ] else
            FilledButton(
              onPressed: _busy ? null : _pay,
              child: Text('Bayar $price'),
            ),
        ],
      ),
    );
  }
}

/// Lomba yang pernah dipromosikan pengguna ini.
class MyCompetitionsPage extends ConsumerWidget {
  const MyCompetitionsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myCompetitionsProvider);
    final list = async.value ?? const <Competition>[];
    final now = ref.watch(nowProvider)();
    final running = [
      for (final c in list)
        if (!c.isPast(now)) c,
    ];
    final past = [
      for (final c in list)
        if (c.isPast(now)) c,
    ];
    Widget rows(List<Competition> list) => YbGroup(
      children: [
        for (final c in list)
          YbListRow(
            leading: FlipDigits(
              '${c.startDate.day}',
              width: 46,
              caption: monthAbbr(c.startDate),
            ),
            title: c.title,
            subtitle: competitionDateRange(c.startDate, c.endDate),
            footer: _PromoStatus(c),
            chevron: true,
            onTap: () => context.push('/info-lomba/${c.id}'),
          ),
      ],
    );
    return Scaffold(
      body: YbNightLayout(
        header: const YbNightHeader(
          title: 'Lombaku',
          bottom: Text('Lomba yang kamu promosikan dan statusnya.'),
        ),
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
            children: [
              if (async.isLoading && !async.hasValue)
                const YbListSkeleton(itemHeight: 120)
              else if (async.hasError && !async.hasValue)
                YbEmptyState(
                  icon: Icons.cloud_off_outlined,
                  title: 'Lombaku gagal dimuat',
                  message: 'Periksa koneksi internet, lalu coba lagi.',
                  actionLabel: 'Coba lagi',
                  onAction: () => ref.invalidate(competitionsProvider),
                )
              else if (list.isEmpty)
                const _PromoGuide()
              else ...[
                if (running.isNotEmpty) ...[
                  rows(running),
                  const SizedBox(height: 16),
                ],
                OutlinedButton.icon(
                  onPressed: () => context.push('/info-lomba/promosi'),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Promosikan lomba lain'),
                ),
                if (past.isNotEmpty) ...[
                  const SizedBox(height: 28),
                  const YbSectionTitle('Riwayat'),
                  const SizedBox(height: 4),
                  Text(
                    'Terhapus sendiri setelah 30 hari.',
                    style: YbText.body(size: 14, color: YbColors.muted),
                  ),
                  const SizedBox(height: 12),
                  rows(past),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Status satu lomba di Lombaku: tahapnya sebagai ruas, lalu tulisannya.
class _PromoStatus extends ConsumerWidget {
  const _PromoStatus(this.competition);

  final Competition competition;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider)();
    final step = competition.isFinished(now)
        ? null
        : promoStep(competition, now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (step != null) ...[
          const SizedBox(height: 4),
          PromoTrack(step: step),
          const SizedBox(height: 6),
        ],
        CompetitionStatusTag(competition: competition, plain: true),
      ],
    );
  }
}

/// Lombaku yang masih kosong: urutan mempromosikan lomba, lalu tombolnya.
class _PromoGuide extends ConsumerWidget {
  const _PromoGuide();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Rilis App Store di iOS tidak menyebut harga (lihat purchase_channel.dart).
    final canBuy =
        ref.watch(purchaseChannelProvider(PaymentKind.promosiLomba)) ==
        PurchaseChannel.inApp;
    final steps = [
      (
        'Ajukan lombamu',
        'Isi tanggal, tempat, kategori, dan poster. Belum ada biaya.',
      ),
      ('Ditinjau tim YukBadmin', 'Kalau ada yang kurang, alasannya ditulis.'),
      (
        canBuy
            ? 'Bayar ${formatRupiah(Pricing.competitionPromo)}'
            : 'Selesaikan pembayaran',
        'Sekali saja, setelah lombamu disetujui.',
      ),
      ('Tayang', 'Muncul di Beranda pemain dan Info lomba sampai selesai.'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Belum ada lomba yang kamu promosikan',
            style: YbText.display(size: 22),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Begini urutannya kalau kamu mau mulai:',
          style: YbText.body(color: YbColors.muted),
        ),
        const SizedBox(height: 20),
        for (final (i, (name, text)) in steps.indexed)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 32,
                  child: Column(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: YbColors.night,
                          shape: BoxShape.circle,
                          border: Border.all(color: YbDepth.popEdge),
                        ),
                        child: Text(
                          '${i + 1}',
                          textScaler: TextScaler.noScaling,
                          style: YbText.score(size: 18, color: YbColors.accent),
                        ),
                      ),
                      if (i < steps.length - 1)
                        Expanded(
                          child: Container(width: 2, color: YbColors.line),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: 4,
                      bottom: i < steps.length - 1 ? 20 : 0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: YbText.body(size: 16, weight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          text,
                          style: YbText.body(size: 14, color: YbColors.muted),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 28),
        FilledButton(
          onPressed: () => context.push('/info-lomba/promosi'),
          child: const Text('Promosikan lomba'),
        ),
      ],
    );
  }
}
