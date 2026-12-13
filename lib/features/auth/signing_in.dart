import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';

/// True sejak akun Google dipilih sampai sesi dan profil selesai dimuat.
/// Selama itu [SigningInSkeleton] menutupi app.
class SigningInNotifier extends Notifier<bool> {
  Timer? _limit;

  @override
  bool build() {
    ref.onDispose(() => _limit?.cancel());
    return false;
  }

  void start() {
    // Jaringan macet: jangan sampai pengguna terkunci di layar ini.
    _limit?.cancel();
    _limit = Timer(const Duration(seconds: 20), finish);
    state = true;
  }

  void finish() {
    _limit?.cancel();
    state = false;
  }
}

final signingInProvider = NotifierProvider<SigningInNotifier, bool>(
  SigningInNotifier.new,
);

/// Kerangka Beranda dengan blok kosong yang berdenyut pelan, supaya terlihat
/// bahwa masuk berhasil dan isinya sedang dimuat.
class SigningInSkeleton extends StatefulWidget {
  const SigningInSkeleton({super.key});

  @override
  State<SigningInSkeleton> createState() => _SigningInSkeletonState();
}

class _SigningInSkeletonState extends State<SigningInSkeleton>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Ikut pengaturan "kurangi gerakan" di HP.
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true, min: 0.45);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget block(double height, {double? width, double radius = YbRadius.lg}) =>
        Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: YbColors.line,
            borderRadius: BorderRadius.circular(radius),
          ),
        );

    Widget row() => Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        children: [
          block(52, width: 52, radius: YbRadius.md),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                block(14, width: 160, radius: YbRadius.sm),
                const SizedBox(height: 8),
                block(12, width: 100, radius: YbRadius.sm),
              ],
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                'Berhasil masuk. Menyiapkan berandamu…',
                style: YbText.body(size: 15, weight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 20),
            FadeTransition(
              opacity: _pulse,
              child: ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: block(28, width: 190, radius: YbRadius.sm),
                    ),
                    const SizedBox(height: 16),
                    block(150),
                    const SizedBox(height: 12),
                    block(52, radius: YbRadius.pill),
                    const SizedBox(height: 12),
                    row(),
                    row(),
                    row(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
