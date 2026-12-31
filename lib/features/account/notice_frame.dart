import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/widgets/fit_text.dart' show YbFitText, ybCompact;
import '../../core/widgets/yb_brand.dart';

/// Bagian halaman Notifikasi yang sama untuk pemain dan pengurus.

/// Dasar gelembung kabar di mode terang dan gelap.
Color get noticeNight => YbColors.isDark ? YbBrand.nightRaised : YbColors.night;

/// Satu kartu: siapa pengirimnya dan kapan, lalu gelembung berisi kabarnya.
class NoticeFrame extends StatelessWidget {
  const NoticeFrame({
    super.key,
    required this.avatar,
    required this.title,
    required this.child,
    this.age,
    this.onTap,
  });

  final Widget avatar;
  final String title;

  /// "3 jam lalu". Null kalau waktunya tidak diketahui.
  final String? age;

  /// Foto dan namanya ditekan.
  final VoidCallback? onTap;

  /// Isi gelembung, tanpa jarak tepi.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final name = YbFitText(
      title,
      style: YbText.display(size: 19),
      minSize: 16,
      maxLines: 3,
    );
    final when = age == null
        ? null
        : Text(age!, style: YbText.body(size: 13, color: YbColors.muted));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: GestureDetector(onTap: onTap, child: avatar),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GestureDetector(
                onTap: onTap,
                behavior: HitTestBehavior.opaque,
                child: Semantics(
                  header: true,
                  // Di layar sempit waktunya di bawah, supaya namanya utuh.
                  child: ybCompact(context)
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [name, ?when],
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Flexible(child: name),
                            if (when != null) ...[
                              const SizedBox(width: 8),
                              when,
                            ],
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 8),
              Material(
                color: noticeNight,
                clipBehavior: Clip.antiAlias,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(4),
                    topRight: Radius.circular(18),
                    bottomLeft: Radius.circular(18),
                    bottomRight: Radius.circular(18),
                  ),
                ),
                child: child,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Kalimat kabar, lalu yang bisa dilakukan di bawahnya.
class NoticeRows extends StatelessWidget {
  const NoticeRows({super.key, this.gap = 12, required this.children});

  final double gap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: gap,
    children: children,
  );
}

/// Nominal besar di kiri dan tombolnya di kanan. Di HP kecil atau huruf besar
/// tombolnya turun ke bawah nominal.
class NoticeAmount extends StatelessWidget {
  const NoticeAmount({super.key, required this.amount, required this.button});

  final String amount;
  final Widget button;

  @override
  Widget build(BuildContext context) => OverflowBar(
    alignment: MainAxisAlignment.spaceBetween,
    spacing: 10,
    overflowSpacing: 10,
    children: [
      Text(
        amount,
        softWrap: false,
        style: YbText.score(size: 30, color: YbColors.onNight),
      ),
      button,
    ],
  );
}

/// Tombol utama di dalam gelembung.
class NoticeButton extends StatelessWidget {
  const NoticeButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: YbColors.accent,
      foregroundColor: YbColors.onAccent,
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 22),
    ),
    onPressed: onPressed,
    child: Text(label),
  );
}

/// Lonceng di kanan atas Beranda. Angkanya jumlah yang perlu tindakan.
class NoticeBell extends StatelessWidget {
  const NoticeBell({super.key, required this.count, required this.onPressed});

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Badge(
    isLabelVisible: count > 0,
    backgroundColor: YbColors.accent,
    textColor: YbColors.onAccent,
    offset: const Offset(-2, 2),
    label: Text(count > 9 ? '9+' : '$count'),
    child: YbNightIconButton(
      icon: count > 0
          ? Icons.notifications_rounded
          : Icons.notifications_none_rounded,
      tooltip: count > 0 ? 'Notifikasi, $count perlu tindakan' : 'Notifikasi',
      onPressed: onPressed,
    ),
  );
}
