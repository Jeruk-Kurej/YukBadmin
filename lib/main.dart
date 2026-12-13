import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/realtime_sync.dart';
import 'app/router.dart';
import 'app/smash_splash.dart';
import 'app/theme.dart';
import 'app/theme_mode.dart';
import 'core/widgets/mascot.dart';
import 'core/data/local_store.dart';
import 'core/data/supabase_config.dart';
import 'core/notifications/phone_notifications.dart';
import 'core/widgets/photo.dart';
import 'features/account/state/phone_alerts.dart';
import 'features/auth/intro_page.dart' show introEnabledProvider;
import 'features/auth/signing_in.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Cache dibuka sebelum app tampil supaya data tersimpan langsung terbaca.
  final store = await PrefsLocalStore.open();
  photoDocumentsDir = (await getApplicationDocumentsDirectory()).path;
  if (SupabaseConfig.isConfigured) {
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
  final phone = await LocalPhoneNotifier.create();
  runApp(
    ProviderScope(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        phoneNotifierProvider.overrideWithValue(phone),
        introEnabledProvider.overrideWithValue(true),
        splashEnabledProvider.overrideWithValue(true),
        mascotLoopProvider.overrideWithValue(true),
      ],
      child: const YukBadminApp(),
    ),
  );
}

class YukBadminApp extends ConsumerStatefulWidget {
  const YukBadminApp({super.key});

  @override
  ConsumerState<YukBadminApp> createState() => _YukBadminAppState();
}

class _YukBadminAppState extends ConsumerState<YukBadminApp>
    with WidgetsBindingObserver {
  Brightness? _applied;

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

  /// Notifikasi HP diketuk: buka halaman Notifikasi.
  void _openNotices() {
    if (!mounted) return;
    ref.read(routerProvider).push('/notifikasi');
  }

  Brightness get _wanted => resolveBrightness(
    ref.read(themeModeProvider),
    WidgetsBinding.instance.platformDispatcher.platformBrightness,
  );

  @override
  void didChangePlatformBrightness() => _apply();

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

  @override
  Widget build(BuildContext context) {
    ref.listen(themeModeProvider, (_, _) => _apply());
    // Perubahan di server (mode Supabase) langsung terlihat tanpa membuka
    // ulang halaman.
    ref.watch(realtimeSyncProvider);
    // Notifikasi baru juga dikirim ke HP.
    ref.watch(phoneAlertDeliveryProvider);
    if (_applied == null) {
      _applied = _wanted;
      YbColors.use(_applied!);
    }
    final dark = _applied == Brightness.dark;
    final splash = ref.watch(splashEnabledProvider);
    final signingIn = ref.watch(signingInProvider);
    return MaterialApp.router(
      title: 'YukBadmin',
      debugShowCheckedModeBanner: false,
      theme: buildYbTheme(),
      // Semua teks app berbahasa Indonesia, jadi dialog bawaan (pemilih
      // tanggal dan jam, dsb.) juga, apa pun bahasa HP-nya.
      locale: const Locale('id'),
      supportedLocales: const [Locale('id')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: ref.watch(routerProvider),
      // Ikon status bar mengikuti latar app. Layar berlatar gelap (Masuk,
      // hero detail PB) menimpanya sendiri.
      builder: (context, child) {
        final app = AnnotatedRegion<SystemUiOverlayStyle>(
          value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
          child: Stack(
            children: [
              child!,
              if (signingIn) const Positioned.fill(child: SigningInSkeleton()),
            ],
          ),
        );
        // Pembuka smash melanjutkan layar pembuka bawaan HP, lalu membuka app.
        return splash ? SmashSplash(child: app) : app;
      },
    );
  }
}
