/// Satu cara bayar yang siap ditampilkan: judul pendek, rincian kecil, dan
/// teks yang disalin (misalnya hanya nomor rekeningnya).
class PaymentWay {
  const PaymentWay({
    required this.title,
    required this.detail,
    this.copy,
    this.cash = false,
    this.number,
    this.holder,
  });

  final String title;
  final String detail;
  final String? copy;
  final bool cash;

  /// Nomor rekening seperti yang ditulis pengurus, dan nama pemiliknya. Null
  /// kalau tulisannya tidak dikenali.
  final String? number;
  final String? holder;

  /// Bank dan pemiliknya tanpa nomor, misalnya "BCA a.n. Hendra".
  String get account {
    final bank = title.replaceFirst(
      RegExp(r'^transfer\s+', caseSensitive: false),
      '',
    );
    return holder == null ? bank : '$bank a.n. $holder';
  }
}

final _account = RegExp(
  r'^([A-Za-z][A-Za-z .&/]*?)\s*:?\s+(\d[\d .-]{5,}\d)\s*(?:(?:a\.?\s?n\.?|atas nama)\s+(.+))?$',
  caseSensitive: false,
);
final _cash = RegExp(
  r'^(?:bayar\s+)?(tunai|cash)(?:\s+(.+))?$',
  caseSensitive: false,
);

String _capital(String s) => s[0].toUpperCase() + s.substring(1);

/// Memecah tulisan bebas pengurus ("Transfer BCA 123 a.n. Hendra, atau tunai
/// saat sesi.") jadi beberapa cara bayar. Kalau ada bagian yang tidak dikenali,
/// tulisannya ditampilkan utuh supaya tidak ada yang hilang.
List<PaymentWay> paymentWays(String? info) {
  final raw = info?.trim() ?? '';
  if (raw.isEmpty) return const [];
  // Nama pemilik yang ditulis di baris berikutnya tetap milik rekening itu.
  final text = raw.replaceAllMapped(
    RegExp(r'\s*\n\s*(a\.?\s?n\.?\s|atas nama\s)', caseSensitive: false),
    (m) => ' ${m[1]}',
  );
  final whole = [PaymentWay(title: 'Cara transfer', detail: text, copy: text)];
  final ways = <PaymentWay>[];
  final parts = text.split(
    RegExp(r'\s*[,;\n]\s*(?:atau\s+)?|\s+atau\s+', caseSensitive: false),
  );
  for (final piece in parts) {
    final part = piece.trim().replaceFirst(RegExp(r'\.$'), '');
    if (part.isEmpty) continue;
    if (_account.firstMatch(part) case final m?) {
      final name = m[3];
      ways.add(
        PaymentWay(
          title: _capital(m[1]!.trim()),
          detail: name == null ? m[2]! : '${m[2]} a.n. $name',
          copy: m[2]!.replaceAll(RegExp(r'[^\d]'), ''),
          number: m[2],
          holder: name,
        ),
      );
    } else if (_cash.firstMatch(part) case final m?) {
      ways.add(
        PaymentWay(
          title: 'Tunai',
          detail: m[2] == null ? 'Langsung ke pengurus' : _capital(m[2]!),
          cash: true,
        ),
      );
    } else {
      return whole;
    }
  }
  return ways.isEmpty ? whole : ways;
}
