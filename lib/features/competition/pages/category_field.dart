import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/platform.dart' show ybMinTap;
import '../../../app/theme.dart';
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/pages/manage_widgets.dart';
import '../../pb/data/pb_models.dart' show Level;
import '../data/competition_models.dart';

/// Kategori yang dipertandingkan di formulir lomba: tiap baris punya rentang
/// usia dan levelnya sendiri. Kategori yang sama boleh ada lagi untuk usia
/// atau level lain.
class CategoryField extends StatelessWidget {
  const CategoryField({
    super.key,
    required this.categories,
    required this.onChanged,
  });

  final List<CompetitionCategory> categories;
  final ValueChanged<List<CompetitionCategory>> onChanged;

  Future<void> _open(BuildContext context, [int? index]) async {
    final result = await showModalBottomSheet<List<CompetitionCategory>>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      // Menarik lembar turun menutupnya tanpa bertanya (lihat DiscardGuard).
      enableDrag: false,
      useSafeArea: true,
      builder: (_) => _CategorySheet(
        old: index == null ? null : categories[index],
        others: [
          for (final (i, c) in categories.indexed)
            if (i != index) c,
        ],
      ),
    );
    if (result == null) return;
    onChanged([
      if (index == null) ...[
        ...categories,
        ...result,
      ] else
        for (final (i, c) in categories.indexed)
          if (i == index) ...result else c,
    ]);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (categories.isNotEmpty) ...[
        YbGroup(
          look: YbCardLook.soft,
          children: [
            for (final (i, c) in categories.indexed)
              YbListRow(
                title: c.name,
                subtitle: c.limits.isEmpty
                    ? 'Semua usia dan level'
                    : c.limits[0].toUpperCase() + c.limits.substring(1),
                onTap: () => _open(context, i),
                trailing: YbDeleteButton(
                  tooltip: 'Hapus ${c.name}',
                  quiet: true,
                  onPressed: () => onChanged([
                    for (final (j, other) in categories.indexed)
                      if (j != i) other,
                  ]),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
      ],
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => _open(context),
          style: TextButton.styleFrom(
            foregroundColor: YbColors.primary,
            padding: const EdgeInsets.symmetric(vertical: 10),
            minimumSize: Size(48, ybMinTap),
            textStyle: YbText.body(size: 15, weight: FontWeight.w600),
          ),
          icon: const Icon(Icons.add_rounded, size: 19),
          label: const Text('Tambah kategori'),
        ),
      ),
    ],
  );
}

/// Menambah satu atau beberapa kategori sekaligus, atau mengubah [old].
class _CategorySheet extends StatefulWidget {
  const _CategorySheet({required this.old, required this.others});

  final CompetitionCategory? old;

  /// Kategori lain di lomba ini, supaya tidak ada yang kembar.
  final List<CompetitionCategory> others;

