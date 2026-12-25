import 'package:supabase_flutter/supabase_flutter.dart';

import 'manage_sync.dart' show syncTimeout;

/// Permintaan yang tidak jadi dijalankan. [message] siap ditampilkan.
class RequestFailure implements Exception {
  const RequestFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Menjalankan satu permintaan ke server. Galatnya diterjemahkan ke kalimat
/// yang bisa ditindaklanjuti; penolakan dari aturan server sudah berbahasa
/// Indonesia.
Future<T> askServer<T>(Future<T> Function() request) async {
  try {
    return await request().timeout(syncTimeout);
  } on PostgrestException catch (error) {
    throw RequestFailure(switch (error.code) {
      'P0001' || 'P0002' || '42501' => error.message,
      'PGRST202' => 'Fitur ini belum aktif di server. Coba lagi nanti.',
      _ => 'Server sedang bermasalah. Coba lagi sebentar lagi.',
    });
  } on Object {
    throw const RequestFailure(
      'Tidak tersambung ke server. Periksa internet, lalu coba lagi.',
    );
  }
}
