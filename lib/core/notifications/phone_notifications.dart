import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Mengirim notifikasi ke HP (pusat notifikasi Android atau iOS).
abstract interface class PhoneNotifier {
  Future<void> show({required int id, required String title, String? body});
}

/// Notifikasi HP lewat paket flutter_local_notifications. Mengetuk
/// notifikasinya menyalakan [onOpened], lalu app membuka halaman Notifikasi.
class LocalPhoneNotifier implements PhoneNotifier {
  LocalPhoneNotifier._(this._plugin);

  final FlutterLocalNotificationsPlugin _plugin;
  bool _askedPermission = false;

  /// Bertambah setiap kali pengguna mengetuk notifikasi YukBadmin.
  static final onOpened = ValueNotifier<int>(0);

  static const _channel = AndroidNotificationDetails(
    'yukbadmin_umum',
    'Pemberitahuan YukBadmin',
    channelDescription: 'Pengingat sesi, iuran, dan kabar dari PB-mu.',
    importance: Importance.high,
    priority: Priority.high,
  );

  /// Menyiapkan plugin. Null kalau gagal (misalnya di tes), supaya app tetap
  /// jalan tanpa notifikasi HP.
  static Future<LocalPhoneNotifier?> create() async {
    try {
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_shuttle'),
          // Izin diminta saat notifikasi pertama, bukan saat app dibuka.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (_) => onOpened.value++,
      );
      // Notifikasi dari server memakai saluran yang sama, dan bisa datang
      // sebelum app pernah menampilkan notifikasi sendiri.
      await plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(
            AndroidNotificationChannel(
              _channel.channelId,
              _channel.channelName,
              description: _channel.channelDescription,
              importance: _channel.importance,
            ),
          );
      final launch = await plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) onOpened.value++;
      return LocalPhoneNotifier._(plugin);
    } catch (error) {
      debugPrint('Notifikasi HP tidak tersedia: $error');
      return null;
    }
  }

  Future<void> _ensurePermission() async {
    if (_askedPermission) return;
    _askedPermission = true;
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
    await _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >()
        ?.requestPermissions(alert: true, badge: true, sound: true);
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    String? body,
  }) async {
    try {
      await _ensurePermission();
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: _channel,
          iOS: DarwinNotificationDetails(),
        ),
      );
    } catch (error) {
      debugPrint('Notifikasi HP gagal dikirim: $error');
    }
  }
}

/// Null kalau notifikasi HP tidak tersedia (tes, atau plugin gagal dibuka).
/// Diisi di `main`.
final phoneNotifierProvider = Provider<PhoneNotifier?>((ref) => null);
