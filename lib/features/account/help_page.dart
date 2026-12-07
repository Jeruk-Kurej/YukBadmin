import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/widgets/yb_brand.dart' show YbNightHeader, YbNightLayout;
import '../../core/widgets/yb_widgets.dart';

/// P26 Bantuan: pertanyaan umum dan kontak tim. Hanya satu jawaban terbuka;
/// membuka pertanyaan lain menutup yang sebelumnya.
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
      'Hubungi pengurus dari halaman PB. Kamu jadi member setelah pengurus menambahkanmu.',
    ),
    (
      'Kenapa bukti transferku ditolak?',
      'Alasan dari pengurus tertulis di tagihan. Kirim bukti baru dari sana.',
    ),
    (
      'Bagaimana kalau batal ikut?',
      'Tergantung aturan PB. Lihat bagian Cara bayar di halaman PB.',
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
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
            children: [
              YbSectionTitle('Pertanyaan umum'),
              const SizedBox(height: 10),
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
              const SizedBox(height: 24),
              YbSectionTitle('Masih bingung?'),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                // Belum ada nomor resmi tim; jangan arahkan ke nomor karangan.
                onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Kontak tim YukBadmin menyusul saat app dirilis. Untuk urusan PB, hubungi pengurusnya.',
                    ),
                  ),
                ),
                icon: const Icon(Icons.chat_bubble_outline, size: 20),
                label: const Text('Hubungi tim YukBadmin'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
