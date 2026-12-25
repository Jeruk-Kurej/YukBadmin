import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'phone_notifications.dart';

/// Notifikasi dari server. [topic] sama untuk hal yang sama, misalnya iuran
/// satu sesi.
typedef PushMessage = ({String topic, String title, String body});

/// Notifikasi dari server, yang tetap masuk walau app tertutup.
abstract interface class PushService {
  /// Nama sistem HP ini di tabel `push_devices`.
  String get platform;

  /// Meminta izin menampilkan notifikasi.
  Future<void> askPermission();

  /// Mendaftarkan HP ini ke Firebase. Alamatnya datang lewat [addresses].
  Future<void> register();

  /// Alamat HP ini (Firebase Installation ID), tiap kali didapat atau diganti.
  Stream<String> get addresses;

  /// Notifikasi yang masuk saat app sedang dibuka. HP tidak menampilkannya
  /// sendiri dalam keadaan ini. Pengingat iuran bergambar tidak lewat sini:
  /// selalu ditampilkan DuesMessageReceiver.kt, juga saat app dibuka.
  Stream<PushMessage> get whileOpen;

  /// Membuat alamat HP ini tidak berlaku lagi.
  Future<void> forget();
}

/// Firebase Cloud Messaging. Firebase hanya mengantar notifikasi; semua data
/// tetap di Supabase.
class FirebasePushService implements PushService {
  FirebasePushService._();

  final _fcm = FirebaseMessaging.instance;

  /// Menyiapkan Firebase. Null kalau tidak tersedia, supaya app tetap jalan
  /// tanpa notifikasi dari server. iPhone menyusul: butuh akun Apple Developer
  /// berbayar dan berkas GoogleService-Info.plist.
  static Future<FirebasePushService?> create() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      await Firebase.initializeApp();
      final service = FirebasePushService._();
      void opened(RemoteMessage m) =>
          LocalPhoneNotifier.opened(m.data['topic'] as String?);
      FirebaseMessaging.onMessageOpenedApp.listen(opened);
      // App yang tadinya tertutup dibuka dari notifikasi.
      if (await service._fcm.getInitialMessage() case final message?) {
        opened(message);
      }
      return service;
    } catch (error) {
      debugPrint('Notifikasi dari server tidak tersedia: $error');
      return null;
    }
  }

  @override
  String get platform => 'android';

  @override
  Future<void> askPermission() async => _fcm.requestPermission();

  @override
  Future<void> register() => _fcm.register();

  @override
  Stream<String> get addresses => _fcm.onRegistered;

  @override
  Stream<PushMessage> get whileOpen => FirebaseMessaging.onMessage
      .where((m) => m.notification?.title != null)
      .map(
        (m) => (
          topic: '${m.data['topic'] ?? m.messageId}',
          title: m.notification!.title!,
          body: m.notification!.body ?? '',
        ),
      );

  @override
  Future<void> forget() => _fcm.unregister();
}

/// Null kalau notifikasi dari server tidak tersedia (tes, mode lokal, iPhone,
/// atau Firebase gagal dibuka). Diisi di `main`.
final pushServiceProvider = Provider<PushService?>((ref) => null);
