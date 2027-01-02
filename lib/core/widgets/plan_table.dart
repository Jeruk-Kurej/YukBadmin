import 'package:flutter/material.dart';

import '../../app/theme.dart';
import 'fit_text.dart' show YbFitLabel, YbFitText, ybCompact;

/// Isi sel tabel paket yang berarti "termasuk". Null berarti tidak termasuk,
/// sisanya ditulis apa adanya.
const planYes = 'ada';

/// Satu lajur [PlanTable]: nama paket dan, kalau perlu, harganya.
typedef PlanColumn = ({String name, String? price});

/// Satu baris [PlanTable], dengan satu isi untuk tiap lajur.
typedef PlanRow = ({String label, List<String?> values});

/// Tabel beda paket, hanya yang memang berbeda. Lajur terakhir (paket paling
/// lengkap) biru malam dari atas ke bawah supaya isinya mudah diikuti.
class PlanTable extends StatelessWidget {
  const PlanTable({super.key, required this.columns, required this.rows});

  final List<PlanColumn> columns;
  final List<PlanRow> rows;

  @override
  Widget build(BuildContext context) {
    final compact = ybCompact(context);
    final width = columns.length > 2
        ? (compact ? 54.0 : 62.0)
        : (compact ? 76.0 : 88.0);
    final last = columns.length - 1;
    return Stack(
      children: [
        Positioned(
          right: 0,
          top: 0,
          bottom: 0,
          width: width,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: YbColors.isDark ? YbBrand.nightGlow : YbColors.night,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        Column(
          children: [
            Row(
              children: [
                const Spacer(),
                for (final (i, c) in columns.indexed)
                  SizedBox(
                    width: width,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 9, 4, 8),
                      child: Column(
                        children: [
                          YbFitLabel(
                            c.name,
                            style: YbText.body(
                              size: 13,
                              weight: FontWeight.w700,
                              color: i == last
                                  ? c.price == null
                                        ? YbColors.accent
                                        : YbColors.onNight
                                  : YbColors.ink,
                            ),
                          ),
                          if (c.price case final price?)
                            YbFitLabel(
                              price,
                              style: YbText.score(
                                size: 22,
                                color: i == last
                                    ? YbColors.accent
                                    : YbColors.ink,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            for (final r in rows)
              Semantics(
                container: true,
                label:
                    '${r.label}. '
                    '${[for (final (i, c) in columns.indexed) '${c.name}: ${r.values[i] ?? 'tidak ada'}.'].join(' ')}',
                excludeSemantics: true,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: YbColors.isDark
                            ? YbColors.control
                            : YbColors.line,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(0, 11, 8, 11),
                          child: YbFitText(
                            r.label,
                            minSize: 11,
                            maxLines: 5,
                            style: YbText.body(
                              size: columns.length > 2 ? 13 : 14,
                            ),
                          ),
                        ),
                      ),
                      for (final (i, value) in r.values.indexed)
                        SizedBox(
                          width: width,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Center(
                              child: _value(value, onNight: i == last),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _value(String? value, {required bool onNight}) {
    final style = YbText.body(
      size: 13,
      weight: FontWeight.w600,
      color: onNight ? YbColors.onNight : YbColors.ink,
    );
    return switch (value) {
      null => Text('–', style: style),
      planYes => Icon(
        Icons.check_rounded,
        size: 20,
        color: onNight ? YbColors.accent : YbColors.success,
      ),
      // Kata yang tidak muat mengecil, tidak patah.
      final text when text.contains(' ') => YbFitText(
        text,
        maxLines: 2,
        minSize: 10,
        textAlign: TextAlign.center,
        style: style,
      ),
      final text => YbFitLabel(text, style: style),
    };
  }
}
