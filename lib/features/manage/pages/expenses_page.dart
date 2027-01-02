import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/court_scene.dart' show YbCourtEmpty;
import '../../../core/widgets/fit_text.dart' show ybCompact, ybNarrow;
import '../../../core/widgets/half_sheet.dart' show YbSheetHandle, YbSheetTitle;
import '../../../core/widgets/money.dart' show YbBigMoney;
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'manage_art.dart';
import 'manage_widgets.dart';
import 'session_page.dart' show MissingSession;

extension ExpenseKindLook on ExpenseKind {
  /// Nama pendek di pilihan jenisnya.
  String get short => this == ExpenseKind.lapangan ? 'Lapangan' : label;

  /// Contoh catatannya.
  String get hint => switch (this) {
    ExpenseKind.lapangan => 'Misal: 2 lapangan, 3 jam',
    ExpenseKind.shuttlecock => 'Misal: 1 slop',
    ExpenseKind.pelatih => 'Misal: Coach Budi, 2 jam',
    ExpenseKind.konsumsi => 'Misal: air mineral 2 dus',
    ExpenseKind.lainnya => 'Misal: parkir',
  };
}

/// Pengeluaran satu sesi, dibandingkan dengan iuran yang sudah masuk. Hanya
/// dilihat pengurus.
class SessionExpensesPage extends ConsumerWidget {
  const SessionExpensesPage({super.key, required this.eventId});

  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final event = ref.watch(manageProvider.select((s) => s.eventById(eventId)));
    if (event == null) return const MissingSession();
    void add() => showExpenseSheet(context, event);
    final when = '${event.title}, ${formatFullDate(event.start)}';
    if (event.expenses.isEmpty) {
      return Scaffold(
        body: YbNightLayout(
          header: YbNightHeader(title: 'Pengeluaran sesi', bottom: Text(when)),
          body: YbCourtEmpty(
            title: 'Belum ada pengeluaran',
            message: 'Catat biayanya, sisa kas langsung terhitung.',
            art: const ManageArtwork(ManageArt.receipt),
            actionLabel: 'Catat pengeluaran',
            onAction: add,
          ),
        ),
      );
    }
    final short = event.balance < 0;
    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: 'Pengeluaran sesi',
          bottom: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${short ? 'Kas kurang' : 'Sisa kas'}, ${formatFullDate(event.start)}',
              ),
              YbBigMoney(
                event.balance.abs(),
                size: 58,
                color: short ? YbBrand.dueLate : YbColors.onNight,
              ),
              const SizedBox(height: 6),
              Text(
                'Iuran masuk ${formatRupiah(event.collected)} · '
                'keluar ${formatRupiah(event.spent)}',
                style: YbText.body(size: 13, color: YbBrand.nightMuted),
              ),
              const SizedBox(height: 4),
            ],
          ),
        ),
        body: YbGlassBottomLayout(
          bar: BottomActionBar(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: add,
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: const Text('Catat pengeluaran'),
                ),
              ),
            ],
          ),
          // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
          body: Builder(
            builder: (context) => ListView(
              padding: EdgeInsets.fromLTRB(
                20,
                4,
                20,
                ybScrollBottom(context, 20),
              ),
              children: [
                YbFlatList(
                  children: [
                    for (final x in event.expenses)
                      _ExpenseRow(
                        key: ValueKey(x.id),
                        expense: x,
                        onTap: () => showExpenseSheet(context, event, x),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({super.key, required this.expense, required this.onTap});

  final Expense expense;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final amount = Text(
      formatRupiah(expense.amount),
      style: YbText.score(size: 22),
    );
    // Di layar kecil nominalnya di bawah, supaya jenisnya tidak terjepit.
    final below = ybCompact(context);
    return YbListRow(
      flat: true,
      leading: ExpenseArt(expense.kind, size: 36),
      title: expense.kind.label,
      subtitle: expense.note,
      onTap: onTap,
      trailing: below ? null : amount,
      footer: below ? amount : null,
      chevron: false,
    );
  }
}

/// Mencatat pengeluaran [event], atau mengubah [old].
Future<void> showExpenseSheet(
  BuildContext context,
  SessionEvent event, [
  Expense? old,
]) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useRootNavigator: true,
  // Menarik lembar turun menutupnya tanpa bertanya (lihat DiscardGuard).
  enableDrag: false,
  useSafeArea: true,
  builder: (_) => _ExpenseSheet(event: event, old: old),
);

class _ExpenseSheet extends ConsumerStatefulWidget {
  const _ExpenseSheet({required this.event, required this.old});

  final SessionEvent event;

  /// Yang diubah. Null berarti mencatat yang baru.
  final Expense? old;

  @override
  ConsumerState<_ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends ConsumerState<_ExpenseSheet> {
  Expense? get _old => widget.old;

  var _dirty = false;
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(
    text: switch (_old) {
      final old? => groupRupiah(old.amount),
      null => '',
    },
  );
  late final _note = TextEditingController(text: _old?.note ?? '');

  /// Pilihannya. Konsumsi digabung ke Lainnya, kecuali untuk catatan lama yang
  /// sudah memakainya.
  late final _kinds = [
    for (final k in ExpenseKind.values)
      if (k != ExpenseKind.konsumsi || _old?.kind == k) k,
  ];

  /// Bawaannya jenis pertama yang belum dicatat di sesi ini.
  late ExpenseKind _kind =
      _old?.kind ??
      _kinds.firstWhere(
        (k) => widget.event.expenses.every((x) => x.kind != k),
        orElse: () => ExpenseKind.lainnya,
      );

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return showFirstError(_form);
    ref
        .read(manageProvider.notifier)
        .saveExpense(
          widget.event.id,
          id: _old?.id,
          kind: _kind,
          amount: parseRupiah(_amount.text)!,
          note: _note.text,
        );
    Navigator.of(context).pop();
  }

  void _remove(Expense old) {
    final notifier = ref.read(manageProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final eventId = widget.event.id;
    notifier.removeExpense(eventId, old.id);
    Navigator.of(context).pop();
    showYbUndo(
      messenger,
      '${old.kind.label} dihapus',
      () => notifier.restoreExpense(eventId, old),
    );
  }

  @override
  Widget build(BuildContext context) => DiscardGuard(
    dirty: _dirty,
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        onChanged: () => setState(() => _dirty = true),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const YbSheetHandle(),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    YbSheetTitle(
                      _old == null ? 'Catat pengeluaran' : 'Ubah pengeluaran',
                    ),
                    const SizedBox(height: 8),
                    const YbSectionTitle('Untuk apa'),
                    const SizedBox(height: 10),
                    LayoutBuilder(
                      builder: (context, box) {
                        final columns = ybNarrow(context) ? 2 : 4;
                        return Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final kind in _kinds)
                              SizedBox(
                                width:
                                    ((box.maxWidth - 8 * (columns - 1)) /
                                            columns)
                                        .floorToDouble(),
                                child: _KindCard(
                                  kind: kind,
                                  selected: _kind == kind,
                                  onTap: () => setState(() {
                                    _dirty = _dirty || _kind != kind;
                                    _kind = kind;
                                  }),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    LabeledField(
                      label: 'Nominal',
                      child: TextFormField(
                        key: const Key('nominal'),
                        controller: _amount,
                        keyboardType: TextInputType.number,
                        inputFormatters: [RupiahInputFormatter()],
                        decoration: rupiahDecoration(hint: 'Misal: 120.000'),
                        autovalidateMode:
                            AutovalidateMode.onUserInteractionIfError,
                        validator: (v) {
                          final amount = parseRupiah(v ?? '') ?? 0;
                          if (amount == 0) return 'Isi nominalnya.';
                          return amount > maxExpense
                              ? 'Nominal terlalu besar, cek lagi.'
                              : null;
                        },
                      ),
                    ),
                    LabeledField(
                      label: 'Catatan',
                      optional: true,
                      child: TextFormField(
                        key: const Key('catatan'),
                        controller: _note,
                        textCapitalization: TextCapitalization.sentences,
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(100),
                        ],
                        decoration: InputDecoration(hintText: _kind.hint),
                      ),
                    ),
                    if (_old case final old?)
                      Center(
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: YbColors.error,
                          ),
                          onPressed: () => _remove(old),
                          icon: const Icon(YbDeleteButton.icon, size: 20),
                          label: const Text('Hapus pengeluaran'),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            BottomActionBar(
              form: true,
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: _save,
                    child: const Text('Simpan'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// Satu jenis pengeluaran bergambar. Yang dipilih gelap dan bercentang.
class _KindCard extends StatelessWidget {
  const _KindCard({
    required this.kind,
    required this.selected,
    required this.onTap,
  });

  final ExpenseKind kind;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(14));
    return Semantics(
      button: true,
      selected: selected,
      label: kind.short,
      excludeSemantics: true,
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Material(
            color: selected ? YbBrand.chipNight : YbColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: selected
                  ? BorderSide.none
                  : BorderSide(color: YbColors.edge),
            ),
            child: InkWell(
              onTap: onTap,
              borderRadius: radius,
              child: Container(
                constraints: const BoxConstraints(minHeight: 98),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                width: double.infinity,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ExpenseArt(kind),
                    const SizedBox(height: 7),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        kind.short,
                        style: YbText.body(
                          size: 12.5,
                          weight: FontWeight.w600,
                          color: selected ? YbColors.onNight : YbColors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (selected)
            Positioned(
              right: -5,
              top: -6,
              child: Container(
                width: 27,
                height: 27,
                decoration: BoxDecoration(
                  color: YbColors.accent,
                  shape: BoxShape.circle,
                  border: Border.all(color: YbColors.bg, width: 2.5),
                ),
                child: Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: YbColors.onAccent,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
