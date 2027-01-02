import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart' show YbFitLabel;
import '../../../core/widgets/court_scene.dart';
import '../../../core/widgets/date_chip.dart';
import '../../../core/widgets/mascot.dart' show MascotPose;
import '../../../core/widgets/offline.dart';
import '../../../core/widgets/yb_brand.dart'
    show YbCollapsingTitle, YbNightBar, YbSheetHeader;
import '../../../core/widgets/yb_widgets.dart';
import '../../admin/state/admin_providers.dart';
import '../../manage/pages/manage_widgets.dart'
    show
        BottomActionBar,
        YbGlassBottomLayout,
        YbStepNumber,
        openExternal,
        openWhatsApp,
        webUri;
import '../../manage/data/manage_models.dart' show formatLongDate;
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../payment/payment.dart';
import '../../payment/purchase_channel.dart';
import '../../payment/payment_log.dart';
import '../../payment/pending_payments.dart';
import '../data/competition_models.dart';
import '../state/competition_providers.dart';
import '../widgets/competition_board.dart';
import '../widgets/competition_feed.dart';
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

/// Kerangka Info lomba dan Lombaku: kepala biru malam yang ikut tergulir, lalu
/// isinya selebar layar.
class _CompetitionScaffold extends StatelessWidget {
  const _CompetitionScaffold({
    required this.title,
    required this.children,
    this.bar,
    this.fill,
  });

  final String title;
  final List<Widget> children;
  final Widget? bar;

  /// Pengganti [children] yang memenuhi sisa layar, misalnya internet terputus.
  final Widget? fill;

