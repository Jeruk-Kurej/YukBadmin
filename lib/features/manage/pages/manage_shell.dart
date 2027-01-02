import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/tours.dart';
import '../../../core/widgets/tab_back.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../data/manage_models.dart';
import '../state/manager_notices.dart';

/// Kerangka lima tab pengurus: Beranda, Member, Jadwal, Iuran, Akun.
class ManageShell extends ConsumerWidget {
  const ManageShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  // Garis saat tidak aktif, isi saat aktif.
  static const _tabs = [
    YbTab(
      cupertino: CupertinoIcons.house,
      cupertinoActive: CupertinoIcons.house_fill,
      material: Icons.home_outlined,
      materialActive: Icons.home_rounded,
      label: 'Beranda',
    ),
    YbTab(
      cupertino: CupertinoIcons.person_2,
      cupertinoActive: CupertinoIcons.person_2_fill,
      material: Icons.group_outlined,
      materialActive: Icons.group_rounded,
      label: 'Member',
    ),
    YbTab(
      cupertino: CupertinoIcons.calendar,
      cupertinoActive: CupertinoIcons.calendar,
      material: Icons.calendar_month_outlined,
      materialActive: Icons.calendar_month_rounded,
      label: 'Jadwal',
    ),
    YbTab(
      cupertino: CupertinoIcons.creditcard,
      cupertinoActive: CupertinoIcons.creditcard_fill,
      material: Icons.payments_outlined,
      materialActive: Icons.payments_rounded,
      label: 'Iuran',
    ),
    YbTab(
      cupertino: CupertinoIcons.person_crop_circle,
      cupertinoActive: CupertinoIcons.person_crop_circle_fill,
      material: Icons.account_circle_outlined,
      materialActive: Icons.account_circle_rounded,
      label: 'Akun',
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final waiting = ref.watch(managerTabWaitingProvider);
    return YbTabBack(
      shell: shell,
      child: Scaffold(
        // Tab bar mengambang: isi tetap terlihat di balik kacanya.
        extendBody: true,
        body: YbTabFade(index: shell.currentIndex, child: shell),
        bottomNavigationBar: YbTabBar(
          tabs: _tabs,
          currentIndex: shell.currentIndex,
          itemKeys: {3: TourKeys.duesTab},
          badges: {
            if (waiting.members > 0) 1: YbTabBadge.count(waiting.members),
            if (waiting.dues > 0) 3: YbTabBadge.count(waiting.dues),
          },
          onTap: (i) =>
              shell.goBranch(i, initialLocation: i == shell.currentIndex),
        ),
      ),
    );
  }
}

/// "6 ikut · 1 tidak ikut" untuk kartu sesi pengurus, atau
/// "16/16 ikut · 3 menunggu · 1 tidak ikut" kalau sesinya berkuota.
String rsvpSummary(SessionEvent e) => [
  e.quota == null ? '${e.goingCount} ikut' : '${e.goingCount}/${e.quota} ikut',
  if (e.waitingCount > 0) '${e.waitingCount} menunggu',
  if (e.notGoingCount > 0) '${e.notGoingCount} tidak ikut',
].join(' · ');

/// "Latihan rutin · Sabtu, 19 Des · 08.00", untuk kepala halaman satu sesi.
/// Tanggal dan jamnya tidak terpisah baris, kecuali tahunnya ikut tampil:
/// sebaris terlalu lebar untuk huruf HP yang besar, jadi jamnya boleh turun.
String sessionHeadline(SessionEvent e, DateTime now) {
  const nb = '\u00A0';
  final date = formatSessionDate(e.start, now).replaceAll(' ', nb);
  final gap = e.start.year == now.year ? nb : ' ';
  return '${e.title} · $date$nb·$gap${e.startTime}';
}

/// "Rabu, 18 Nov", atau "Hari ini" / "Besok" kalau dekat. Tahunnya disebut
/// kalau bukan tahun ini: "Rabu, 6 Jan 2027".
String formatSessionDate(DateTime start, [DateTime? now]) {
  final today = now ?? DateTime.now();
  final a = DateTime(today.year, today.month, today.day);
  final b = DateTime(start.year, start.month, start.day);
  final diff = b.difference(a).inDays;
  if (diff == 0) return 'Hari ini';
  if (diff == 1) return 'Besok';
  const days = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  final year = start.year == today.year ? '' : ' ${start.year}';
  return '${days[start.weekday - 1]}, ${start.day} '
      '${months[start.month - 1]}$year';
}
