import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/file_share.dart';
import '../../core/data/spreadsheet.dart';
import '../../core/widgets/fit_text.dart';
import '../../core/widgets/yb_brand.dart' show YbNightHeader, YbNightLayout;
import '../../core/widgets/yb_widgets.dart';
import '../manage/pages/manage_widgets.dart'
    show BottomActionBar, YbGlassBottomLayout;
import '../manage/state/manage_providers.dart';
import 'pb_plus_paywall.dart';
import 'pb_plus_providers.dart';

/// Kerangka halaman fitur PB Plus: isi asli untuk PB Plus, paywall penuh
/// untuk PB Gratis.
class PlusFeatureScaffold extends ConsumerWidget {
  const PlusFeatureScaffold({
    super.key,
    required this.title,
    required this.scene,
    required this.content,
    this.bar,
  });

  final String title;

  /// Adegan paywall yang dibuka pertama untuk PB Gratis.
  final PlusScene scene;
  final Widget Function(BuildContext) content;

  /// Tombol di bawah layar, hanya untuk PB Plus.
  final Widget? bar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(pbPlusStatusProvider);
    final plus = async.value?.plus == true;
    final Widget body;
    if (async.isLoading && !async.hasValue) {
      body = const YbLoading();
    } else if (async.hasError && !async.hasValue) {
      body = YbEmptyState(
        look: YbCardLook.edged,
        icon: Icons.cloud_off_outlined,
        title: 'Paket belum bisa dimuat',
        message: 'Periksa koneksimu, lalu coba lagi.',
        actionLabel: 'Coba lagi',
        onAction: () => ref.invalidate(pbPlusStatusProvider),
      );
    } else if (plus) {
      body = content(context);
    } else {
      return PlusPaywall(scene: scene, status: async.value);
    }
    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(title: title),
        body: YbGlassBottomLayout(
          bar: plus ? bar : null,
          // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
          body: Builder(
            builder: (context) => ListView(
              padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
              children: [body],
            ),
          ),
        ),
      ),
    );
  }
}

/// Pengingat lewat app: penawarannya untuk PB Gratis, cara memakainya untuk
/// PB Plus. Mengaturnya sendiri di iuran tiap sesi.
class AutoReminderPage extends StatelessWidget {
  const AutoReminderPage({super.key});

  @override
  Widget build(BuildContext context) => PlusFeatureScaffold(
    title: 'Pengingat otomatis',
    scene: PlusScene.pengingat,
    content: (context) => YbEmptyState(
      look: YbCardLook.edged,
      icon: Icons.notifications_active_outlined,
      title: 'Pengingat otomatis sudah aktif',
      message:
          'Buka iuran satu sesi, tekan Ingatkan, lalu pilih tanggal dan '
          'jamnya. Berhenti sendiri begitu lunas.',
      actionLabel: 'Buka Iuran',
      onAction: () => context.go('/kelola/iuran'),
    ),
  );
}

/// Dua cara membawa laporan keluar dari app: disalin sebagai tabel, atau jadi
/// berkas Excel lewat lembar bagikan HP.
class ReportBar extends ConsumerStatefulWidget {
  const ReportBar({super.key, required this.title, required this.sheets});

  /// Awal nama berkasnya, misalnya "Laporan kas".
  final String title;

  /// Dibuat saat tombolnya ditekan. Lembar pertama yang disalin.
  final List<SheetTable> Function() sheets;

  @override
  ConsumerState<ReportBar> createState() => _ReportBarState();
}

class _ReportBarState extends ConsumerState<ReportBar> {
  final _export = GlobalKey();
  bool _busy = false;

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _copy() async {
    await Clipboard.setData(
      ClipboardData(text: tableText(widget.sheets().first)),
    );
    if (mounted) _say('Tabel disalin. Tempel di Google Sheets atau Excel.');
  }

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    final box = _export.currentContext!.findRenderObject()! as RenderBox;
    final pb = ref.read(manageProvider).pb?.name ?? '';
    final today = sheetDate(ref.read(nowProvider)());
    try {
      await ref.read(fileSharerProvider)(
        xlsxBytes(widget.sheets()),
        name: safeFileName('${widget.title} $pb $today', 'xlsx'),
        origin: box.localToGlobal(Offset.zero) & box.size,
      );
    } on Object {
      if (mounted) {
        _say('Berkas Excel belum bisa dibuat. Coba lagi, atau pakai Salin.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => BottomActionBar(
    children: [
      Expanded(
        flex: 2,
        child: OutlinedButton.icon(
          onPressed: _copy,
          icon: const Icon(Icons.copy_rounded, size: 20),
          label: const YbFitLabel('Salin'),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        key: _export,
        flex: 3,
        child: FilledButton.icon(
          onPressed: _share,
          icon: const Icon(Icons.table_view_outlined, size: 20),
          label: const YbFitLabel('Ekspor Excel'),
        ),
      ),
    ],
  );
}
