import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/look.dart';
import 'app/platform.dart';
import 'app/realtime_sync.dart';
import 'app/router.dart';
import 'app/smash_splash.dart';
import 'app/theme.dart';
import 'app/theme_mode.dart';
import 'core/widgets/fit_text.dart';
import 'core/widgets/idle_motion.dart';
import 'core/data/local_store.dart';
import 'core/data/photo_cache.dart';
import 'core/data/supabase_config.dart';
import 'core/notifications/app_icon.dart';
import 'core/notifications/phone_notifications.dart';
import 'core/notifications/push_notifications.dart';
import 'core/widgets/photo.dart';
import 'features/account/state/app_icon_sync.dart';
import 'features/account/state/phone_alerts.dart';
import 'features/account/state/push_registration.dart';
import 'features/auth/intro_page.dart' show introEnabledProvider;
import 'features/auth/signing_in.dart';
import 'features/account/data/push_target.dart';
import 'features/admin/state/admin_providers.dart' show isAdminProvider;
import 'features/gear/state/gear_providers.dart' show ownShopProvider;
import 'features/manage/state/manage_providers.dart'
    show managedPbsProvider, manageProvider;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Semuanya disiapkan bersamaan supaya app cepat tampil. Cache harus sudah
  // terbuka sebelum itu, supaya data tersimpan langsung terbaca.
  final (store, documents, caches, phone, push, _, _) = await (
    PrefsLocalStore.open(),
    getApplicationDocumentsDirectory(),
    getApplicationCacheDirectory(),
    LocalPhoneNotifier.create(),
    SupabaseConfig.isConfigured ? FirebasePushService.create() : Future.value(),
    _openServer(),
    _setUpAndroid(),
  ).wait;
  photoDocumentsDir = documents.path;
  final photos = photoCache = PhotoCache(Directory('${caches.path}/foto'));
  // Sesudah app tampil, supaya pembukanya tidak ikut melambat.
  Timer(const Duration(seconds: 20), photos.trim);
  runApp(
    ProviderScope(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        phoneNotifierProvider.overrideWithValue(phone),
        pushServiceProvider.overrideWithValue(push),
        if (SupabaseConfig.isConfigured)
          appIconProvider.overrideWithValue(AndroidAppIcon.create()),
        introEnabledProvider.overrideWithValue(true),
        splashEnabledProvider.overrideWithValue(true),
        mascotLoopProvider.overrideWithValue(true),
      ],
      child: const YukBadminApp(),
    ),
  );
}

Future<void> _openServer() async {
  if (!SupabaseConfig.isConfigured) return;
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.anonKey,
  );
  signedPhotoUrl = (bucketPath) async {
    final i = bucketPath.indexOf('/');
    return Supabase.instance.client.storage
        .from(bucketPath.substring(0, i))
        .createSignedUrl(bucketPath.substring(i + 1), 3600);
  };
}

Future<void> _setUpAndroid() async {
  if (defaultTargetPlatform != TargetPlatform.android) return;
  // Android 14 ke bawah belum otomatis menggambar sampai ke balik bilah
  // navigasi; tanpa ini tombolnya bisa berwarna sama dengan latarnya.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  try {
    final version = await phoneChannel.invokeMethod<int>('version');
    ybOldAndroid = version != null && version < 34;
  } catch (error) {
    debugPrint('Versi Android tidak terbaca: $error');
  }
}

class YukBadminApp extends ConsumerStatefulWidget {
  const YukBadminApp({super.key});

  @override
  ConsumerState<YukBadminApp> createState() => _YukBadminAppState();
}

