import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_icon.dart' show phoneChannel;

/// Mengirim notifikasi ke HP (pusat notifikasi Android atau iOS).
abstract interface class PhoneNotifier {
  /// [topic] diserahkan lagi saat notifikasinya diketuk, supaya app tahu
  /// halaman mana yang dibuka.
  Future<void> show({
    required int id,
    required String title,
    String? body,
    String? topic,
  });
}

/// Notifikasi HP lewat paket flutter_local_notifications. Mengetuk
/// notifikasinya menyalakan [onOpened], lalu app membuka halaman yang sesuai.
class LocalPhoneNotifier implements PhoneNotifier {
  LocalPhoneNotifier._(this._plugin);

  final FlutterLocalNotificationsPlugin _plugin;
  bool _askedPermission = false;

  /// Bertambah setiap kali pengguna mengetuk notifikasi YukBadmin.
  static final onOpened = ValueNotifier<int>(0);

  /// Topik notifikasi yang terakhir diketuk, kalau diketahui.
  static String? openedTopic;

  static void opened(String? topic) {
    openedTopic = topic;
    onOpened.value++;
  }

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
    await _listenToTaps();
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
        onDidReceiveNotificationResponse: (r) => opened(r.payload),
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
      if (launch?.didNotificationLaunchApp ?? false) {
        opened(launch!.notificationResponse?.payload);
      }
      return LocalPhoneNotifier._(plugin);
    } catch (error) {
      debugPrint('Notifikasi HP tidak tersedia: $error');
      return null;
    }
  }

  static bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Ketukan pada notifikasi yang dibuat bagian Android app, baik yang
  /// membuka app maupun yang datang saat app sudah terbuka.
  static Future<void> _listenToTaps() async {
    if (!_android) return;
    Future<void> take() async {
      // Null: tidak dibuka dari notifikasi. Kosong: topiknya tidak diketahui.
      final topic = await phoneChannel.invokeMethod<String>('takeOpened');
      if (topic != null) opened(topic);
    }

    phoneChannel.setMethodCallHandler((call) async {
      if (call.method == 'opened') await take();
    });
    try {
      await take();
    } catch (error) {
      debugPrint('Ketukan notifikasi tidak terbaca: $error');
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
    String? topic,
  }) async {
    try {
      await _ensurePermission();
      // Di Android tidak lewat plugin: plugin membuka app lewat ikon yang
      // sedang menyala, dan ketukannya tidak berfungsi lagi setelah ikonnya
      // berganti ekspresi.
      if (_android) {
        await phoneChannel.invokeMethod<void>('show', {
          'id': id,
          'title': title,
          'body': body,
          'topic': topic,
        });
        return;
      }
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        payload: topic,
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
