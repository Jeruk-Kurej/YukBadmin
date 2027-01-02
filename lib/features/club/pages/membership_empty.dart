import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/offline.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../state/club_providers.dart';

/// Pembungkus keadaan kosong yang isinya bergantung pada PB-ku. Selama
/// keanggotaan masih diambil tampil pemuat, dan kalau gagal tampil ajakan
/// mencoba lagi, supaya app tidak menyebut "belum ada" padahal belum tahu.
class MembershipEmpty extends ConsumerWidget {
  const MembershipEmpty({super.key, required this.child});

  /// Keadaan kosong yang sebenarnya.
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      switch (ref.watch(membershipLoadProvider)) {
        MembershipLoad.ready => child,
        MembershipLoad.loading => const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: YbLoading()),
        ),
        MembershipLoad.failed => YbOffline(
          onRetry: () => ref.read(membershipProvider.notifier).reload(),
        ),
      };
}
