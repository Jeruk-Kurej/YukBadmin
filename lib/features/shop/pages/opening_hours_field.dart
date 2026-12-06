import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/time_wheel.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../gear/data/opening_hours.dart';
import '../../manage/pages/manage_widgets.dart' show FieldError;

/// Jam buka per hari di formulir toko. Tiap hari punya sakelar buka/tutup
/// dan dua tombol jam yang membuka roda jam gaya iOS.
class OpeningHoursField extends StatelessWidget {
  const OpeningHoursField({
    super.key,
    required this.value,
    required this.onChanged,
    this.errorText,
  });

  final OpeningHours value;
  final ValueChanged<OpeningHours> onChanged;
  final String? errorText;

  Future<void> _pick(BuildContext context, int i, {required bool open}) async {
    final day = value.days[i]!;
    final minutes = await showYbTimeWheel(
      context,
      title: '${open ? 'Buka' : 'Tutup'} ${dayNames[i]}',
      initialMinutes: open ? day.open : day.close,
    );
    if (minutes == null) return;
    onChanged(
      value.withDay(
        i,
        open
            ? DayHours(open: minutes, close: day.close)
            : DayHours(open: day.open, close: minutes),
      ),
    );
  }

  /// Menyalin jam hari buka pertama ke semua hari yang buka.
  void _copyFirst() {
    final first = value.days.firstWhere((d) => d != null)!;
    onChanged(
      OpeningHours([for (final d in value.days) d == null ? null : first]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final anyOpen = value.days.any((d) => d != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        YbGroup(
          children: [
            for (final (i, day) in value.days.indexed)
              _DayRow(
                name: dayNames[i],
                hours: day,
                onOpen: () => _pick(context, i, open: true),
                onClose: () => _pick(context, i, open: false),
                onToggle: (open) => onChanged(
                  value.withDay(
                    i,
                    open
                        ? (value.days.firstWhere(
                                (d) => d != null,
                                orElse: () => null,
                              ) ??
                              OpeningHours.starter.days.first)
                        : null,
                  ),
                ),
              ),
          ],
        ),
        if (anyOpen)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _copyFirst,
              icon: const Icon(Icons.copy_all_outlined, size: 18),
              label: const Text('Samakan jam semua hari buka'),
            ),
          ),
        if (errorText != null) FieldError(errorText!),
      ],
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
              Semantics(
                label: '$name buka',
                child: Switch.adaptive(value: h != null, onChanged: onToggle),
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

/// Tombol jam berbentuk pil, membuka roda jam iOS.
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
      child: Material(
        color: YbColors.primarySoft,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40, minWidth: 72),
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
