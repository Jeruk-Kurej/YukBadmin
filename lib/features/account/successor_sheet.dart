import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/widgets/yb_widgets.dart';
import '../manage/data/manage_models.dart' show formatLongDate;
import 'data/account_deletion.dart';

/// Lembar pilih pemilik baru [pbName]. Yang paling berhak ada di atas.
Future<PbSuccessor?> showSuccessorSheet(
  BuildContext context, {
  required String pbName,
  required List<PbSuccessor> successors,
  String? selected,
}) => showModalBottomSheet<PbSuccessor>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  useRootNavigator: true,
  showDragHandle: true,
  builder: (context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Pemilik baru $pbName', style: YbText.display(size: 20)),
          const SizedBox(height: 4),
          Text(
            'Hanya yang sudah punya akun.',
            style: YbText.body(size: 14, color: YbColors.muted),
          ),
          const SizedBox(height: 12),
          YbGroup(
            look: YbCardLook.edged,
            children: [
              for (final s in successors)
                Semantics(
                  selected: s.id == selected,
                  child: YbListRow(
                    leading: YbAvatar(
                      s.initials,
                      size: 40,
                      photoPath: s.photoPath,
                    ),
                    title: s.name,
                    subtitle: switch (s.since) {
                      final since? =>
                        '${s.role.label} sejak ${formatLongDate(since)}',
                      null => s.role.label,
                    },
                    chevron: false,
                    trailing: s.id == selected
                        ? Icon(
                            Icons.check_circle_rounded,
                            color: YbColors.primary,
                          )
                        : null,
                    onTap: () => Navigator.of(context).pop(s),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  ),
);
