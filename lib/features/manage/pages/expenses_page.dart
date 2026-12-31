import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/fit_text.dart' show ybCompact;
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'manage_shell.dart' show sessionHeadline;
import 'manage_widgets.dart';
import 'sessions_page.dart' show MissingSession;

extension ExpenseKindLook on ExpenseKind {
  IconData get icon => switch (this) {
    ExpenseKind.lapangan => Icons.stadium_outlined,
    ExpenseKind.shuttlecock => Icons.sports_cricket_outlined,
    ExpenseKind.pelatih => Icons.sports_outlined,
    ExpenseKind.konsumsi => Icons.local_cafe_outlined,
    ExpenseKind.lainnya => Icons.receipt_long_outlined,
  };

  /// Contoh catatannya.
  String get hint => switch (this) {
    ExpenseKind.lapangan => 'Misal: 2 lapangan, 2 jam',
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
    final now = ref.watch(nowProvider)();
    void add() => showExpenseSheet(context, event);
    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: 'Pengeluaran sesi',
          bottom: Text(sessionHeadline(event, now)),
        ),
        body: SafeArea(
          bottom: false,
          child: YbGlassBottomLayout(
            bar: event.expenses.isEmpty
                ? null
                : BottomActionBar(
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
                  16,
                  12,
                  16,
                  ybScrollBottom(context, 20),
                ),
                children: [
                  if (event.expenses.isEmpty)
                    YbEmptyState(
                      look: YbCardLook.edged,
                      icon: Icons.shopping_bag_outlined,
                      title: 'Belum ada pengeluaran',
                      message:
                          'Catat sewa lapangan, shuttlecock, dan lainnya. '
                          'Sisa kas sesi ini langsung terhitung.',
                      actionLabel: 'Catat pengeluaran',
                      onAction: add,
                    )
                  else ...[
                    MoneyBoard(
                      label: event.balance < 0 ? 'Kurang' : 'Sisa kas',
                      amount: event.balance.abs(),
                      short: event.balance < 0,
                      parts: [
                        ('Iuran masuk', event.collected),
                        ('Pengeluaran', event.spent),
                      ],
                    ),
                    const SizedBox(height: 24),
                    const YbSectionTitle('Yang sudah dicatat'),
                    const SizedBox(height: 10),
                    YbGroup(
                      look: YbCardLook.edged,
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
                ],
              ),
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
      style: YbText.body(size: 16, weight: FontWeight.w600),
    );
    // Di layar kecil nominalnya di bawah, supaya jenisnya tidak terjepit.
    final below = ybCompact(context);
    return YbListRow(
      icon: expense.kind.icon,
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

  /// Bawaannya jenis pertama yang belum dicatat di sesi ini.
  late ExpenseKind _kind =
      _old?.kind ??
      ExpenseKind.values.firstWhere(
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
    child: SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          12 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Form(
          key: _form,
          onChanged: () => setState(() => _dirty = true),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              YbFormHeader(
                title: _old == null ? 'Catat pengeluaran' : 'Ubah pengeluaran',
                back: false,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_old case final old?)
                      YbDeleteButton(
                        tooltip: 'Hapus pengeluaran',
                        onPressed: () => _remove(old),
                      ),
                    IconButton(
                      tooltip: 'Tutup',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: Icon(Icons.close_rounded, color: YbColors.ink),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              LabeledField(
                label: 'Untuk apa',
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final kind in ExpenseKind.values)
                      YbChoiceChip(
                        label: kind.label,
                        selected: _kind == kind,
                        onTap: () => setState(() {
                          _dirty = _dirty || _kind != kind;
                          _kind = kind;
                        }),
                      ),
                  ],
                ),
              ),
              LabeledField(
                label: 'Nominal',
                child: TextFormField(
                  key: const Key('nominal'),
                  controller: _amount,
                  keyboardType: TextInputType.number,
                  inputFormatters: [RupiahInputFormatter()],
                  decoration: rupiahDecoration(hint: 'Misal: 120.000'),
                  autovalidateMode: AutovalidateMode.onUserInteractionIfError,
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
                  inputFormatters: [LengthLimitingTextInputFormatter(100)],
                  decoration: InputDecoration(hintText: _kind.hint),
                ),
              ),
              FilledButton(onPressed: _save, child: const Text('Simpan')),
            ],
          ),
        ),
      ),
    ),
  );
}
