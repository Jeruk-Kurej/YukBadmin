import 'package:flutter/material.dart';

import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/time_wheel.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../gear/data/opening_hours.dart';
import '../../manage/pages/manage_widgets.dart' show FieldError;

/// Jam buka di formulir toko, dengan pola yang umum seperti memasang alarm:
/// pilih hari buka, lalu satu jam buka dan jam tutup untuk semuanya. Toko
/// yang jamnya berbeda tiap hari bisa membuka daftar per hari.
class OpeningHoursField extends StatefulWidget {
  const OpeningHoursField({
    super.key,
    required this.value,
    required this.onChanged,
    this.errorText,
  });

  final OpeningHours value;
  final ValueChanged<OpeningHours> onChanged;
  final String? errorText;

  @override
  State<OpeningHoursField> createState() => _OpeningHoursFieldState();
}

class _OpeningHoursFieldState extends State<OpeningHoursField> {
  /// Null: mengikuti isi (daftar per hari kalau jamnya sudah berbeda).
  bool? _perDay;

  OpeningHours get _value => widget.value;

  /// Jam hari buka pertama, atau jam awal kalau semua tutup.
  DayHours get _shared =>
      _value.days.firstWhere((d) => d != null, orElse: () => null) ??
      OpeningHours.starter.days.first!;

  Future<int?> _wheel(String title, int initial) =>
      showYbTimeWheel(context, title: title, initialMinutes: initial);

  DayHours _with(DayHours day, int minutes, {required bool open}) => open
      ? DayHours(open: minutes, close: day.close)
      : DayHours(open: day.open, close: minutes);

  Future<void> _pickDay(int i, {required bool open}) async {
    final day = _value.days[i]!;
    final minutes = await _wheel(
      '${open ? 'Buka' : 'Tutup'} ${dayNames[i]}',
      open ? day.open : day.close,
    );
    if (minutes == null) return;
    widget.onChanged(_value.withDay(i, _with(day, minutes, open: open)));
  }

  /// Jam bersama: berlaku untuk semua hari yang buka.
  Future<void> _pickShared({required bool open}) async {
    final shared = _shared;
    final minutes = await _wheel(
      open ? 'Jam buka' : 'Jam tutup',
      open ? shared.open : shared.close,
    );
    if (minutes == null) return;
    final next = _with(shared, minutes, open: open);
    widget.onChanged(
      OpeningHours([for (final d in _value.days) d == null ? null : next]),
    );
  }

  void _toggle(int i, bool open) =>
      widget.onChanged(_value.withDay(i, open ? _shared : null));

  /// Menyalin jam hari buka pertama ke semua hari yang buka, lalu kembali ke
  /// tampilan ringkas.
  void _useShared() {
    final shared = _shared;
    widget.onChanged(
      OpeningHours([for (final d in _value.days) d == null ? null : shared]),
    );
    setState(() => _perDay = false);
  }

  @override
  Widget build(BuildContext context) {
    final open = _value.days.nonNulls.toList();
    final perDay = _perDay ?? open.toSet().length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (perDay)
          YbGroup(
            children: [
              for (final (i, day) in _value.days.indexed)
                _DayRow(
                  name: dayNames[i],
                  hours: day,
                  onOpen: () => _pickDay(i, open: true),
                  onClose: () => _pickDay(i, open: false),
                  onToggle: (v) => _toggle(i, v),
                ),
            ],
          )
        else ...[
          // Tujuh hari dalam satu baris, seperti pengulangan alarm.
          Row(
            children: [
              for (final (i, day) in _value.days.indexed) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: _DayToggle(
                    label: dayNames[i].substring(0, 3),
                    selected: day != null,
                    onTap: () => _toggle(i, day == null),
                  ),
                ),
              ],
            ],
          ),
          if (open.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _SharedTime(
                    key: const ValueKey('buka-semua'),
                    label: 'Jam buka',
                    minutes: _shared.open,
                    onTap: () => _pickShared(open: true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _SharedTime(
                    key: const ValueKey('tutup-semua'),
                    label: 'Jam tutup',
                    minutes: _shared.close,
                    onTap: () => _pickShared(open: false),
                  ),
                ),
              ],
            ),
          ],
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            // Tulisannya lurus dengan tepi kolom lain.
            style: TextButton.styleFrom(
              padding: const EdgeInsets.only(right: 12),
            ),
            onPressed: perDay
                ? (open.isEmpty ? null : _useShared)
                : () => setState(() => _perDay = true),
            child: Text(
              perDay
                  ? 'Samakan jam semua hari buka'
                  : 'Atur jam berbeda per hari',
            ),
          ),
        ),
        if (widget.errorText != null) FieldError(widget.errorText!),
      ],
    );
  }
}

/// Tombol satu hari: terisi limau kalau toko buka hari itu.
class _DayToggle extends StatelessWidget {
  const _DayToggle({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? YbColors.accent : YbColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(YbRadius.sm),
          side: BorderSide(color: selected ? YbDepth.popEdge : YbColors.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: ybIos ? 46 : ybMinTap,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: YbText.body(
                    size: 13,
                    weight: FontWeight.w700,
                    color: selected ? YbColors.onAccent : YbColors.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Kotak jam berlabel untuk jam yang berlaku di semua hari buka.
class _SharedTime extends StatelessWidget {
  const _SharedTime({
    super.key,
    required this.label,
    required this.minutes,
    required this.onTap,
  });

  final String label;
  final int minutes;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return YbCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: YbText.body(size: 13, color: YbColors.muted)),
          Text(
            formatClock(minutes),
            style: YbText.body(size: 20, weight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Satu hari: nama dan sakelar buka di baris atas; kalau buka, dua tombol
/// jam (buka dan tutup) di bawahnya, seperti jadwal tidur di iOS.
class _DayRow extends StatelessWidget {
  const _DayRow({
    required this.name,
    required this.hours,
    required this.onOpen,
    required this.onClose,
    required this.onToggle,
  });

  final String name;
  final DayHours? hours;
  final VoidCallback onOpen;
  final VoidCallback onClose;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final h = hours;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: YbText.body(size: 16, weight: FontWeight.w600),
                ),
              ),
              if (h == null)
                Text(
                  'Tutup',
                  style: YbText.body(size: 14, color: YbColors.muted),
                ),
              MergeSemantics(
                child: Semantics(
                  label: '$name buka',
                  child: YbSwitch(value: h != null, onChanged: onToggle),
                ),
              ),
            ],
          ),
          if (h != null)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                _TimeButton(
                  key: ValueKey('buka-$name'),
                  label: 'Jam buka $name',
                  minutes: h.open,
                  onTap: onOpen,
                ),
                Text(
                  'sampai',
                  style: YbText.body(size: 14, color: YbColors.muted),
                ),
                _TimeButton(
                  key: ValueKey('tutup-$name'),
                  label: 'Jam tutup $name',
                  minutes: h.close,
                  onTap: onClose,
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Tombol jam berbentuk pil, membuka pemilih jam.
class _TimeButton extends StatelessWidget {
  const _TimeButton({
    super.key,
    required this.label,
    required this.minutes,
    required this.onTap,
  });

  final String label;
  final int minutes;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = formatClock(minutes);
    return Semantics(
      button: true,
      label: '$label, $text',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: YbColors.primarySoft,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: ybMinTap, minWidth: 72),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Center(
                widthFactor: 1,
                child: Text(
                  text,
                  style: YbText.body(
                    size: 16,
                    weight: FontWeight.w600,
                    color: YbColors.primary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