  @override
  State<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<_CategorySheet> {
  CompetitionCategory? get _old => widget.old;

  var _dirty = false;
  late final _known = competitionCategoryOptions.contains(_old?.name);
  late final _picked = {if (_known) _old!.name};
  late bool _otherOn = _old != null && !_known;
  late final _other = TextEditingController(
    text: _known ? '' : _old?.name ?? '',
  );
  late final _from = TextEditingController(text: '${_old?.minAge ?? ''}');
  late final _to = TextEditingController(text: '${_old?.maxAge ?? ''}');
  late final _levels = <Level>{?_old?.minLevel, ?_old?.maxLevel};

  String? _nameError;
  String? _ageError;
  String? _sameError;

  @override
  void dispose() {
    _other.dispose();
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  void _edit(VoidCallback change) => setState(() {
    change();
    _dirty = true;
    _sameError = null;
  });

  /// Saat mengubah satu kategori, pilihannya berganti, bukan bertambah.
  void _pick(String name) => _edit(() {
    _nameError = null;
    if (_old != null) {
      _picked
        ..clear()
        ..add(name);
      _otherOn = false;
    } else if (!_picked.remove(name)) {
      _picked.add(name);
    }
  });

  void _pickOther() => _edit(() {
    _nameError = null;
    if (_old != null) _picked.clear();
    _otherOn = _old != null || !_otherOn;
  });

  List<String> get _names => [
    for (final o in competitionCategoryOptions)
      if (_picked.contains(o)) o,
    if (_otherOn)
      for (final part in _other.text.split(','))
        if (part.trim() case final p when p.isNotEmpty)
          p[0].toUpperCase() + p.substring(1),
  ];

  void _save() {
    final names = _names;
    final from = int.tryParse(_from.text);
    final to = int.tryParse(_to.text);
    final nameError = _otherOn && _other.text.replaceAll(',', '').trim().isEmpty
        ? 'Tulis kategori lainnya, misalnya "Veteran".'
        : names.isEmpty
        ? 'Pilih minimal satu kategori yang dipertandingkan.'
        : null;
    final ageError = from == 0 || to == 0
        ? 'Isi usia mulai dari 1 tahun.'
        : from != null && to != null && from > to
        ? 'Usia pertama tidak boleh lebih tua dari usia kedua.'
        : null;
    final levels = _levels.toList()..sort((a, b) => a.index - b.index);
    final result = [
      for (final name in names)
        CompetitionCategory(
          name,
          minAge: from,
          maxAge: to,
          minLevel: levels.firstOrNull,
          maxLevel: levels.lastOrNull,
        ),
    ];
    final same = result.where(widget.others.contains).firstOrNull;
    setState(() {
      _nameError = nameError;
      _ageError = ageError;
      _sameError = same == null || nameError != null || ageError != null
          ? null
          : '${same.name} dengan usia dan level ini sudah ada. '
                'Ubah usia atau levelnya.';
    });
    if (nameError != null || ageError != null || same != null) return;
    Navigator.of(context).pop(result.toSet().toList());
  }

  Widget _age(TextEditingController controller, String key, String spoken) =>
      Expanded(
        child: Semantics(
          label: spoken,
          child: TextFormField(
            key: Key(key),
            controller: controller,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(2),
            ],
            onChanged: (_) => _edit(() => _ageError = null),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final count = _names.length;
    return DiscardGuard(
      dirty: _dirty,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            12 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              YbFormHeader(
                title: _old == null ? 'Tambah kategori' : 'Ubah kategori',
                back: false,
                trailing: IconButton(
                  tooltip: 'Tutup',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: Icon(Icons.close_rounded, color: YbColors.ink),
                ),
              ),
              const SizedBox(height: 16),
              LabeledField(
                label: 'Yang dipertandingkan',
                helper: _old == null ? 'Boleh pilih lebih dari satu.' : null,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final o in competitionCategoryOptions)
                      YbChoiceChip(
                        label: o,
                        selected: _picked.contains(o),
                        onTap: () => _pick(o),
                      ),
                    YbChoiceChip(
                      label: 'Lainnya',
                      selected: _otherOn,
                      onTap: _pickOther,
                    ),
                  ],
                ),
              ),
              if (_otherOn)
                LabeledField(
                  label: 'Kategori lain',
                  helper: _old == null
                      ? 'Kalau lebih dari satu, pisahkan dengan koma.'
                      : null,
                  child: TextFormField(
                    key: const Key('kategori-lain'),
                    controller: _other,
                    textCapitalization: TextCapitalization.sentences,
                    inputFormatters: [LengthLimitingTextInputFormatter(150)],
                    decoration: const InputDecoration(
                      hintText: 'Misal: Veteran',
                    ),
                    onChanged: (_) => _edit(() => _nameError = null),
                  ),
                ),
              if (_nameError case final error?) ...[
                FieldError(error),
                const SizedBox(height: 12),
              ],
              LabeledField(
                label: 'Usia',
                optional: true,
                helper: 'Kosongkan kalau untuk semua usia.',
                child: Row(
                  children: [
                    _age(_from, 'usia-dari', 'Usia dari'),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text('sampai', style: YbText.body()),
                    ),
                    _age(_to, 'usia-sampai', 'Usia sampai'),
                    const SizedBox(width: 10),
                    Text('tahun', style: YbText.body()),
                  ],
                ),
              ),
              if (_ageError case final error?) ...[
                FieldError(error),
                const SizedBox(height: 12),
              ],
              LabeledField(
                label: 'Level',
                optional: true,
                helper:
                    'Pilih yang terendah dan tertinggi.\n'
                    'Kosongkan kalau untuk semua level.',
                child: YbEqualChips(
                  letters: 1,
                  children: [
                    for (final level in Level.values)
                      YbChoiceChip(
                        round: true,
                        label: level.label,
                        semanticLabel: 'Level ${level.label}',
                        selected: _levels.contains(level),
                        onTap: () => _edit(() {
                          if (!_levels.remove(level)) _levels.add(level);
                        }),
                      ),
                  ],
                ),
              ),
              if (_sameError case final error?) ...[
                FieldError(error),
                const SizedBox(height: 12),
              ],
              FilledButton(
                onPressed: _save,
                child: Text(
                  _old != null
                      ? 'Simpan'
                      : count > 1
                      ? 'Tambah $count kategori'
                      : 'Tambah kategori',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
