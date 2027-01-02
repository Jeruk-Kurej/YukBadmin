import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/people.dart';
import '../data/manage_models.dart';
import '../state/manage_providers.dart';

/// Jawaban member untuk satu sesi, di atas biru malam: wajah yang ikut, yang
/// belum menjawab, dan yang tidak ikut, dengan jumlahnya di bawah.
class AnswerGroups extends ConsumerWidget {
  const AnswerGroups(this.event, {super.key});

  final SessionEvent event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(manageProvider).answers(event);
    final groups = [
      (all.going, 'ikut', null, null, YbColors.accent),
      (all.waiting, 'menunggu', null, null, YbColors.onNight),
      (
        all.unanswered,
        'belum jawab',
        YbBrand.nightPending,
        YbColors.onNight,
        YbColors.onNight,
      ),
      (
        all.notGoing,
        'tidak ikut',
        YbBrand.nightOut,
        YbBrand.nightOutInk,
        YbColors.onNight,
      ),
    ].where((g) => g.$1.isNotEmpty || g.$2 == 'ikut').toList();
    final circles = groups.fold(
      0,
      (sum, g) => sum + (g.$1.length > 3 ? 3 : g.$1.length),
    );
    final size = circles > 7 ? 36.0 : 42.0;
    return Semantics(
      label: [for (final g in groups) '${g.$1.length} ${g.$2}'].join(', '),
      excludeSemantics: true,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final (who, label, fill, ink, number) in groups)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (who.isNotEmpty)
                  YbFaces(
                    initials: [for (final m in who) m.initials],
                    photos: [for (final m in who) m.photoPath],
                    max: who.length > 3 ? 2 : 3,
                    size: size,
                    ring: YbColors.night,
                    onNight: true,
                    fill: fill,
                    ink: ink,
                  ),
                const SizedBox(height: 4),
                Text.rich(
                  TextSpan(
                    text: '${who.length}',
                    style: YbText.score(size: 22, color: number),
                    children: [
                      TextSpan(
                        text: ' $label',
                        style: YbText.body(size: 13.5, color: YbColors.onNight),
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
