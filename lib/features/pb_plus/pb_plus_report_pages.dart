import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/widgets/yb_brand.dart' show YbCollapsingTitle;
import '../../core/widgets/yb_widgets.dart';
import '../manage/pages/manage_widgets.dart' show PageHeader;
import '../manage/state/manage_providers.dart';
import 'pb_plus_providers.dart';
import 'pb_plus_reports.dart';
import 'pb_plus_widgets.dart';

/// Kerangka halaman fitur PB Plus: isi asli untuk PB Plus, pratinjau dengan
/// contoh untuk PB Gratis.
class _PlusFeatureScaffold extends ConsumerWidget {
  const _PlusFeatureScaffold({
    required this.title,
    required this.previewMessage,
    required this.example,
    required this.content,
  });

  final String title;
  final String previewMessage;
  final Widget example;
  final Widget Function(BuildContext) content;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(pbPlusStatusProvider);
    final Widget body;
    if (async.isLoading && !async.hasValue) {
      body = const YbLoading();
    } else if (async.hasError && !async.hasValue) {
      body = YbEmptyState(
        look: YbCardLook.edged,
        icon: Icons.cloud_off_outlined,
        title: 'Paket belum bisa dimuat',
        message: 'Periksa koneksimu, lalu coba lagi.',
        actionLabel: 'Coba lagi',
        onAction: () => ref.invalidate(pbPlusStatusProvider),
      );
    } else if (async.value?.plus == true) {
      body = content(context);
    } else {
      body = PlusPreview(
        title: title,
        message: previewMessage,
        example: example,
      );
    }
    return Scaffold(
      body: YbCollapsingTitle(
        title: title,
        back: true,
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(20, 16, 20, ybScrollBottom(context)),
            children: [
              PageHeader(title: title),
              const SizedBox(height: 16),
              body,
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _copyCsv(BuildContext context, String csv) async {
  await Clipboard.setData(ClipboardData(text: csv));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(
      content: Text('Tabel disalin. Tempel di Google Sheets atau Excel.'),
    ),
  );
}

/// Laporan kas bulanan: tagihan, lunas, dan belum lunas per bulan.
class CashReportPage extends ConsumerWidget {
  const CashReportPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _PlusFeatureScaffold(
      title: 'Laporan kas',
      previewMessage:
          'Lihat tagihan, uang yang sudah masuk, dan yang belum lunas tiap '
          'bulan, lalu salin ke Sheets atau Excel.',
      example: const _CashCard(
        label: 'Contoh: Desember 2026',
        sessions: 4,
        billed: 1200000,
        collected: 1050000,
        outstanding: 150000,
      ),
      content: (context) {
        final months = cashReport(ref.watch(manageProvider).events);
        if (months.isEmpty) {
          return const YbEmptyState(
            look: YbCardLook.edged,
            icon: Icons.account_balance_wallet_outlined,
            title: 'Belum ada iuran tercatat',
            message:
                'Laporan muncul setelah sesi pertama punya iuran. Catat '
                'kehadiran di sesi, lalu iurannya masuk ke sini.',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final m in months) ...[
              _CashCard(
                label: m.label,
                sessions: m.sessions,
                billed: m.billed,
                collected: m.collected,
                outstanding: m.outstanding,
              ),
              const SizedBox(height: 12),
            ],
            OutlinedButton.icon(
              onPressed: () => _copyCsv(context, cashCsv(months)),
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Salin sebagai tabel'),
            ),
          ],
        );
      },
    );
  }
}

class _CashCard extends StatelessWidget {
  const _CashCard({
    required this.label,
    required this.sessions,
    required this.billed,
    required this.collected,
    required this.outstanding,
  });

  final String label;
  final int sessions;
  final int billed;
  final int collected;
  final int outstanding;

  @override
  Widget build(BuildContext context) {
    Widget line(String name, int amount, {Color? color}) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              style: YbText.body(size: 14, color: YbColors.muted),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            formatRupiah(amount),
            style: YbText.body(size: 15, weight: FontWeight.w600, color: color),
          ),
        ],
      ),
    );
    return YbCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: YbText.display(size: 17)),
          const SizedBox(height: 2),
          Text(
            '$sessions sesi',
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
          line('Tagihan', billed),
          line('Lunas', collected, color: YbColors.success),
          line(
            'Belum lunas',
            outstanding,
            color: outstanding > 0 ? YbColors.warning : null,
          ),
        ],
      ),
    );
  }
}

/// Rekap kehadiran per member untuk sesi yang sudah dicatat dalam 90 hari.
class AttendanceRecapPage extends ConsumerWidget {
  const AttendanceRecapPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _PlusFeatureScaffold(
      title: 'Rekap kehadiran',
      previewMessage:
          'Lihat berapa kali tiap member hadir dalam 90 hari terakhir, '
          'supaya tahu siapa yang rajin dan siapa yang mulai jarang.',
      example: const YbGroup(
        children: [
          _RecapTile(
            name: 'Contoh: Andi',
            detail: 'Hadir 11 dari 12 sesi',
            percent: 92,
          ),
          _RecapTile(
            name: 'Contoh: Budi',
            detail: 'Hadir 6 dari 12 sesi',
            percent: 50,
          ),
        ],
      ),
      content: (context) {
        final state = ref.watch(manageProvider);
        final now = ref.watch(nowProvider)();
        final rows = attendanceRecap(
          members: state.members,
          events: state.events,
          now: now,
        );
        if (rows.isEmpty || rows.first.sessions == 0) {
          return const YbEmptyState(
            look: YbCardLook.edged,
            icon: Icons.fact_check_outlined,
            title: 'Belum ada kehadiran tercatat',
            message:
                'Rekap muncul setelah kehadiran satu sesi disimpan. Yang '
                'dihitung hanya 90 hari terakhir.',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            YbGroup(
              children: [
                for (final r in rows)
                  _RecapTile(
                    name: r.member.name,
                    detail: 'Hadir ${r.attended} dari ${r.sessions} sesi',
                    percent: r.percent,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _copyCsv(context, attendanceCsv(rows)),
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Salin sebagai tabel'),
            ),
          ],
        );
      },
    );
  }
}

class _RecapTile extends StatelessWidget {
  const _RecapTile({
    required this.name,
    required this.detail,
    required this.percent,
  });

  final String name;
  final String detail;
  final int percent;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: YbText.body(size: 15, weight: FontWeight.w600)),
              Text(detail, style: YbText.body(size: 13, color: YbColors.muted)),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Text('$percent%', style: YbText.display(size: 17)),
      ],
    ),
  );
}
