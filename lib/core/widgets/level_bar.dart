import 'package:flutter/material.dart';

import '../../app/platform.dart';
import '../../app/theme.dart';
import '../../features/pb/data/pb_models.dart' show Level;

/// Level F sampai S sebagai satu batang. Yang menyala menyambung jadi satu,
/// jadi rentang seperti "D sampai C" langsung terlihat.
class YbLevelBar extends StatelessWidget {
  const YbLevelBar({super.key, required this.selected, this.onTap});

  final Set<Level> selected;

  /// Null: hanya dibaca.
  final ValueChanged<Level>? onTap;

  @override
  Widget build(BuildContext context) {
    const levels = Level.values;
    return Row(
      children: [
        for (final (i, level) in levels.indexed)
          Expanded(child: _cell(context, i, level)),
      ],
    );
  }

  Widget _cell(BuildContext context, int i, Level level) {
    final onTap = this.onTap;
    const levels = Level.values;
    final on = selected.contains(level);
    const r = Radius.circular(YbRadius.sm);
    final before = i > 0 && selected.contains(levels[i - 1]);
    final after = i < levels.length - 1 && selected.contains(levels[i + 1]);
    final cell = Container(
      decoration: BoxDecoration(
        color: YbColors.pendingSoft,
        borderRadius: BorderRadius.horizontal(
          left: i == 0 ? r : Radius.zero,
          right: i == levels.length - 1 ? r : Radius.zero,
        ),
      ),
      child: Container(
        height: onTap == null ? 30 : 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? YbColors.ink : null,
          borderRadius: BorderRadius.horizontal(
            left: before ? Radius.zero : r,
            right: after ? Radius.zero : r,
          ),
        ),
        child: Text(
          level.label,
          textScaler: TextScaler.noScaling,
          style: YbText.score(
            size: 18,
            color: on ? YbColors.surface : YbColors.muted,
          ),
        ),
      ),
    );
    return Semantics(
      button: onTap != null,
      selected: on,
      label: 'Level ${level.label}',
      excludeSemantics: true,
      onTap: onTap == null ? null : () => onTap(level),
      child: onTap == null
          ? cell
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onTap(level),
              // Batangnya tipis, area tekannya tetap setinggi jari.
              child: SizedBox(
                height: ybMinTap,
                child: Center(child: cell),
              ),
            ),
    );
  }
}
