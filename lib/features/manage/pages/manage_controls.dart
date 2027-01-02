import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/offline.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../pb/data/pb_models.dart' show Level;
import '../data/manage_models.dart' show Member;
import '../state/manage_providers.dart';

/// Kolom cari nama member, dipakai di daftar member dan kehadiran.
class MemberSearchField extends StatelessWidget {
  const MemberSearchField({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(YbRadius.pill),
          borderSide: BorderSide(color: color, width: width),
        );
    return TextField(
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      style: YbText.body(size: 15),
      decoration: InputDecoration(
        hintText: 'Cari nama member',
        prefixIcon: Icon(Icons.search_rounded, color: YbColors.muted),
        border: border(YbColors.control),
        enabledBorder: border(YbColors.control),
        focusedBorder: border(YbDepth.popEdge, 1.5),
      ),
    );
  }
}

/// Pengganti keadaan kosong saat data PB gagal dimuat dari server, supaya
/// pengurus tidak mengira datanya memang belum ada.
class ManageLoadFailed extends ConsumerWidget {
  const ManageLoadFailed({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      YbOffline(onRetry: () => ref.read(manageProvider.notifier).retrySync());
}

/// Huruf level di kotak gelap, di samping nama member.
class LevelMark extends StatelessWidget {
  const LevelMark(this.level, {super.key});

  final Level level;

  @override
  Widget build(BuildContext context) => Container(
    width: 24,
    height: 24,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: YbBrand.chipNight,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      level.label,
      semanticsLabel: 'Level ${level.label}',
      textScaler: TextScaler.noScaling,
      style: YbText.score(size: 17, color: YbColors.accent),
    ),
  );
}

/// Baris member selebar layar: wajah, nama dengan levelnya, keterangan, dan
/// status atau tombol di kanan. Di layar sempit [trailing] turun ke bawah.
class MemberRow extends StatelessWidget {
  const MemberRow({
    super.key,
    required this.member,
    this.note,
    this.noteColor,
    this.trailing,
    this.below = false,
    this.onTap,
  });

  final Member member;
  final String? note;
  final Color? noteColor;
  final Widget? trailing;

  /// [trailing] selalu di bawah nama kalau layarnya agak sempit, untuk tombol
  /// yang lebar.
  final bool below;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final drop = below ? ybNarrow(context) : ybCompact(context);
    final m = member;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: YbColors.line)),
        ),
        child: Row(
          children: [
            YbAvatar(m.initials, photoPath: m.photoPath, size: 46),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: YbFitText(
                          m.name,
                          style: YbText.display(size: 17),
                          minSize: 11,
                          maxLines: 3,
                        ),
                      ),
                      if (m.level case final level?) ...[
                        const SizedBox(width: 9),
                        LevelMark(level),
                      ],
                    ],
                  ),
                  if (note case final note?)
                    Text(
                      note,
                      style: YbText.body(
                        size: 13,
                        color: noteColor ?? YbColors.muted,
                      ),
                    ),
                  if (drop && trailing != null) ...[
                    const SizedBox(height: 8),
                    trailing!,
                  ],
                ],
              ),
            ),
            if (!drop && trailing != null) ...[
              const SizedBox(width: 12),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}
