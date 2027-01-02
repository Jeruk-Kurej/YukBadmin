import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/widgets/bar_chart.dart';
import '../../core/widgets/money.dart';
import '../../core/widgets/paywall.dart';
import '../../core/widgets/yb_widgets.dart';
import 'pb_plus_models.dart';

/// Fitur PB Plus yang ditawarkan ke PB Gratis, sesuai yang ditekan.
enum PlusScene { kas, pengingat, kehadiran }

/// Layar penuh tawaran PB Plus untuk PB Gratis.
class PlusPaywall extends StatelessWidget {
  const PlusPaywall({super.key, required this.scene, required this.status});

  final PlusScene scene;
  final PbPlusStatus? status;

  @override
  Widget build(BuildContext context) {
    final config = status?.config;
    final (headline, caption, demo) = switch (scene) {
      PlusScene.kas => (
        'Iuran beres tanpa hitung manual',
        'Kas terhitung sendiri, siap ekspor ke Excel.',
        const _CashDemo(),
      ),
      PlusScene.pengingat => (
        'Yang belum bayar diingatkan otomatis',
        'Notifikasi terjadwal sampai lunas. Ikon berubah di Android.',
        const _ReminderDemo(),
      ),
      PlusScene.kehadiran => (
        'Tahu siapa yang mulai jarang datang',
        'Sapa mereka sebelum berhenti datang.',
        const _AttendanceDemo(),
      ),
    };
    return YbPaywall(
      badge: 'PB Plus',
      headline: headline,
      caption: caption,
      demo: demo,
      ctaLabel: 'Coba PB Plus',
      note: config == null
          ? null
          : 'Mulai ${formatRupiah(config.priceMonth)} per bulan',
      onCta: () => context.push('/kelola/paket'),
      onClose: () => context.pop(),
    );
  }
}

class _CashDemo extends StatelessWidget {
  const _CashDemo();

  static const _columns = [
    ChartColumn(label: 'Sep', values: [61, 29], spoken: ''),
    ChartColumn(label: 'Okt', values: [86, 40], spoken: ''),
    ChartColumn(label: 'Nov', values: [76, 37], spoken: ''),
    ChartColumn(label: 'Des', values: [93, 46], spoken: ''),
    ChartColumn(label: 'Jan', values: [0, 0], expected: [98, 43], spoken: ''),
  ];

  @override
  Widget build(BuildContext context) => PaywallDemoCard(
    title: 'Kas Desember 2026',
    children: [
      const Align(
        alignment: Alignment.centerLeft,
        child: YbBigMoney(575000, size: 46),
      ),
      const SizedBox(height: 6),
      ExcludeSemantics(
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
            plotHeight: 104,
          ),
        ),
      ),
    ],
  );
}

/// Notifikasi di HP member, dan ikon app yang berubah makin lama telatnya.
class _ReminderDemo extends StatelessWidget {
  const _ReminderDemo();

  static const _moods = [
    ('normal', 'Belum telat'),
    ('mohon', 'Telat 1 hari'),
    ('marah', '7 hari'),
    ('beku', '30 hari'),
  ];

  @override
  Widget build(BuildContext context) => PaywallDemoCard(
    title: 'Iuran belum dibayar',
    children: [
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: YbColors.primarySoft,
          borderRadius: BorderRadius.circular(YbRadius.md),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Oh iya, iurannya belum!',
              style: YbText.body(size: 14, weight: FontWeight.w700),
            ),
            Text(
              'Dari PB-mu: Rp35.000 untuk latihan rutin Rabu.',
              style: YbText.body(size: 13),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Text('Ikon app di HP member', style: YbText.label()),
      const SizedBox(height: 8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (mood, label) in _moods)
            Expanded(
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: Image.asset(
                      'assets/ikon/$mood.png',
                      width: 54,
                      height: 54,
                      cacheWidth: 160,
                    ),
                  ),
                  const SizedBox(height: 5),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: YbText.body(size: 12, weight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ],
  );
}

class _AttendanceDemo extends StatelessWidget {
  const _AttendanceDemo();

  static const _rows = [
    ('Andi', 92),
    ('Sinta', 75),
    ('Budi, mulai jarang', 33),
  ];

  @override
  Widget build(BuildContext context) => PaywallDemoCard(
    title: 'Kehadiran 90 hari',
    children: [
      for (final (name, percent) in _rows)
        YbMeterRow(
          title: name,
          value: '$percent%',
          ratio: percent / 100,
          color: percent < 50 ? YbChart.second : null,
        ),
    ],
  );
}