  @override
  Widget build(BuildContext context) {
    final header = YbSheetHeader(child: YbNightBar(title: title));
    return Scaffold(
      body: fill != null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                Expanded(child: fill!),
              ],
            )
          : YbCollapsingTitle(
              title: title,
              back: true,
              child: YbGlassBottomLayout(
                bar: bar,
                // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
                body: Builder(
                  builder: (context) => SingleChildScrollView(
                    padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [header, ...children],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

/// Semua lomba yang tayang, terdekat dulu, ajakan mempromosikan lomba, lalu
/// yang sudah selesai.
class CompetitionListPage extends ConsumerWidget {
  const CompetitionListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(publicCompetitionsProvider);
    final list = async.value ?? const <Competition>[];
    final finished = ref.watch(finishedCompetitionsProvider);
    // Rilis App Store di iOS tidak menyebut harga (lihat purchase_channel.dart).
    final canBuy =
        ref.watch(purchaseChannelProvider(PaymentKind.promosiLomba)) ==
        PurchaseChannel.inApp;
    final promote = YbGroup(
      children: [
        YbListRow(
          icon: Icons.campaign_outlined,
          title: 'Promosikan lombamu',
          subtitle: canBuy
              ? '${formatRupiah(Pricing.competitionPromo)} sekali bayar'
              : 'Tampil di Beranda pemain',
          onTap: () => context.push('/lombaku'),
        ),
      ],
    );
    return _CompetitionScaffold(
      title: 'Info lomba',
      fill: async.isLoading && !async.hasValue
          ? const Center(child: YbLoading())
          : async.hasError && !async.hasValue
          ? YbOffline(onRetry: () => ref.invalidate(competitionsProvider))
          : null,
      children: [
        if (list.isEmpty)
          const YbCourtEmpty(
            title: 'Belum ada lomba',
            message: 'Lomba yang akan datang muncul di sini.',
            pose: MascotPose.jelasin,
          )
        else ...[
          CompetitionLead(competition: list.first),
          const YbNetStrip(),
          for (final c in list.skip(1)) ...[
            CompetitionRow(competition: c),
            Divider(height: 1, indent: 20, endIndent: 20, color: YbColors.line),
          ],
          const SizedBox(height: 16),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              promote,
              if (finished.isNotEmpty) ...[
                const SizedBox(height: 24),
                const YbSectionTitle('Sudah selesai'),
                const SizedBox(height: 12),
                YbGroup(
                  children: [
                    for (final c in finished)
                      FinishedCompetitionRow(competition: c),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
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
    if (c.isFinished(now)) {
      return BottomActionBar(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () {
                final router = GoRouter.of(context);
                router.go('/beranda');
                router.push('/info-lomba');
              },
              child: const _BarLabel('Lihat lomba lain'),
            ),
          ),
        ],
      );
    }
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

    const title = 'Detail lomba';
    Widget header = const YbSheetHeader(child: YbNightBar(title: title));
    Widget? bar;
    Widget? fill;
    Widget body = const SizedBox.shrink();
    var finished = false;
    // Lomba yang belum tayang mungkin boleh dilihat admin, jadi status admin
    // ditunggu dulu sebelum menyatakan lombanya tidak tersedia.
    final checkingAdmin = c != null && !visible && !admin.hasValue;
    if ((async.isLoading && !async.hasValue) || checkingAdmin) {
      fill = const Center(child: YbLoading());
    } else if (async.hasError && !async.hasValue) {
      fill = YbOffline(onRetry: () => ref.invalidate(competitionsProvider));
    } else if (!visible) {
      fill = YbCourtEmpty(
        title: 'Lomba ini tidak tersedia',
        message: 'Mungkin sudah diturunkan atau belum tayang.',
        pose: MascotPose.jelasin,
        actionLabel: 'Lihat lomba lain',
        onAction: () => context.pushReplacement('/info-lomba'),
      );
    } else {
      finished = c.isFinished(now);
      header = CompetitionHeader(competition: c, title: title, tag: heroTag);
      if (!mine) bar = _actions(context, c, now);
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 20),
          Semantics(
            header: true,
            child: Text(c.title, style: YbText.display(size: 26, height: 1.15)),
          ),
          const SizedBox(height: 4),
          Text(
            'oleh ${c.organizer}${c.promoted ? ' · Promosi' : ''}',
            style: YbText.label(),
          ),
          const SizedBox(height: 16),
          if (isAdmin && c.status == CompetitionStatus.menungguTinjauan) ...[
            AdminReviewCard(competition: c),
            const SizedBox(height: 20),
          ] else if (mine && c.status != CompetitionStatus.tayang) ...[
            OrganizerStatusCard(competition: c),
            const SizedBox(height: 20),
          ] else if ((mine || isAdmin) && !finished) ...[
            // Kartu di atas sudah menyebut statusnya; ini untuk lomba yang
            // tidak punya kartu.
            CompetitionStatusTag(competition: c, plain: true),
            const SizedBox(height: 12),
          ],
          CompetitionFacts(competition: c, now: now),
          const SizedBox(height: 14),
          Divider(height: 1, color: YbColors.line),
          const SizedBox(height: 14),
          CompetitionPlace(competition: c, onMap: () => _openMap(context, c)),
          const SizedBox(height: 24),
          CompetitionEvents(c.categories),
          const SizedBox(height: 14),
          Text(
            'Daftar dan bayar langsung ke penyelenggara.',
            style: YbText.label(),
          ),
          if (mine || isAdmin) ...[
            const SizedBox(height: 24),
            DeleteCompetitionRow(competition: c, mine: mine),
          ],
        ],
      );
    }

    if (fill != null) {
      return Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            Expanded(child: fill),
          ],
        ),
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
                  if (finished) const CompetitionFinishedBand(),
                  SafeArea(
                    top: false,
                    bottom: false,
                    minimum: const EdgeInsets.symmetric(horizontal: 20),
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
class PromoPayCard extends ConsumerWidget {
  const PromoPayCard({super.key, required this.competition});

  final Competition competition;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final demo = ref.watch(paymentGatewayProvider).isDemo;
    final waiting = ref
        .watch(pendingPaymentsProvider.notifier)
        .has(PaymentKind.promosiLomba, competition.id);
    ref.watch(pendingPaymentsProvider);
    // Rilis App Store di iOS: status saja, tanpa tombol beli dan tanpa
    // menyebut tempat bayar lain (lihat purchase_channel.dart).
    final canBuy =
        ref.watch(purchaseChannelProvider(PaymentKind.promosiLomba)) ==
        PurchaseChannel.inApp;
    final soft = YbText.body(size: 14, color: YbColors.muted);
    return YbCard(
      highlight: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            canBuy
                ? 'Disetujui, tinggal bayar'
                : 'Disetujui, menunggu pembayaran',
            style: YbText.display(size: 17),
          ),
          const SizedBox(height: 6),
          Text(
            canBuy && waiting
                ? 'Selesaikan pembayaran di halaman Midtrans, lalu tekan '
                      'Cek status.'
                : 'Lombamu tayang setelah pembayaran diterima.',
            style: soft,
          ),
          if (canBuy && demo) ...[
            const SizedBox(height: 6),
            Text('Mode demo: tanpa uang sungguhan.', style: YbText.label()),
          ],
          const SizedBox(height: 14),
          PromoPayButtons(competition: competition),
        ],
      ),
    );
  }
}

/// Tombol bayar promosi, atau cek statusnya selama menunggu Midtrans. Dipakai
/// di detail lomba dan di Lombaku.
class PromoPayButtons extends ConsumerStatefulWidget {
  const PromoPayButtons({
    super.key,
    required this.competition,
    this.quiet = false,
  });

  final Competition competition;

  /// Abu-abu, di layar yang tombol utamanya sudah ada.
  final bool quiet;

  @override
  ConsumerState<PromoPayButtons> createState() => _PromoPayButtonsState();
}

class _PromoPayButtonsState extends ConsumerState<PromoPayButtons> {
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

  Widget _button(String label, VoidCallback onPressed) => widget.quiet
      ? OutlinedButton(onPressed: _busy ? null : onPressed, child: Text(label))
      : FilledButton(onPressed: _busy ? null : onPressed, child: Text(label));

  @override
  Widget build(BuildContext context) {
    ref.watch(pendingPaymentsProvider);
    final waiting = ref
        .read(pendingPaymentsProvider.notifier)
        .has(PaymentKind.promosiLomba, widget.competition.id);
    final canBuy =
        ref.watch(purchaseChannelProvider(PaymentKind.promosiLomba)) ==
        PurchaseChannel.inApp;
    if (!canBuy) return _button('Cek status', _check);
    if (!waiting) {
      return _button('Bayar ${formatRupiah(Pricing.competitionPromo)}', _pay);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _button('Cek status', _check),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _busy ? null : _pay,
          child: const Text('Buka lagi halaman bayar'),
        ),
      ],
    );
  }
}