class _YukBadminAppState extends ConsumerState<YukBadminApp>
    with WidgetsBindingObserver {
  Brightness? _applied;

  /// Berganti setiap kali gaya app diganti. Semua layar dibuang dan dibuat
  /// baru, termasuk pembuka smash, seperti app yang baru dibuka.
  var _run = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    LocalPhoneNotifier.onOpened.addListener(_openNotices);
    // App dibuka dari notifikasi HP sebelum widget ini ada.
    if (LocalPhoneNotifier.onOpened.value > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openNotices());
    }
  }

  @override
  void dispose() {
    LocalPhoneNotifier.onOpened.removeListener(_openNotices);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Notifikasi HP diketuk: buka halaman yang dikabarkan. Kalau halamannya
  /// tidak bisa dibuka akun ini, buka Notifikasi.
  Future<void> _openNotices() async {
    if (!mounted) return;
    final (:route, :pbId) = pushTarget(LocalPhoneNotifier.openedTopic);
    LocalPhoneNotifier.openedTopic = null;
    var open = true;
    if (route.startsWith('/admin')) {
      try {
        open = await ref.read(isAdminProvider.future);
      } on Object {
        open = false;
      }
    } else if (route.startsWith('/toko-saya')) {
      open = ref.read(ownShopProvider).hasShop;
    } else if (pbId != null) {
      open =
          ref.read(managedPbsProvider).any((p) => p.id == pbId) &&
          await ref.read(manageProvider.notifier).switchPb(pbId) == null;
    }
    if (!mounted) return;
    ref.read(routerProvider).push(open ? route : '/notifikasi');
  }

  Brightness get _wanted => resolveBrightness(
    ref.read(themeModeProvider),
    WidgetsBinding.instance.platformDispatcher.platformBrightness,
  );

  @override
  void didChangePlatformBrightness() => _apply();

  @override
  void didChangeAccessibilityFeatures() => setState(() {});

  /// Mengganti palet lalu membangun ulang semua widget. Warna YukBadmin
  /// dibaca langsung dari [YbColors], jadi widget yang tidak bergantung pada
  /// Theme juga perlu dibangun ulang. Isian form tetap tersimpan.
  void _apply() {
    final brightness = _wanted;
    if (brightness == _applied) return;
    YbColors.use(brightness);
    _applied = brightness;
    void rebuild(Element element) {
      element.markNeedsBuild();
      element.visitChildren(rebuild);
    }

    if (mounted) (context as Element).visitChildren(rebuild);
    setState(() {});
  }

  /// Gaya app diganti (iOS, Android, atau ikuti HP): mulai ulang dari halaman
  /// awal. Data tetap, karena tersimpan di provider.
  void _restart(YbLook look) {
    ybUseLook(look);
    ref.invalidate(routerProvider);
    setState(() => _run++);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(themeModeProvider, (_, _) => _apply());
    ref.listen(lookProvider, (_, look) => _restart(look));
    // Perubahan di server (mode Supabase) langsung terlihat tanpa membuka
    // ulang halaman.
    ref.watch(realtimeSyncProvider);
    // Notifikasi baru juga dikirim ke HP.
    ref.watch(phoneAlertDeliveryProvider);
    // HP ini didaftarkan ke server supaya pengingat iuran masuk walau app
    // tertutup.
    ref.watch(pushRegistrationProvider);
    // Ekspresi ikon app mengikuti lama iuran belum dibayar.
    ref.watch(appIconSyncProvider);
    if (_applied == null) {
      ybUseLook(ref.read(lookProvider));
      _applied = _wanted;
      YbColors.use(_applied!);
    }
    final dark = _applied == Brightness.dark;
    final splash = ref.watch(splashEnabledProvider);
    final signingIn = ref.watch(signingInProvider);
    return MaterialApp.router(
      key: ValueKey(_run),
      title: 'YukBadmin',
      debugShowCheckedModeBanner: false,
      theme: buildYbTheme(),
      // Semua teks app berbahasa Indonesia, jadi dialog bawaan (pemilih
      // tanggal dan jam, dsb.) juga, apa pun bahasa HP-nya.
      locale: const Locale('id'),
      supportedLocales: const [Locale('id')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: ref.watch(routerProvider),
      scrollBehavior: const _YbScrollBehavior(),
      // Ikon status bar mengikuti latar app. Layar berlatar gelap (Masuk,
      // hero detail PB) menimpanya sendiri.
      builder: (context, child) {
        final app = AnnotatedRegion<SystemUiOverlayStyle>(
          value: ybOverlay(lightStatus: dark, lightNav: dark),
          child: Stack(
            children: [
              YbCovered(covered: signingIn, child: child!),
              if (signingIn) const Positioned.fill(child: SigningInSkeleton()),
            ],
          ),
        );
        // Pembuka smash melanjutkan layar pembuka bawaan HP, lalu membuka app.
        final body = splash ? SmashSplash(child: app) : app;
        final media = MediaQuery.of(context);
        return MediaQuery(
          // "Kurangi Gerakan" di iPhone dilaporkan terpisah dari "hapus
          // animasi" di Android. Keduanya mematikan animasi app.
          data: media.copyWith(
            textScaler: YbTextScaler(media.textScaler),
            disableAnimations:
                media.disableAnimations ||
                WidgetsBinding
                    .instance
                    .platformDispatcher
                    .accessibilityFeatures
                    .reduceMotion,
          ),
          // Menekan bagian kosong menutup papan ketik. Papan angka iOS tidak
          // punya tombol selesai, jadi ini satu-satunya jalan keluarnya.
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            excludeFromSemantics: true,
            onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
            child: body,
          ),
        );
      },
    );
  }
}

/// Menggulir halaman juga menutup papan ketik.
class _YbScrollBehavior extends MaterialScrollBehavior {
  const _YbScrollBehavior();

  @override
  ScrollViewKeyboardDismissBehavior getKeyboardDismissBehavior(
    BuildContext context,
  ) => ScrollViewKeyboardDismissBehavior.onDrag;
}
