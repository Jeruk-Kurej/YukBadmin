import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_widgets.dart';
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
  Widget build(BuildContext context, WidgetRef ref) => YbEmptyState(
    look: YbCardLook.edged,
    icon: Icons.sync_problem_outlined,
    title: 'Data PB belum termuat',
    message: 'Datanya belum bisa diambil dari server. Periksa koneksi internetmu, lalu coba lagi.',
    actionLabel: 'Coba lagi',
    onAction: () => ref.read(manageProvider.notifier).retrySync(),
  );
}
