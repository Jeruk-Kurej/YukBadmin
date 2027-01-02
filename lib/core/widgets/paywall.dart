import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/platform.dart';
import '../../app/theme.dart';
import 'fit_text.dart' show ybStacked;
import 'mascot.dart';
import 'nav_area.dart';
import 'yb_brand.dart' show YbNightIconButton;

/// Layar penuh tawaran fitur berbayar: satu janji, satu contoh tampilannya,
/// dan satu tombol.
class YbPaywall extends StatelessWidget {
  const YbPaywall({
    super.key,
    required this.badge,
    required this.headline,
    required this.demo,
    required this.caption,
    required this.ctaLabel,
    required this.onCta,
    required this.onClose,
    this.note,
  });

  /// Nama paketnya, di kanan atas.
  final String badge;
  final String headline;

  /// Contoh tampilannya, biasanya [PaywallDemoCard].
  final Widget demo;
  final String caption;
  final String ctaLabel;
  final VoidCallback onCta;
  final VoidCallback onClose;

  /// Harganya, di bawah tombol.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: ybOverlay(lightStatus: true, lightNav: true),
      child: YbNavTint(
        color: YbColors.night,
        child: Scaffold(
          backgroundColor: YbColors.night,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      YbNightIconButton(
                        icon: Icons.close_rounded,
                        tooltip: 'Tutup',
                        onPressed: onClose,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          badge,
                          textAlign: TextAlign.end,
                          style: YbText.body(
                            size: 15,
                            weight: FontWeight.w600,
                            color: YbColors.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) => SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: box.maxHeight),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const SizedBox(height: 14),
                                  Semantics(
                                    header: true,
                                    child: Text(
                                      headline,
                                      style: YbText.hero(
                                        size: height < 700 ? 26 : 30,
                                        color: YbColors.onNight,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  demo,
                                  const SizedBox(height: 18),
                                  Text(
                                    caption,
                                    style: YbText.body(
                                      size: 15,
                                      color: YbBrand.nightMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                ],
                              ),
                              // Huruf HP besar: maskotnya mengalah.
                              if (!ybStacked(context))
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: Mascot(
                                    pose: MascotPose.jelasin,
                                    flip: true,
                                    height: (height * 0.21).clamp(96, 176),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: YbColors.accent,
                      foregroundColor: YbColors.onAccent,
                    ),
                    onPressed: onCta,
                    child: Text(ctaLabel, textAlign: TextAlign.center),
                  ),
                  if (note case final note?) ...[
                    const SizedBox(height: 8),
                    Text(
                      note,
                      textAlign: TextAlign.center,
                      style: YbText.body(size: 13, color: YbBrand.nightMuted),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Kartu terang tempat contoh tampilan. Selalu ditandai "Contoh" supaya
/// angkanya tidak dikira data asli.
class PaywallDemoCard extends StatelessWidget {
  const PaywallDemoCard({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => MediaQuery.withNoTextScaling(
    // Gambar contoh, bukan isi untuk dibaca teliti: ukurannya tetap supaya
    // susunannya tidak pecah. Judul dan penjelasan tetap ikut skala teks.
    child: Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: YbColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            ['Contoh', ?title].join(' · '),
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
          ...children,
        ],
      ),
    ),
  );
}
