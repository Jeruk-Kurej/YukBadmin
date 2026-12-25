import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/delete_button.dart' show YbDeleteButton;
import '../../../core/widgets/fit_text.dart' show YbFitText;
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/ask_server.dart' show RequestFailure;
import '../../manage/data/manage_models.dart' show formatLongDate;
import '../../manage/pages/manage_widgets.dart'
    show FieldError, LabeledField, PbNumbers;
import 'moderation_widgets.dart';

/// Kerangka Hapus PB dan Hapus toko: apa yang dihapus, apa yang hilang, apa
/// yang terjadi selama masa batal, lalu namanya diketik sebelum tombolnya
/// menyala.
class ClosePage extends StatefulWidget {
  const ClosePage({
    super.key,
    required this.title,
    required this.name,
    required this.place,
    required this.avatar,
    required this.numbers,
    required this.gone,
    required this.kept,
    required this.now,
    required this.until,
    required this.nameLabel,
    required this.onClose,
    this.before = const [],
    this.blocked = false,
  });

  /// Judul halaman dan tulisan tombolnya, misalnya "Hapus PB".
  final String title;
  final String name;
  final String place;
  final Widget avatar;
  final List<(String, String)> numbers;
  final List<DataRowText> gone;
  final List<DataRowText> kept;

  /// Yang langsung terjadi begitu tombolnya ditekan.
  final String now;

  /// Kapan masa batalnya habis kalau dihapus sekarang.
  final DateTime until;
  final String nameLabel;

  /// Dipanggil saat tombolnya ditekan; halaman ditutup pemanggil.
  final Future<void> Function() onClose;

  /// Kartu di atas penjelasan, misalnya jalan lain selain menghapus.
  final List<Widget> before;

  /// Ada yang harus dibereskan dulu.
  final bool blocked;

  @override
  State<ClosePage> createState() => _ClosePageState();
}

class _ClosePageState extends State<ClosePage> {
  final _typed = TextEditingController();
  bool _busy = false;
  String? _error;

  static String _plain(String s) =>
      s.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  bool get _match => _plain(_typed.text) == _plain(widget.name);

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onClose();
    } on Object catch (e) {
      _error = e is RequestFailure
          ? e.message
          : 'Belum terhapus. Coba lagi sebentar lagi.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: widget.title,
          bottom: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ExcludeSemantics(child: widget.avatar),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        YbFitText(
                          widget.name,
                          style: YbText.display(
                            size: 19,
                            color: YbColors.onNight,
                          ),
                          minSize: 16,
                          maxLines: 2,
                        ),
                        Text(
                          widget.place,
                          style: YbText.body(
                            size: 14,
                            color: YbColors.onNight.withValues(alpha: 0.78),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              PbNumbers(widget.numbers),
            ],
          ),
        ),
        body: Builder(
          builder: (context) => ListView(
            padding: EdgeInsets.fromLTRB(16, 8, 16, ybScrollBottom(context)),
            children: [
              for (final card in widget.before) ...[
                card,
                const SizedBox(height: 28),
              ],
              const YbSectionTitle('Yang terjadi'),
              const SizedBox(height: 10),
              YbGroup(
                children: [
                  YbListRow(
                    icon: Icons.visibility_off_outlined,
                    title: 'Sekarang',
                    subtitle: widget.now,
                    subtitleMaxLines: null,
                  ),
                  YbListRow(
                    icon: Icons.undo_rounded,
                    title: 'Sampai ${formatLongDate(widget.until)}',
                    subtitle: 'Masih bisa kamu batalkan.',
                    subtitleMaxLines: null,
                  ),
                  const YbListRow(
                    icon: YbDeleteButton.icon,
                    iconTone: YbTagTone.error,
                    title: 'Sesudah itu',
                    subtitle: 'Hilang permanen.',
                    subtitleMaxLines: null,
                  ),
                ],
              ),
              const SizedBox(height: 28),
              const YbSectionTitle('Datanya'),
              const SizedBox(height: 10),
              GoneAndKept(gone: widget.gone, kept: widget.kept),
              const SizedBox(height: 28),
              if (!widget.blocked)
                LabeledField(
                  label: widget.nameLabel,
                  helper: 'Ketik: ${widget.name}',
                  child: TextField(
                    controller: _typed,
                    enabled: !_busy,
                    autocorrect: false,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: FieldError(error),
                ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  foregroundColor: YbColors.error,
                  side: _busy || widget.blocked || !_match
                      ? null
                      : BorderSide(color: YbColors.error),
                ),
                onPressed: _busy || widget.blocked || !_match ? null : _close,
                icon: _busy
                    ? const YbLoading(radius: 9)
                    : const Icon(YbDeleteButton.icon, size: 20),
                label: Text(_busy ? 'Menghapus…' : widget.title),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
