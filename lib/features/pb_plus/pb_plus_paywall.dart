import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/widgets/bar_chart.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/mascot.dart';
import '../../core/widgets/paywall.dart';
import '../../core/widgets/yb_widgets.dart';
import 'pb_plus_models.dart';

/// Adegan paywall PB Plus. Urutannya dipakai untuk membuka adegan yang sesuai
/// dengan fitur yang ditekan.
enum PlusScene { kas, pengingat, kehadiran, member }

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
              'Kas dan perkiraan bulan depan terhitung sendiri. Tinggal ekspor '
              'ke Excel.',
          demo: (paid, t) => _CashDemo(paid: paid, t: t),
        ),
        PaywallScene(
          headline: 'Yang belum bayar diingatkan otomatis',
          caption:
              'Notifikasi langsung ke HP member, terjadwal sampai lunas. Di '
              'Android, ikon app-nya ikut berubah.',
          pose: MascotPose.ajak,
          demo: (paid, t) => _ReminderDemo(paid: paid, t: t),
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

/// PB Gratis: menghitung sendiri dari catatan. PB Plus: sisa kas langsung
/// terhitung, dengan grafik dan perkiraan bulan depannya.
class _CashDemo extends StatelessWidget {
  const _CashDemo({required this.paid, required this.t});

  final bool paid;
  final double t;

  static const _names = ['Andi', 'Sinta', 'Budi'];

  @override
  Widget build(BuildContext context) => PaywallDemoCard(
    title: 'Kas Desember 2026',
    paid: paid,
    children: [
      Text(
        paid
            ? formatRupiah((575 * (t * 2).clamp(0, 1)).round() * 1000)
            : 'Rp ?',
        style: YbText.display(
          size: 32,
          color: paid ? YbColors.ink : YbColors.muted,
        ),
      ),
      Text(
        paid ? 'sisa kas bulan ini' : 'Dihitung sendiri dari catatan',
        style: YbText.body(size: 13, color: YbColors.muted),
      ),
      const SizedBox(height: 12),
      // Tingginya tetap, supaya kartunya tidak melompat saat berganti.
      SizedBox(
        height: 150,
        child: paid
            ? const FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(width: 282, child: _CashChart()),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final name in _names)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            style: YbText.body(
                              size: 15,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const YbTag('Belum dicek'),
                      ],
                    ),
                ],
              ),
      ),
    ],
  );
}

/// Grafik contoh. Widget sendiri supaya tidak dihitung ulang tiap bingkai.
class _CashChart extends StatelessWidget {
  const _CashChart();

  static const _columns = [
    ChartColumn(label: 'Sep', values: [52, 30], spoken: ''),
    ChartColumn(label: 'Okt', values: [74, 38], spoken: ''),
    ChartColumn(label: 'Nov', values: [68, 34], spoken: ''),
    ChartColumn(label: 'Des', values: [58, 26], expected: [24, 10], spoken: ''),
    ChartColumn(label: 'Jan', values: [0, 0], expected: [84, 38], spoken: ''),
  ];

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: IgnorePointer(
      child: YbBarChart(
        label: '',
        series: [
          (name: 'Masuk', color: YbChart.first),
          (name: 'Keluar', color: YbChart.second),
        ],
        columns: _columns,
        selected: 3,
        onSelect: (_) {},
        tickText: (_) => '',
        plotHeight: 76,
      ),
    ),
  );
}

/// PB Gratis: pesan WhatsApp satu per satu. PB Plus: notifikasi di HP member
/// dan ikon app yang berubah makin lama telatnya.
class _ReminderDemo extends StatelessWidget {
  const _ReminderDemo({required this.paid, required this.t});

  final bool paid;
  final double t;

  static const _names = ['Andi', 'Sinta', 'Budi'];
  static const _moods = [
    ('normal', 'Belum telat'),
    ('mohon', 'Telat 1 hari'),
    ('marah', '7 hari'),
    ('beku', '30 hari'),
  ];

  static Widget _icon(String mood, double size) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.24),
    child: Image.asset(
      'assets/ikon/$mood.png',
      width: size,
      height: size,
      cacheWidth: 120,
    ),
  );

  Widget _manual() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Chat satu per satu', style: YbText.display(size: 22)),
      Text(
        'Diketik lagi tiap kali ada yang lupa',
        style: YbText.body(size: 13, color: YbColors.muted),
      ),
      for (final name in _names)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: YbText.body(size: 15, weight: FontWeight.w600),
                ),
              ),
              const YbTag('Lewat WhatsApp'),
            ],
          ),
        ),
    ],
  );

  Widget _automatic() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: YbColors.bg,
          borderRadius: BorderRadius.circular(YbRadius.md),
          border: Border.all(color: YbColors.line),
        ),
        child: Row(
          children: [
            _icon('mohon', 40),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Oh iya, iurannya belum! 👀',
                    style: YbText.body(size: 14, weight: FontWeight.w700),
                  ),
                  Text(
                    'Dari PB-mu: Rp35.000 untuk latihan rutin Rabu.',
                    style: YbText.body(size: 13, color: YbColors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      Text(
        'Ikon app di HP member',
        style: YbText.body(size: 13, color: YbColors.muted),
      ),
      const SizedBox(height: 8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, (mood, label)) in _moods.indexed)
            Expanded(
              child: Transform.scale(
                scale: staggered(t, i, _moods.length),
                child: Column(
                  children: [
                    _icon(mood, 48),
                    const SizedBox(height: 4),
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      style: YbText.body(size: 11, weight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => PaywallDemoCard(
    title: 'Iuran belum dibayar',
    paid: paid,
    children: [
      // Dua-duanya disusun supaya tinggi kartunya tetap saat berganti.
      IndexedStack(index: paid ? 1 : 0, children: [_manual(), _automatic()]),
    ],
  );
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
