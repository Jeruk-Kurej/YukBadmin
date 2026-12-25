import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/ask_server.dart' show RequestFailure;
import '../../manage/pages/manage_widgets.dart' show FieldError, LabeledField;
import '../data/moderation.dart';

typedef ModerationSend = Future<void> Function(
  SuspendReason? reason,
  String? text,
);

/// Lembar laporan, nonaktifkan, dan tinjau ulang: pilihan alasan (kalau
/// [reasons]) dan satu isian. Baru tertutup setelah terkirim, jadi tulisan
/// tidak hilang saat koneksi putus. Mengembalikan true kalau terkirim.
Future<bool> showModerationSheet(
  BuildContext context, {
  required String title,
  required String message,
  required String label,
  required String hint,
  required String action,
  required ModerationSend onSend,
  bool reasons = false,
  bool destructive = false,
  int maxLength = 300,
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      // Menarik lembar turun menutupnya tanpa bertanya (lihat DiscardGuard).
      enableDrag: false,
      builder: (_) => _ModerationSheet(
        title: title,
        message: message,
        label: label,
        hint: hint,
        action: action,
        onSend: onSend,
        reasons: reasons,
        destructive: destructive,
        maxLength: maxLength,
      ),
    ) ??
    false;

class _ModerationSheet extends StatefulWidget {
  const _ModerationSheet({
    required this.title,
    required this.message,
    required this.label,
    required this.hint,
    required this.action,
    required this.onSend,
    required this.reasons,
    required this.destructive,
    required this.maxLength,
  });

  final String title;
  final String message;
  final String label;
  final String hint;
  final String action;
  final ModerationSend onSend;
  final bool reasons;
  final bool destructive;
  final int maxLength;

  @override
  State<_ModerationSheet> createState() => _ModerationSheetState();
}

class _ModerationSheetState extends State<_ModerationSheet> {
  final _text = TextEditingController();
  SuspendReason? _reason;
  bool _busy = false;
  String? _reasonError;
  String? _textError;
  String? _error;

  /// Isian wajib untuk tinjau ulang dan untuk "Alasan lain".
  bool get _needsText => !widget.reasons || _reason == SuspendReason.lain;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    setState(() {
      _error = null;
      _reasonError = widget.reasons && _reason == null
          ? 'Pilih alasannya dulu.'
          : null;
      _textError = _needsText && text.isEmpty ? 'Tulis dulu ya.' : null;
    });
    if (_reasonError != null || _textError != null) return;
    setState(() => _busy = true);
    try {
      await widget.onSend(_reason, text.isEmpty ? null : text);
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is RequestFailure
            ? e.message
            : 'Belum terkirim. Periksa koneksimu, lalu coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => DiscardGuard(
    dirty: _text.text.trim().isNotEmpty || _reason != null,
    busy: _busy,
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          20,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(widget.title, style: YbText.display(size: 20)),
            ),
            const SizedBox(height: 4),
            Text(
              widget.message,
              style: YbText.body(size: 14, color: YbColors.muted),
            ),
            const SizedBox(height: 14),
            if (widget.reasons) ...[
              YbGroup(
                children: [
                  for (final r in SuspendReason.values)
                    Semantics(
                      selected: r == _reason,
                      child: YbListRow(
                        title: r.label,
                        chevron: false,
                        trailing: Icon(
                          r == _reason
                              ? Icons.check_circle_rounded
                              : Icons.circle_outlined,
                          color: r == _reason
                              ? YbColors.primary
                              : YbColors.muted,
                        ),
                        onTap: _busy
                            ? null
                            : () => setState(() {
                                _reason = r;
                                _reasonError = null;
                              }),
                      ),
                    ),
                ],
              ),
              if (_reasonError case final error?) FieldError(error),
              const SizedBox(height: 16),
            ],
            LabeledField(
              label: widget.label,
              optional: !_needsText,
              child: TextField(
                controller: _text,
                enabled: !_busy,
                minLines: 3,
                maxLines: 6,
                maxLength: widget.maxLength,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() => _textError = null),
                decoration: InputDecoration(
                  hintText: widget.hint,
                  errorText: _textError,
                ),
              ),
            ),
            if (_error case final error?) FieldError(error),
            FilledButton(
              style: widget.destructive
                  ? FilledButton.styleFrom(
                      backgroundColor: YbColors.error,
                      foregroundColor: YbColors.surface,
                    )
                  : null,
              onPressed: _busy ? null : _send,
              child: Text(_busy ? 'Mengirim…' : widget.action),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
              child: const Text('Batal'),
            ),
          ],
        ),
      ),
    ),
  );
}
