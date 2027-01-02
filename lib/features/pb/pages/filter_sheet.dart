import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/half_sheet.dart' show YbSheetTitle;
import '../../../core/widgets/level_bar.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../location/data/player_location.dart' show kmChoices;
import '../../location/state/location_providers.dart';
import '../../manage/pages/manage_widgets.dart' show BottomActionBar;
import '../data/pb_models.dart';
import '../state/providers.dart';

/// P6 Filter (sheet).
Future<void> showFilterSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      // Sheet menutupi tab bar, bukan muncul di atasnya.
      useRootNavigator: true,
      showDragHandle: true,
      builder: (_) => const _FilterSheet(),
    );

class _FilterSheet extends ConsumerStatefulWidget {
  const _FilterSheet();

  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  late PbFilter _draft = ref.read(filterProvider);

  /// "20rb", "Rp0".
  static String _short(int fee) => fee < 1000
      ? formatRupiahShort(fee)
      : formatRupiahShort(fee).replaceFirst('Rp', '');

  Set<T> _toggled<T>(Set<T> set, T value) {
    final next = {...set};
    if (!next.add(value)) next.remove(value);
    return next;
  }

  /// Judul satu saringan, dengan isinya sekarang di kanan.
  Widget _label(String text, [Widget? now]) {
    final title = Semantics(
      header: true,
      child: Text(text, style: YbText.display(size: 18)),
    );
    if (now == null) return title;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      children: [title, now],
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(pbListProvider).value ?? const <Pb>[];
    final from = ref.watch(playerLocationProvider);
    // "5 km" dari tempat lama belum tentu ada isinya di tempat baru.
    ref.listen(
      playerLocationProvider,
      (_, _) => setState(() => _draft = _draft.copyWith(clearMaxKm: true)),
    );
    final distances = from == null
        ? const <int>[]
        : ({...kmChoices(all, from), ?_draft.maxKm}.toList()..sort());
    final matchCount = all.where((pb) => _draft.matches(pb, from)).length;

    return SafeArea(
      // Bar tombolnya sendiri yang mengisi sampai tepi bawah.
      bottom: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                children: [
                  const YbSheetTitle('Filter PB'),
                  const SizedBox(height: 4),
                  _label(
                    'Level',
                    Text(
                      levelsLabel(_draft.levels),
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                  ),
                  const SizedBox(height: 4),
                  YbLevelBar(
                    selected: _draft.levels,
                    onTap: (level) => setState(
                      () => _draft = _draft.copyWith(
                        levels: _toggled(_draft.levels, level),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (from == null || distances.isNotEmpty) ...[
                    _label('Jarak'),
                    if (from == null)
                      YbTextLink(
                        label: 'Isi lokasimu',
                        onPressed: () => context.push('/lokasi'),
                      )
                    else ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final km in [null, ...distances])
                            YbChoiceChip(
                              label: km == null ? 'Semua' : '$km km',
                              semanticLabel: km == null
                                  ? 'Semua jarak'
                                  : 'Paling jauh $km km',
                              selected: _draft.maxKm == km,
                              onTap: () => setState(
                                () => _draft = _draft.copyWith(
                                  maxKm: km,
                                  clearMaxKm: km == null,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 20),
                  ],
                  _label('Jenis member'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final type in MemberType.values)
                        YbChoiceChip(
                          label: switch (type) {
                            MemberType.tetap => 'Tetap',
                            MemberType.insidental => 'Insidental',
                          },
                          selected: _draft.memberType == type,
                          // Ditekan lagi: kembali ke semua jenis.
                          onTap: () => setState(
                            () => _draft = _draft.memberType == type
                                ? _draft.copyWith(clearMemberType: true)
                                : _draft.copyWith(memberType: type),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  _label(
                    'Biaya per sesi',
                    Text(
                      '${_short(_draft.minFee)} – ${_short(_draft.maxFee)}'
                      '${_draft.maxFee < PbFilter.feeCeiling ? '' : '+'}',
                      style: YbText.body(size: 13, weight: FontWeight.w600),
                    ),
                  ),
                  RangeSlider(
                    min: PbFilter.feeFloor.toDouble(),
                    max: PbFilter.feeCeiling.toDouble(),
                    divisions: PbFilter.feeCeiling ~/ 25000,
                    values: RangeValues(
                      _draft.minFee.toDouble(),
                      _draft.maxFee.toDouble(),
                    ),
                    onChanged: (v) => setState(
                      () => _draft = _draft.copyWith(
                        minFee: v.start.round(),
                        maxFee: v.end.round(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _label('Waktu main'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final part in DayPart.values)
                        YbChoiceChip(
                          label: part.label,
                          selected: _draft.dayParts.contains(part),
                          onTap: () => setState(
                            () => _draft = _draft.copyWith(
                              dayParts: _toggled(_draft.dayParts, part),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _label('Hari main'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      YbChoiceChip(
                        label: 'Hari kerja',
                        selected: _draft.weekdaysOnly,
                        onTap: () => setState(
                          () => _draft = _draft.copyWith(
                            weekdaysOnly: !_draft.weekdaysOnly,
                            clearWeekday: true,
                          ),
                        ),
                      ),
                      YbChoiceChip(
                        label: 'Akhir pekan',
                        selected: _draft.weekendOnly,
                        onTap: () => setState(
                          () => _draft = _draft.copyWith(
                            weekendOnly: !_draft.weekendOnly,
                            clearWeekday: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            BottomActionBar(
              children: [
                Expanded(
                  flex: 3,
                  child: OutlinedButton(
                    onPressed: () =>
                        setState(() => _draft = PbFilter(query: _draft.query)),
                    child: const Text(
                      'Atur ulang',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 5,
                  child: FilledButton(
                    onPressed: () {
                      ref.read(filterProvider.notifier).set(_draft);
                      Navigator.of(context).pop();
                    },
                    child: Text(
                      matchCount == 0
                          ? 'Tidak ada PB yang cocok'
                          : 'Tampilkan $matchCount PB',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
