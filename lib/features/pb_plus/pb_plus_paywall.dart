import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/mascot.dart';
import '../../core/widgets/paywall.dart';
import '../../core/widgets/yb_widgets.dart';
import 'pb_plus_models.dart';

/// Adegan paywall PB Plus. Urutannya dipakai untuk membuka adegan yang sesuai
/// dengan fitur yang ditekan.
enum PlusScene { kas, kehadiran, member }

/// Layar penuh penawaran PB Plus untuk PB Gratis.
class PlusPaywall extends StatelessWidget {
  const PlusPaywall({super.key, required this.scene, required this.status});

  final PlusScene scene;
  final PbPlusStatus? status;

  @override
  Widget build(BuildContext context) {
    final config = status?.config;
    final limit = config?.memberLimit ?? 35;
    final managers = config?.managersPlus;
    return YbPaywall(
      badge: 'PB Plus',
      freeLabel: 'PB Gratis',
      paidLabel: 'PB Plus',
      initialScene: scene.index,
      ctaLabel: 'Coba PB Plus',
      note: config == null
          ? null
          : 'Mulai ${formatRupiah(config.priceMonth)} per bulan',
      onCta: () => context.push('/kelola/paket'),
      onClose: () => context.pop(),
      scenes: [
        PaywallScene(
          headline: 'Iuran beres tanpa hitung manual',
          caption:
              'Uang masuk dan siapa yang belum bayar langsung terhitung tiap '
              'bulan, tinggal disalin ke Sheets.',
          demo: (paid, t) => _CashDemo(paid: paid, t: t),
        ),
        PaywallScene(
          headline: 'Tahu siapa yang mulai jarang datang',
          caption:
              'Kehadiran 90 hari tiap member direkap otomatis, jadi kamu bisa '
              'menyapa sebelum mereka berhenti.',
          pose: MascotPose.jelasin,
          demo: (paid, t) => _AttendanceDemo(paid: paid, t: t),
        ),
        PaywallScene(
          headline: 'PB makin ramai, tanpa batas member',
          caption: managers == null
              ? 'Member aktif tidak dibatasi lagi.'
              : 'Member aktif tidak dibatasi, dan sampai $managers pengurus '
                    'bisa mengurus bareng.',
          pose: MascotPose.ajak,
          demo: (paid, t) => _MemberDemo(paid: paid, t: t, limit: limit),
        ),
      ],
    );
  }
}

class _CashDemo extends StatelessWidget {
  const _CashDemo({required this.paid, required this.t});

  final bool paid;
  final double t;

  static const _names = ['Andi', 'Sinta', 'Budi'];

  @override
  Widget build(BuildContext context) {
    const billed = 105000;
    const each = 35000;
    // Dua orang pertama lunas, yang ketiga tinggal diingatkan.
    final done = [for (var i = 0; i < 2; i++) staggered(t, i, 2) >= 1];
    final collected = done.where((d) => d).length * each;
    return PaywallDemoCard(
      title: 'Kas sesi Rabu',
      paid: paid,
      children: [
        Text(
          paid ? formatRupiah(collected) : 'Rp ?',
          style: YbText.display(
            size: 32,
            color: paid ? YbColors.ink : YbColors.muted,
          ),
        ),
        Text(
          paid
              ? 'masuk dari ${formatRupiah(billed)}'
              : 'Dihitung sendiri dari catatan',
          style: YbText.body(size: 13, color: YbColors.muted),
        ),
        const SizedBox(height: 8),
        PaywallBar(collected / billed),
        for (var i = 0; i < _names.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _names[i],
                    style: YbText.body(size: 15, weight: FontWeight.w600),
                  ),
                ),
                if (!paid)
                  const YbTag('Belum dicek')
                else if (i < 2 && done[i])
                  const YbTag(
                    'Lunas',
                    tone: YbTagTone.success,
                    icon: Icons.check_rounded,
                  )
                else if (i == 2 && t > 0.8)
                  const YbTag(
                    'Diingatkan',
                    tone: YbTagTone.warning,
                    icon: Icons.notifications_active_outlined,
                  )
                else
                  const YbTag('Menunggu'),
              ],
            ),
          ),
      ],
    );
  }
}

class _AttendanceDemo extends StatelessWidget {
  const _AttendanceDemo({required this.paid, required this.t});

  final bool paid;
  final double t;

  static const _rows = [('Andi', 92), ('Sinta', 75), ('Budi', 33)];

  @override
  Widget build(BuildContext context) => PaywallDemoCard(
    title: 'Kehadiran 90 hari',
    paid: paid,
    children: [
      for (var i = 0; i < _rows.length; i++)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _rows[i].$1,
                      style: YbText.body(size: 15, weight: FontWeight.w600),
                    ),
                  ),
                  if (i == 2 && t > 0.8) ...[
                    const YbTag('Mulai jarang', tone: YbTagTone.warning),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    paid
                        ? '${(_rows[i].$2 * staggered(t, i, 3)).round()}%'
                        : '?',
                    style: YbText.display(size: 17),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              PaywallBar(
                _rows[i].$2 / 100 * staggered(t, i, 3),
                color: i == 2 ? YbColors.warning : null,
              ),
            ],
          ),
        ),
    ],
  );
}

class _MemberDemo extends StatelessWidget {
  const _MemberDemo({required this.paid, required this.t, required this.limit});

  final bool paid;
  final double t;
  final int limit;

  @override
  Widget build(BuildContext context) {
    final count = limit + (23 * t).round();
    final extra = (t * 6).floor();
    return PaywallDemoCard(
      title: 'Member aktif',
      paid: paid,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                paid ? '$count' : '$limit / $limit',
                style: YbText.display(size: 32),
              ),
            ),
            YbTag(
              paid ? 'Tanpa batas' : 'Penuh',
              tone: paid ? YbTagTone.success : YbTagTone.error,
              icon: paid
                  ? Icons.all_inclusive_rounded
                  : Icons.lock_outline_rounded,
            ),
          ],
        ),
        const SizedBox(height: 8),
        PaywallBar(1, color: paid ? YbColors.success : YbColors.error),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < 12; i++)
              AnimatedScale(
                scale: i < 6 || i - 6 < extra ? 1 : 0,
                duration: YbMotion.of(
                  context,
                  const Duration(milliseconds: 200),
                ),
                curve: Curves.easeOutBack,
                child: CircleAvatar(
                  radius: 20,
                  backgroundColor: i < 6
                      ? YbColors.primarySoft
                      : YbColors.accentSoft,
                  child: Icon(
                    Icons.person_rounded,
                    color: YbColors.primaryDark,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
