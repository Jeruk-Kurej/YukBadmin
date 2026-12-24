import '../../../core/widgets/yb_widgets.dart' show formatRupiah;
import '../../pb/data/pb_models.dart' show MemberType;
import 'manage_models.dart';

/// Satu baris catatan yang akan dicatat di iuran satu sesi.
class DuesNoteEntry {
  const DuesNoteEntry({
    required this.name,
    required this.type,
    required this.amount,
    required this.paid,
    this.memberId,
    this.candidates = const [],
    this.method,
    this.reason,
    this.source = '',
  });

  /// Nama di catatan. Dipakai sebagai nama member kalau [memberId] kosong.
  final String name;
  final MemberType type;

  /// Null berarti orang ini akan ditambahkan sebagai member baru.
  final String? memberId;

  /// Member yang namanya mirip, untuk ditawarkan lebih dulu.
  final List<String> candidates;
  final int amount;
  final bool paid;

  /// Null kalau catatannya tidak menyebut tunai atau transfer.
  final PayMethod? method;

  /// Kenapa pengurus harus melihat baris ini dulu. Null kalau sudah jelas.
  final String? reason;

  /// Baris asli dari catatan.
  final String source;

  /// Menyimpan baris ini mengubah sesuatu di [event].
  bool changes(SessionEvent event) {
    if (memberId == null) return true;
    final due = event.dues[memberId];
    if (due == null) return true;
    if (duesNoteLock(due) != null) return false;
    return (paid && amount > 0) || amount != due.amount;
  }
}

/// Kenapa iuran ini tidak boleh diubah lewat catatan, atau null kalau boleh.
String? duesNoteLock(Due? due) {
  if (due == null) return null;
  if (due.refund != null || due.cancelledAt != null) {
    return 'Batal ikut, tidak diubah';
  }
  if (due.paid) return 'Sudah lunas, tidak diubah';
  if (due.awaitingCheck) return 'Buktinya menunggu dicek, tidak diubah';
  return null;
}

/// Mencocokkan catatan dengan member dan iuran di [event]. [fee] dipakai kalau
/// catatannya tidak menyebut nominal.
List<DuesNoteEntry> matchDuesNote(
  List<ImportRow> rows,
  List<Member> members,
  SessionEvent event,
  int fee,
) => [for (final row in rows) _match(row, members, event, fee)];

DuesNoteEntry _match(
  ImportRow row,
  List<Member> members,
  SessionEvent event,
  int fee,
) {
  var (found, sure) = findMembers(row.name, members);
  bool here(Member m) =>
      event.dues.containsKey(m.id) ||
      event.attendees.contains(m.id) ||
      event.rsvps[m.id] == Rsvp.ikut;
  // Yang ikut sesi ini ditawarkan lebih dulu.
  found = [...found.where(here), ...found.where((m) => !here(m))];
  final member = sure && found.length == 1 ? found.single : null;
  final due = event.dues[member?.id];
  final noted = row.amount;

  String? reason = row.needsReview ? row.reason ?? 'Cek lagi baris ini' : null;
  if (found.length > 1) {
    reason = '${found.length} member mirip nama ini, pilih dulu';
  } else if (found.isNotEmpty && !sure) {
    reason = 'Mungkin maksudnya ${found.single.name}, pilih dulu';
  }
  var amount = noted ?? due?.amount ?? fee;
  if (due != null && noted == due.remaining) amount = due.amount;
  if (duesNoteLock(due) == null) {
    if (amount < 0 || amount > maxDue) {
      reason ??= 'Nominalnya tidak wajar, cek dulu';
      amount = due?.amount ?? fee;
    } else if (due != null && amount != due.amount) {
      reason ??=
          'Tagihannya ${formatRupiah(due.amount)}, di catatan ${formatRupiah(amount)}';
    }
  } else {
    // Tidak akan diubah, jadi tidak ada yang perlu diputuskan.
    reason = null;
  }
  return DuesNoteEntry(
    name: row.name.trim(),
    type: row.type,
    memberId: member?.id,
    candidates: [for (final m in found) m.id],
    amount: amount,
    paid: row.paid ?? false,
    method: payMethodIn(row.source),
    reason: reason,
    source: row.source,
  );
}

/// Batas nominal satu iuran, sama dengan di server.
const maxDue = 5000000;

final _transferWords = RegExp(
  r'\b(tf|trf|transfer|qris)\b',
  caseSensitive: false,
);
final _cashWords = RegExp(r'\b(tunai|cash)\b', caseSensitive: false);

/// Cara bayar yang tertulis di [source]. Null kalau tidak ada atau dua-duanya.
PayMethod? payMethodIn(String source) {
  final transfer = _transferWords.hasMatch(source);
  if (transfer == _cashWords.hasMatch(source)) return null;
  return transfer ? PayMethod.transfer : PayMethod.tunai;
}

/// Member yang dimaksud [name]. Nilai kedua false kalau hanya mirip ejaannya,
/// jadi pengurus yang harus memastikan.
(List<Member>, bool) findMembers(String name, List<Member> members) {
  final words = _words(name);
  if (words.isEmpty) return (const [], false);
  final all = [for (final m in members) (m, _words(m.name))];
  List<Member> where(bool Function(List<String> words) test) => [
    for (final (m, w) in all)
      if (w.isNotEmpty && test(w)) m,
  ];
  final same = where((w) => w.join(' ') == words.join(' '));
  if (same.isNotEmpty) return (same, true);
  final part = where((w) => _covers(words, w) || _covers(w, words));
  if (part.isNotEmpty) return (part, true);
  return (where((w) => _oneLetterOff(words.first, w.first)), false);
}

const _titles = {
  'mas', 'mbak', 'mba', 'pak', 'bapak', 'bu', 'ibu', 'kak', 'ko', 'koh', //
  'ci', 'cik', 'om', 'tante', 'bang', 'dek', 'coach',
};

List<String> _words(String name) {
  final all = name
      .toLowerCase()
      .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
      .where((w) => w.isNotEmpty)
      .toList();
  final words = all.where((w) => !_titles.contains(w)).toList();
  return words.isEmpty ? all : words;
}

/// Semua kata di [short] ada di [long]. Boleh disingkat ("Prat"), dan kata
/// sesudah yang pertama boleh tinggal inisialnya ("Eko S").
bool _covers(List<String> short, List<String> long) {
  final left = [...long];
  for (final (i, word) in short.indexed) {
    final at = left.indexWhere(
      (w) =>
          w == word ||
          (w.startsWith(word) &&
              (word.length >= 3 || (i > 0 && word.length == 1))),
    );
    if (at < 0) return false;
    left.removeAt(at);
  }
  return true;
}

/// Beda satu huruf: diganti, kurang, atau lebih ("Andy" dan "Andi").
bool _oneLetterOff(String a, String b) {
  if (a.length > b.length) return _oneLetterOff(b, a);
  if (a.length < 3 || b.length - a.length > 1) return false;
  var i = 0;
  while (i < a.length && a[i] == b[i]) {
    i++;
  }
  return a.length == b.length
      ? i < a.length && a.substring(i + 1) == b.substring(i + 1)
      : a.substring(i) == b.substring(i + 1);
}