/// Lomba yang dipromosikan pengguna ini: yang menunggu tindakannya dulu, lalu
/// yang lain, lalu riwayatnya.
class MyCompetitionsPage extends ConsumerWidget {
  const MyCompetitionsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myCompetitionsProvider);
    final list = async.value ?? const <Competition>[];
    final now = ref.watch(nowProvider)();
    bool rejected(Competition c) =>
        c.status == CompetitionStatus.ditolak && !c.isFinished(now);
    final todo = [
      for (final c in list)
        if (rejected(c) || c.isPayable(now)) c,
    ];
    final others = [
      for (final c in list)
        if (!todo.contains(c) && !c.isPast(now)) c,
    ];
    final past = [
      for (final c in list)
        if (!todo.contains(c) && c.isPast(now)) c,
    ];

    List<Widget> section(
      String title,
      List<Competition> list, {
      String? note,
      String? below,
    }) => [
      const SizedBox(height: 18),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: YbSectionTitle(title)),
                if (note != null) Text(note, style: YbText.label()),
              ],
            ),
            if (below != null) Text(below, style: YbText.label()),
            for (final c in list) ...[
              const SizedBox(height: 12),
              _MyCompetitionCard(competition: c, todo: todo.contains(c)),
            ],
          ],
        ),
      ),
    ];

    return _CompetitionScaffold(
      title: 'Lombaku',
      fill: async.isLoading && !async.hasValue
          ? const Center(child: YbLoading())
          : async.hasError && !async.hasValue
          ? YbOffline(onRetry: () => ref.invalidate(competitionsProvider))
          : null,
      bar: BottomActionBar(
        children: [
          Expanded(
            child: FilledButton(
              onPressed: () => context.push('/info-lomba/promosi'),
              child: const _BarLabel('Promosikan lomba'),
            ),
          ),
        ],
      ),
      children: list.isEmpty
          ? const [YbNetStrip(), _PromoGuide()]
          : [
              if (todo.isNotEmpty)
                ...section(
                  'Perlu kamu urus',
                  todo,
                  note: '${todo.length} lomba',
                ),
              if (others.isNotEmpty)
                ...section(todo.isEmpty ? 'Lombamu' : 'Lainnya', others),
              if (past.isNotEmpty)
                ...section(
                  'Riwayat',
                  past,
                  below: 'Terhapus sendiri setelah 30 hari.',
                ),
            ],
    );
  }
}

