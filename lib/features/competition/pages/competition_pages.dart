import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_brand.dart'
    show YbCollapsingTitle, YbNightHeader, YbNightLayout;
import '../../../core/widgets/yb_widgets.dart';
import '../../admin/state/admin_providers.dart';
import '../../manage/pages/manage_widgets.dart'
    show PageHeader, openExternal, openWhatsApp, webUri;
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../payment/payment.dart';
import '../../payment/purchase_channel.dart';
import '../../payment/payment_log.dart';
import '../data/competition_models.dart';
import '../state/competition_providers.dart';
import '../widgets/competition_card.dart';
import '../../../core/widgets/photo.dart' show YbPhoto, showPhotoViewer;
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
          bottom: Text('Lomba badminton terdekat, urut dari yang paling dulu.'),
        ),
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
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
  const CompetitionDetailPage({super.key, required this.competitionId});

  final String competitionId;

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

    Widget body;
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
      final open = c.registrationOpen(now);
      final finished = c.isFinished(now);
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CompetitionDateBox(date: c.startDate),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (c.promoted)
                      Text(
                        'Promosi',
                        style: YbText.body(
                          size: 12,
                          weight: FontWeight.w600,
                          color: YbColors.muted,
                        ),
                      ),
                    Semantics(
                      header: true,
                      child: Text(c.title, style: YbText.hero(size: 26)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'oleh ${c.organizer}',
                      style: YbText.body(size: 14, color: YbColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (mine || isAdmin) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: CompetitionStatusTag(competition: c),
            ),
          ],
          if (isAdmin && c.status == CompetitionStatus.menungguTinjauan) ...[
            const SizedBox(height: 16),
            AdminReviewCard(competition: c),
          ] else if (mine && c.status != CompetitionStatus.tayang) ...[
            const SizedBox(height: 16),
            OrganizerStatusCard(competition: c),
          ],
          if (c.posterPath != null) ...[
            const SizedBox(height: 16),
            // Tekan poster untuk melihat utuh dan memperbesarnya.
            Semantics(
              button: true,
              label: 'Perbesar poster',
              excludeSemantics: true,
              onTap: () => showPhotoViewer(context, [c.posterPath!]),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(YbRadius.lg),
                child: AspectRatio(
                  aspectRatio: 3 / 4,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      YbPhoto(
                        path: c.posterPath,
                        fit: BoxFit.cover,
                        alignment: Alignment.topCenter,
                        fallback: ColoredBox(color: YbColors.line),
                      ),
                      Positioned(
                        right: 10,
                        bottom: 10,
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: YbColors.night.withValues(alpha: 0.6),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.zoom_out_map_rounded,
                            size: 20,
                            color: YbColors.onNight,
                          ),
                        ),
                      ),
                      Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          key: const Key('poster-lomba'),
                          onTap: () =>
                              showPhotoViewer(context, [c.posterPath!]),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          YbGroup(
            children: [
              YbListRow(
                icon: Icons.event_outlined,
                title: competitionDateRange(c.startDate, c.endDate),
                subtitle: finished ? 'Lomba sudah selesai' : 'Tanggal lomba',
              ),
              YbListRow(
                icon: Icons.place_outlined,
                title: c.venue,
                subtitle: '${c.city} · Buka di Google Maps',
                onTap: () => _openMap(context, c),
              ),
              YbListRow(
                icon: Icons.how_to_reg_outlined,
                title: open
                    ? 'Daftar sampai ${shortDate(c.registrationDeadline)}'
                    : 'Pendaftaran ditutup',
                subtitle: 'Batas pendaftaran',
              ),
              YbListRow(
                icon: Icons.payments_outlined,
                title: c.entryFee == 0 ? 'Gratis' : formatRupiah(c.entryFee),
                subtitle: 'Biaya pendaftaran',
              ),
              YbListRow(
                icon: Icons.emoji_events_outlined,
                title: 'Kategori',
                subtitle: c.categories,
              ),
            ],
          ),
          if (!finished) ...[
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => _contact(context, c),
              icon: const Icon(Icons.chat_outlined),
              label: const Text('Hubungi penyelenggara'),
            ),
            if (c.registrationUrl != null && open) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => _openRegistration(context, c.registrationUrl!),
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('Daftar di situs penyelenggara'),
              ),
            ],
          ],
          const SizedBox(height: 16),
          Text(
            'Info ini dari penyelenggara. YukBadmin tidak menerima '
            'pendaftaran atau biaya lomba.',
            style: YbText.body(size: 12, color: YbColors.muted),
          ),
        ],
      );
    }

    return Scaffold(
      body: YbCollapsingTitle(
        title: 'Info lomba',
        back: true,
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              const PageHeader(title: 'Info lomba'),
              const SizedBox(height: 16),
              body,
            ],
          ),
        ),
      ),
    );
  }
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

  /// Halaman Midtrans sudah dibuka; menunggu notifikasi server.
  bool _waiting = false;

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
        setState(() => _waiting = true);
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
            _waiting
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
          if (_waiting) ...[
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
    return Scaffold(
      body: YbNightLayout(
        header: const YbNightHeader(
          title: 'Lombaku',
          bottom: Text('Lomba yang kamu promosikan dan statusnya.'),
        ),
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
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
                YbEmptyState(
                  icon: Icons.campaign_outlined,
                  title: 'Belum ada lomba yang kamu promosikan',
                  message:
                      'Isi detail lombamu, bayar sekali, lalu lomba tampil di '
                      'Beranda pemain.',
                  actionLabel: 'Promosikan lomba',
                  onAction: () => context.push('/info-lomba/promosi'),
                )
              else ...[
                YbGroup(
                  children: [
                    for (final c in list)
                      YbListRow(
                        icon: Icons.emoji_events_outlined,
                        title: c.title,
                        subtitle: competitionDateRange(c.startDate, c.endDate),
                        footer: CompetitionStatusTag(
                          competition: c,
                          plain: true,
                        ),
                        chevron: true,
                        onTap: () => context.push('/info-lomba/${c.id}'),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () => context.push('/info-lomba/promosi'),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Promosikan lomba lain'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
