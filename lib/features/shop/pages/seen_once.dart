import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/stats_models.dart';
import '../state/stats_providers.dart';

/// Mencatat tayangan produk saat widget ini pertama kali dibangun. Daftar
/// yang dibangun malas hanya mencatat kartu yang benar-benar dibuat, dan
/// [StatsRecorder.seen] membuang pasangan produk dan sumber yang sama.
class SeenOnce extends ConsumerStatefulWidget {
  const SeenOnce({
    super.key,
    required this.productId,
    required this.source,
    required this.child,
  });

  final String productId;
  final StatSource source;
  final Widget child;

  @override
  ConsumerState<SeenOnce> createState() => _SeenOnceState();
}

class _SeenOnceState extends ConsumerState<SeenOnce> {
  @override
  void initState() {
    super.initState();
    ref.read(statsRecorderProvider).seen(widget.productId, widget.source);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
