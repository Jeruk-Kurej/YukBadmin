import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../state/manage_providers.dart';

/// Lembar pilih PB: semua PB yang diurus akun ini beserta perannya, dan jalan
/// untuk mendaftarkan PB baru.
Future<void> showPbPicker(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useRootNavigator: true,
  showDragHandle: true,
  builder: (_) => const _PbPickerSheet(),
);

class _PbPickerSheet extends ConsumerStatefulWidget {
  const _PbPickerSheet();

  @override
  ConsumerState<_PbPickerSheet> createState() => _PbPickerSheetState();
}

class _PbPickerSheetState extends ConsumerState<_PbPickerSheet> {
  String? _loading;
  String? _error;

  Future<void> _open(String pbId) async {
    if (_loading != null) return;
    setState(() {
      _loading = pbId;
      _error = null;
    });
    final error = await ref.read(manageProvider.notifier).switchPb(pbId);
    if (!mounted) return;
    if (error == null) return Navigator.of(context).pop();
    setState(() {
      _loading = null;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pbs = ref.watch(myPbsProvider);
    final active = ref.watch(manageProvider.select((s) => s.pb?.id));
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('PB yang kamu urus', style: YbText.display(size: 20)),
            const SizedBox(height: 12),
            YbGroup(
              look: YbCardLook.edged,
              children: [
                for (final p in pbs)
                  Semantics(
                    selected: p.id == active,
                    child: YbListRow(
                      title: p.name,
                      subtitle: p.roleLabel,
                      chevron: false,
                      onTap: () => p.id == active
                          ? Navigator.of(context).pop()
                          : _open(p.id),
                      trailing: p.id == _loading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : p.id == active
                          ? Icon(
                              Icons.check_circle_rounded,
                              color: YbColors.primary,
                            )
                          : null,
                    ),
                  ),
              ],
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 8),
              Text(error, style: YbText.body(size: 13, color: YbColors.error)),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () {
                final router = GoRouter.of(context);
                Navigator.of(context).pop();
                router.push('/daftar-pb?baru=1');
              },
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text('Daftarkan PB baru'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Penanda mode di kepala halaman pengurus: PB mana yang sedang dibuka,
/// dan bisa ditekan untuk menggantinya. Di atas latar biru malam.
class PbModeLine extends ConsumerWidget {
  const PbModeLine({super.key, this.showName = true, this.detail});

  /// False kalau nama PB sudah jadi judul di atasnya.
  final bool showName;

  /// Keterangan tambahan di bawahnya, misalnya jumlah member.
  final String? detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pb = ref.watch(manageProvider.select((s) => s.pb));
    final owner = ref
        .watch(myPbsProvider)
        .where((p) => p.id == pb?.id)
        .firstOrNull
        ?.owner;
    final label = showName
        ? 'Mode Pengurus · ${pb?.name ?? '-'}'
        : 'Mode Pengurus · ${owner == false ? 'Pengurus' : 'Pemilik'}';
    final soft = YbColors.onNight.withValues(alpha: 0.75);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          child: Tooltip(
            message: 'Ganti PB',
            child: InkWell(
              onTap: () => showPbPicker(context),
              borderRadius: BorderRadius.circular(YbRadius.sm),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        style: YbText.body(
                          size: 14,
                          weight: FontWeight.w600,
                          color: YbColors.onNight,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Icon(Icons.arrow_drop_down_rounded, color: YbColors.accent),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (detail != null)
          Text(detail!, style: YbText.body(size: 13, color: soft)),
      ],
    );
  }
}
