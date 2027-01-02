import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_widgets.dart' show YbLoading;
import '../../pb/state/providers.dart' show mapTilesEnabledProvider;

/// Gambar peta OpenStreetMap, dipasang di dalam `FlutterMap` bersama
/// [OsmCredit].
class OsmTiles extends ConsumerWidget {
  const OsmTiles({super.key, this.onError});

  /// Gambarnya tidak termuat, biasanya karena tidak ada internet.
  final VoidCallback? onError;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      !ref.watch(mapTilesEnabledProvider)
      ? const SizedBox.shrink()
      : TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.oheb.yukbadmin',
          errorTileCallback: (_, _, _) => onError?.call(),
        );
}

/// Atribusi untuk [OsmTiles]. Sekecil mungkin, tapi jangan dihapus atau
/// disembunyikan: itu syarat memakai gambar petanya, dan yang melanggar bisa
/// diblokir. Warnanya tetap karena gambar petanya selalu terang.
class OsmCredit extends StatelessWidget {
  const OsmCredit({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Text(
      '© OpenStreetMap',
      style: YbText.body(size: 10, color: YbPalette.light.muted).copyWith(
        shadows: [
          for (final side in const [Offset(-1, 0), Offset(1, 0)])
            Shadow(color: YbPalette.light.surface, offset: side, blurRadius: 2),
        ],
      ),
    ),
  );
}

/// Titik biru di lokasi pemain.
class HerePin extends StatelessWidget {
  const HerePin({super.key});

  static const size = 24.0;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: 'Lokasimu',
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: YbColors.primary,
        shape: BoxShape.circle,
        border: Border.all(color: YbColors.surface, width: 4),
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 6)],
      ),
    ),
  );
}

/// Tombol putih bersudut yang mengambang di sudut peta.
class MapButton extends StatelessWidget {
  const MapButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.busy = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: busy ? null : onPressed,
    style: IconButton.styleFrom(
      backgroundColor: YbColors.surface,
      disabledBackgroundColor: YbColors.surface,
      side: YbDepth.hairline,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(YbRadius.md),
      ),
      fixedSize: const Size.square(48),
    ),
    icon: busy
        ? const YbLoading(radius: 9)
        : Icon(icon, size: 22, color: YbColors.ink),
  );
}
