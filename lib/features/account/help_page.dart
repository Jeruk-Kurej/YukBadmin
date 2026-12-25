import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/widgets/yb_brand.dart' show YbNightHeader, YbNightLayout;
import '../../core/widgets/yb_widgets.dart';
import '../club/state/club_providers.dart' show membershipProvider;
import '../manage/data/manage_models.dart' show displayWhatsapp;
import '../manage/pages/manage_widgets.dart' show openWhatsApp;
import '../pb/data/pb_models.dart' show Pb;
import '../pb/pages/contact_sheet.dart' show hasManagerContact;
import '../pb/state/providers.dart' show pbListProvider;

/// P26 Bantuan: jawaban singkat, lalu pengurus yang bisa ditanya. Hanya satu
/// jawaban terbuka; membuka pertanyaan lain menutup yang sebelumnya.
class HelpPage extends StatefulWidget {
  const HelpPage({super.key});

  @override
  State<HelpPage> createState() => _HelpPageState();
}

class _HelpPageState extends State<HelpPage> {
  final _controllers = [
    for (var i = 0; i < _HelpPageState._faq.length; i++) ExpansibleController(),
  ];

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _onExpansionChanged(int index, bool open) {
    if (!open) return;
    for (final (i, c) in _controllers.indexed) {
      if (i != index && c.isExpanded) c.collapse();
    }
  }

  static const _faq = [
    (
      'Apakah YukBadmin bisa sewa lapangan?',
      'Tidak. YukBadmin untuk mencari PB dan mengelola member, jadwal, dan iuran.',
    ),
    (
      'Bagaimana cara bergabung ke PB?',
      'Buka halaman PB-nya, tekan Gabung, lalu isi nama dan nomor WhatsApp. Kamu jadi member setelah pengurus menerimanya. Kalau yang ada hanya tombol Tanya pengurus, hubungi pengurusnya dulu.',
    ),
    (
      'Kenapa bukti transferku ditolak?',
      'Alasan dari pengurus tertulis di tagihanmu, di halaman PB-ku. Kirim bukti baru dari sana.',
    ),
    (
      'Bagaimana kalau batal ikut?',
      'Matikan "Ikut sesi ini" di halaman PB-ku. Uang yang sudah dibayar kembali atau tidak tergantung aturan PB-nya, tertulis di Aturan iuran di halaman yang sama.',
    ),
    (
      'Bagaimana cara menghapus akun?',
      'Buka Akun, gulir ke paling bawah, lalu tekan Hapus akun. Kalau kamu pemilik PB, PB-nya diteruskan ke pengurus atau member lain yang punya akun, jadi tetap jalan.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: YbNightLayout(
        header: const YbNightHeader(
          title: 'Bantuan',
          bottom: Text('Jawaban singkat untuk pertanyaan yang sering muncul.'),
        ),
        body: Builder(
          builder: (context) => ListView(
            padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
            children: [
              YbGroup(
                children: [
                  for (final (i, (q, a)) in _faq.indexed)
                    Theme(
                      data: Theme.of(context)
                          .copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        controller: _controllers[i],
                        onExpansionChanged: (open) =>
                            _onExpansionChanged(i, open),
                        tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                        childrenPadding: const EdgeInsets.fromLTRB(
                          16,
                          0,
                          16,
                          14,
                        ),
                        expandedCrossAxisAlignment: CrossAxisAlignment.start,
                        iconColor: YbColors.ink,
                        collapsedIconColor: YbColors.muted,
                        title: Text(
                          q,
                          style: YbText.body(size: 16, weight: FontWeight.w600),
                        ),
                        children: [
                          Text(a, style: YbText.body(color: YbColors.muted)),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 28),
              const _AskManagers(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pengurus dari PB yang diikuti, tinggal ditekan untuk membuka WhatsApp.
/// Tim YukBadmin belum punya nomor resmi; jangan arahkan ke nomor karangan.
class _AskManagers extends ConsumerWidget {
  const _AskManagers();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final joined = {for (final m in ref.watch(membershipProvider)) m.pbId};
    final pbs = [
      for (final pb in ref.watch(pbListProvider).value ?? const <Pb>[])
        if (joined.contains(pb.id)) pb,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const YbSectionTitle('Tanya pengurus'),
        const SizedBox(height: 4),
        Text(
          pbs.isEmpty
              ? 'Soal jadwal, iuran, dan keanggotaan, tanya pengurus PB-nya. Buka halaman PB itu, lalu tekan tombol Tanya pengurus.'
              : 'Soal jadwal, iuran, dan keanggotaan. Pesannya dibuka di WhatsApp.',
          style: YbText.body(color: YbColors.muted),
        ),
        if (pbs.isNotEmpty) ...[
          const SizedBox(height: 12),
          YbGroup(
            children: [
              for (final pb in pbs)
                YbListRow(
                  leading: YbAvatar(
                    pb.manager.initials,
                    size: 40,
                    photoPath: pb.manager.photoPath,
                  ),
                  title: pb.manager.name,
                  subtitle: pb.name,
                  trailing: Icon(
                    Icons.chat_bubble_outline_rounded,
                    size: 20,
                    color: YbColors.primaryDark,
                  ),
                  onTap: () => _ask(context, pb),
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        Text(
          'Tim YukBadmin belum punya kontak resmi yang bisa dihubungi dari app.',
          style: YbText.body(size: 13, color: YbColors.muted),
        ),
      ],
    );
  }

  Future<void> _ask(BuildContext context, Pb pb) async {
    if (!hasManagerContact(context, pb)) return;
    final manager = pb.manager;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await openWhatsApp(
      manager.whatsapp,
      'Halo ${manager.name}, saya member ${pb.name}. ',
    );
    if (ok) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'WhatsApp tidak bisa dibuka. Hubungi ${displayWhatsapp(manager.whatsapp)} secara manual.',
          ),
        ),
      );
  }
}