/// Satu lomba di Lombaku: tanggal, nama, dan statusnya. Yang ditolak langsung
/// memuat alasannya dan tombol memperbaikinya.
class _MyCompetitionCard extends ConsumerWidget {
  const _MyCompetitionCard({required this.competition, required this.todo});

  final Competition competition;

  /// Menunggu tindakan pembuatnya.
  final bool todo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = competition;
    final now = ref.watch(nowProvider)();
    final rejected = c.status == CompetitionStatus.ditolak;
    final (status, tone) = switch (c.status) {
      _ when c.isFinished(now) => ('Selesai', YbTagTone.neutral),
      _ when c.isExpired(now) => ('Lewat batas bayar', YbTagTone.neutral),
      CompetitionStatus.tayang => ('Sedang tayang', YbTagTone.success),
      CompetitionStatus.menungguTinjauan => (
        'Menunggu tinjauan',
        YbTagTone.neutral,
      ),
      CompetitionStatus.ditolak => ('Ditolak', YbTagTone.error),
      CompetitionStatus.menungguBayar => (
        switch (c.payDeadline()) {
          final limit? => 'Disetujui, bayar sampai ${formatLongDate(limit)}',
          null => 'Disetujui, menunggu bayar',
        },
        YbTagTone.warning,
      ),
      CompetitionStatus.dibatalkan => ('Dibatalkan', YbTagTone.neutral),
      CompetitionStatus.diturunkan => ('Diturunkan', YbTagTone.neutral),
    };
    return YbCard(
      highlight: todo && rejected,
      onTap: () => context.push('/info-lomba/${c.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              YbDateChip(c.startDate, night: true, month: true),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.title, style: YbText.display(size: 16.5)),
                    const SizedBox(height: 2),
                    Text(
                      competitionDays(
                        c.startDate,
                        c.endDate,
                        year: true,
                        long: true,
                      ),
                      style: YbText.label(),
                    ),
                    const SizedBox(height: 2),
                    YbStatusText(status, tone: tone),
                  ],
                ),
              ),
            ],
          ),
          if (todo) ...[
            const SizedBox(height: 14),
            if (rejected) ...[
              RejectedReason(c.reviewNote),
              const SizedBox(height: 14),
              FilledButton(
                style: YbButtons.blue,
                onPressed: () => context.push('/info-lomba/${c.id}/ubah'),
                child: const YbFitLabel('Perbaiki dan ajukan lagi'),
              ),
            ] else
              PromoPayButtons(competition: c, quiet: true),
          ],
        ],
      ),
    );
  }
}

/// Lombaku yang masih kosong: ajakan di lapangan, lalu urutan mempromosikan
/// lomba.
class _PromoGuide extends ConsumerWidget {
  const _PromoGuide();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Rilis App Store di iOS tidak menyebut harga (lihat purchase_channel.dart).
    final canBuy =
        ref.watch(purchaseChannelProvider(PaymentKind.promosiLomba)) ==
        PurchaseChannel.inApp;
    final steps = [
      ('Ajukan lombamu', 'Isi datanya. Belum ada biaya.'),
      ('Ditinjau tim YukBadmin', 'Kalau ada yang kurang, kami kabari.'),
      (
        canBuy
            ? 'Bayar ${formatRupiah(Pricing.competitionPromo)}'
            : 'Selesaikan pembayaran',
        'Sekali saja, setelah lombamu disetujui.',
      ),
      ('Tayang', 'Tampil di Beranda sampai lomba selesai.'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        YbCourtScene(
          horizon: 0.2,
          bright: true,
          child: Container(
            constraints: const BoxConstraints(minHeight: 190),
            alignment: Alignment.bottomLeft,
            padding: const EdgeInsets.fromLTRB(20, 64, 20, 20),
            child: Semantics(
              header: true,
              child: Text(
                'Punya lomba?\nKabari pemain',
                style: YbText.display(
                  size: 27,
                  height: 1.12,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
          child: Column(
            children: [
              for (final (i, (name, text)) in steps.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 24, child: YbStepNumber(i + 1)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: YbText.body(
                                size: 15,
                                weight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(text, style: YbText.label()),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
