import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/court_art.dart';
import '../../../core/widgets/covers.dart' show PbCover;
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/half_sheet.dart' show YbSheetTitle;
import '../../../core/widgets/yb_widgets.dart';
import '../../pb/data/pb_models.dart' show Pb;
import '../../pb/pages/pb_card.dart' show pbBandShade;
import '../../pb/state/providers.dart' show pbListProvider;
import '../state/manage_providers.dart';
import 'manage_widgets.dart' show FieldError;

/// Lembar pilih PB: semua PB yang diurus akun ini beserta perannya, dan jalan
/// untuk mendaftarkan PB baru.
Future<void> showPbPicker(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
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
    final active = ref.watch(manageProvider.select((s) => s.pb));
    final known = {
      for (final pb in ref.watch(pbListProvider).value ?? const <Pb>[])
        pb.id: pb,
      ?active?.id: active,
    };
    // Perannya disebut hanya kalau tidak semuanya milik sendiri.
    final mixed = pbs.any((p) => !p.owner);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const YbSheetTitle('PB yang kamu urus'),
            const SizedBox(height: 10),
            for (final p in pbs) ...[
              _PbCard(
                name: p.name,
                pb: known[p.id],
                role: mixed ? p.roleLabel : null,
                active: p.id == active?.id,
                loading: p.id == _loading,
                onTap: () => p.id == active?.id
                    ? Navigator.of(context).pop()
                    : _open(p.id),
              ),
              const SizedBox(height: 10),
            ],
            if (_error case final error?) FieldError(error),
            YbGroup(
              children: [
                YbListRow(
                  icon: Icons.add_rounded,
                  title: 'Daftarkan PB baru',
                  onTap: () {
                    final router = GoRouter.of(context);
                    Navigator.of(context).pop();
                    router.push('/daftar-pb?baru=1');
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Satu PB di lembar pilihannya: sampulnya dengan nama di atasnya.
class _PbCard extends StatelessWidget {
  const _PbCard({
    required this.name,
    required this.pb,
    required this.role,
    required this.active,
    required this.loading,
    required this.onTap,
  });

  final String name;

  /// Null kalau datanya belum dimuat: sampulnya lapangan biasa.
  final Pb? pb;
  final String? role;
  final bool active;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: active,
    child: Material(
      color: YbBrand.courtDeep,
      borderRadius: BorderRadius.circular(YbRadius.md),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: ExcludeSemantics(
              child: pb == null
                  ? CourtArt(seed: name.length, showLamps: false)
                  : PbCover(pb: pb!, showLamps: false),
            ),
          ),
          Positioned.fill(child: DecoratedBox(decoration: pbBandShade())),
          InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 86),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          YbFitText(
                            name,
                            minSize: 20,
                            maxLines: 2,
                            style: YbText.score(size: 27, color: Colors.white),
                          ),
                          if (role case final role?)
                            Text(
                              role,
                              style: YbText.body(size: 13, color: Colors.white),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (loading)
                      const YbLoading(radius: 10, color: Colors.white)
                    else if (active)
                      const Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Nama PB yang sedang dibuka dengan tanda panah: ditekan untuk ganti PB.
/// Satu-satunya tanda ganti PB di tiap layar. Di atas latar biru malam.
class PbSwitcher extends ConsumerWidget {
  const PbSwitcher({super.key, this.heading = false});

  /// Jadi judul halaman di Beranda. Di tab lain berdiri kecil di bawah judul.
  final bool heading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(manageProvider.select((s) => s.pb?.name)) ?? '-';
    return Semantics(
      header: heading,
      button: true,
      hint: 'Ganti PB',
      child: Tooltip(
        message: 'Ganti PB',
        excludeFromSemantics: true,
        child: InkWell(
          onTap: () => showPbPicker(context),
          borderRadius: BorderRadius.circular(YbRadius.sm),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: ybMinTap),
            child: Row(
              // Di bawah judul tab: menempel ke judulnya, sisa bidang sentuh
              // di bawahnya.
              crossAxisAlignment: heading
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: YbFitText(
                    name,
                    style: heading
                        ? YbText.display(size: 24, color: YbColors.onNight)
                        : YbText.body(
                            size: 14,
                            weight: FontWeight.w600,
                            color: YbColors.onNight,
                          ),
                    minSize: heading ? 18 : 13,
                    maxLines: heading ? 3 : 2,
                  ),
                ),
                SizedBox(width: heading ? 4 : 0),
                Icon(
                  Icons.arrow_drop_down_rounded,
                  size: heading ? 28 : 24,
                  color: YbColors.accent,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
