import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/platform.dart' show ybBackIcon;
import '../../app/theme.dart';
import '../../core/data/supabase_config.dart' show supabaseClientProvider;
import '../../core/widgets/court_scene.dart';
import '../../core/widgets/fit_text.dart';
import '../../core/widgets/mascot.dart';
import '../../core/widgets/yb_brand.dart';
import '../manage/pages/manage_widgets.dart' show LabeledField, YbAlertCard;
import 'racket_hero.dart';
import 'state/auth_providers.dart';

/// Membuka halaman masuk Google di browser. Setelah selesai, app dibuka lagi
/// lewat tautan balik dan router mengarahkan ke Beranda atau Preferensi. Tanpa
/// Supabase (mode lokal), yang muncul hanya pesan.
Future<void> _signInWithGoogle(
  AuthService auth,
  ScaffoldMessengerState messenger,
) async {
  final error = (await auth.signInWithGoogle()).error;
  if (error == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(error.message)));
}

/// Tombol masuk lewat Google dengan logo "G" empat warna.
class GoogleButton extends ConsumerWidget {
  const GoogleButton({
    super.key,
    this.label = 'Masuk dengan Google',
    this.quiet = false,
    this.before,
  });

  final String label;

  /// Isi abu-abu tenang, untuk di samping tombol utama. Selain itu putih
  /// bertepi tipis.
  final bool quiet;

  /// Dijalankan sebelum browser dibuka, misalnya menutup lembarnya.
  final VoidCallback? before;

  @override
  Widget build(BuildContext context, WidgetRef ref) => OutlinedButton(
    style: OutlinedButton.styleFrom(
      minimumSize: Size.fromHeight(quiet ? 50 : 54),
      backgroundColor: quiet ? YbColors.quiet : GoogleBrand.fill,
      foregroundColor: quiet ? YbColors.ink : GoogleBrand.text,
      side: quiet ? BorderSide.none : YbDepth.hairline,
    ),
    onPressed: () {
      final auth = ref.read(authServiceProvider);
      final messenger = ScaffoldMessenger.of(context);
      before?.call();
      _signInWithGoogle(auth, messenger);
    },
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const GoogleLogo(size: 20),
        const SizedBox(width: 10),
        Flexible(
          child: YbFitLabel(
            label,
            style: YbText.body(
              size: 15,
              weight: FontWeight.w700,
              color: quiet ? YbColors.ink : GoogleBrand.text,
            ),
          ),
        ),
      ],
    ),
  );
}

/// P1 Masuk. Penjelasan fitur sudah ada di pengenalan, jadi layar ini
/// cukup merek dan cara masuk.
class LoginPage extends ConsumerWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              onPressed: () => context.push('/masuk/email'),
              icon: const Icon(Icons.mail_outline_rounded, size: 19),
              label: const YbFitLabel('Masuk dengan email'),
            ),
            const SizedBox(height: 10),
            const GoogleButton(quiet: true),
            const SizedBox(height: 4),
            // Bukan cara masuk ke akun, jadi hanya teks, tanpa bentuk tombol.
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(44, 48),
                textStyle: YbText.body(size: 14, weight: FontWeight.w600),
              ),
              onPressed: () {
                ref.read(guestProvider.notifier).enter();
                context.go('/beranda');
              },
              child: const Text('Masuk tanpa akun'),
            ),
            const SizedBox(height: 24),
            Text(
              'Dengan masuk, kamu setuju Syarat dan Ketentuan.',
              textAlign: TextAlign.center,
              style: YbText.body(size: 12.5, color: YbColors.muted),
            ),
          ],
        ),
      ),
    );
    // Hero hanya memakai bagian atas, jadi tombol masuk berada dekat tengah
    // layar, tidak menempel di bawah. Di layar pendek tinggi hero tetap.
    // Seluruh layar bisa digulir, supaya teks besar tidak memotong tombol.
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, box) => ListView(
          padding: EdgeInsets.zero,
          physics: const ClampingScrollPhysics(),
          children: [
            SizedBox(
              height: box.maxHeight < 700 ? 320 : box.maxHeight * 0.59,
              child: const YbArcHero.art(child: RacketHero()),
            ),
            actions,
          ],
        ),
      ),
    );
  }
}

/// P1a Masuk atau daftar dengan email. Belum tersambung ke server: akun
/// baru ditandai belum terverifikasi sampai Supabase Auth dipasang.
class EmailSignInPage extends ConsumerStatefulWidget {
  const EmailSignInPage({super.key});

  @override
  ConsumerState<EmailSignInPage> createState() => _EmailSignInPageState();
}

class _EmailSignInPageState extends ConsumerState<EmailSignInPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  var _newAccount = false;
  var _hidden = true;
  AuthError? _authError;
  var _busy = false;

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _authError = null);
    if (!_form.currentState!.validate()) return;
    final auth = ref.read(authServiceProvider);
    final email = _email.text.trim();
    setState(() => _busy = true);
    final outcome = _newAccount
        ? await auth.register(
            name: _name.text,
            email: email,
            password: _password.text,
          )
        : await auth.signIn(email: email, password: _password.text);
    if (!mounted) return;
    setState(() => _busy = false);
    final error = outcome.error;
    if (error != null) {
      if (error.onEmail || error.onPassword) {
        setState(() => _authError = error);
      } else {
        _message(error.message);
      }
      return;
    }
    // Berhasil: HP boleh menawarkan menyimpan email dan kata sandi ini.
    TextInput.finishAutofillContext();
    if (outcome.needsVerification) {
      // Akun dibuat; masuk setelah tautan verifikasi di email dibuka.
      _password.clear();
      _switchMode(false);
      _message(
        'Akun dibuat. Buka tautan verifikasi yang kami kirim ke $email, lalu masuk.',
      );
      return;
    }
    context.go(outcome.preferencesDone ? '/beranda' : '/preferensi');
  }

  void _message(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Atur ulang kata sandi belum ada, jadi jelaskan jalan yang memang bisa
  /// dipakai sekarang.
  Future<void> _forgotPassword() {
    final google = ref.read(supabaseClientProvider) != null;
    return showDialog<void>(
      context: context,
      builder: (context) => YbAlertCard(
        title: const Text('Lupa kata sandi?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Kata sandi belum bisa diatur ulang di app ini. Yang bisa kamu coba sekarang:',
            ),
            for (final tip in [
              'Tekan ikon mata di kolom kata sandi, lalu periksa ketikanmu.',
              'Cari di kata sandi yang tersimpan di HP-mu.',
              if (google) 'Kalau dulu daftar lewat Google, kembali lalu pilih Masuk dengan Google.',
              'Kalau tetap tidak bisa, daftar dengan email lain. Data akun lama tidak ikut pindah.',
            ])
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 7, right: 10),
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: YbColors.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    Expanded(child: Text(tip)),
                  ],
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Mengerti'),
          ),
        ],
      ),
    );
  }

  void _switchMode(bool newAccount) => setState(() {
    _newAccount = newAccount;
    _authError = null;
  });

  @override
  Widget build(BuildContext context) {
    final local = ref.watch(supabaseClientProvider) == null;
    final fields = [
      if (_newAccount)
        LabeledField(
          label: 'Nama',
          child: TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.name],
            decoration: _field(
              Icons.person_outline_rounded,
              hint: 'Nama lengkap',
            ),
            autovalidateMode: AutovalidateMode.onUserInteractionIfError,
            validator: (v) => (v ?? '').trim().length < 2
                ? 'Isi namamu, minimal 2 huruf.'
                : null,
          ),
        ),
      LabeledField(
        label: 'Email',
        child: TextFormField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.username, AutofillHints.email],
          onChanged: (_) => _clearError(),
          forceErrorText: _authError?.onEmail == true
              ? _authError!.message
              : null,
          decoration: _field(
            Icons.mail_outline_rounded,
            hint: 'nama@email.com',
          ),
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          validator: (v) => _emailPattern.hasMatch((v ?? '').trim())
              ? null
              : 'Isi email yang benar, misalnya nama@email.com.',
        ),
      ),
      LabeledField(
        label: 'Kata sandi',
        child: TextFormField(
          controller: _password,
          obscureText: _hidden,
          textInputAction: TextInputAction.done,
          onChanged: (_) => _clearError(),
          forceErrorText: _authError?.onPassword == true
              ? _authError!.message
              : null,
          onFieldSubmitted: (_) => _submit(),
          autofillHints: [
            _newAccount ? AutofillHints.newPassword : AutofillHints.password,
          ],
          decoration: _field(
            Icons.lock_outline_rounded,
            hint: _newAccount ? 'Minimal 8 karakter' : null,
            suffix: IconButton(
              tooltip: _hidden
                  ? 'Tampilkan kata sandi'
                  : 'Sembunyikan kata sandi',
              onPressed: () => setState(() => _hidden = !_hidden),
              icon: Icon(
                _hidden
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 21,
                color: YbColors.muted,
              ),
            ),
          ),
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          validator: (v) {
            final value = v ?? '';
            if (!_newAccount) {
              return value.isEmpty ? 'Isi kata sandimu.' : null;
            }
            return value.length < 8 ? 'Kata sandi minimal 8 karakter.' : null;
          },
        ),
      ),
    ];
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...fields,
        if (!_newAccount)
          Transform.translate(
            offset: const Offset(0, -12),
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(48, 44),
                  textStyle: YbText.body(size: 14, weight: FontWeight.w600),
                ),
                onPressed: _forgotPassword,
                child: const Text('Lupa kata sandi?'),
              ),
            ),
          )
        else
          const SizedBox(height: 4),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          onPressed: _submit,
          child: Text(
            _busy ? 'Memuat…' : (_newAccount ? 'Buat akun' : 'Masuk'),
          ),
        ),
        // Hanya di app tanpa server (mode uji).
        if (_newAccount && local) ...[
          const SizedBox(height: 10),
          Text(
            'Akun disimpan di HP ini sampai app tersambung ke server.',
            style: YbText.label(),
            textAlign: TextAlign.center,
          ),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Row(
            spacing: 14,
            children: [
              const Expanded(child: Divider(height: 1)),
              Text('atau', style: YbText.body(size: 14, color: YbColors.muted)),
              const Expanded(child: Divider(height: 1)),
            ],
          ),
        ),
        GoogleButton(
          label: _newAccount ? 'Daftar dengan Google' : 'Masuk dengan Google',
        ),
        const Spacer(),
        const SizedBox(height: 16),
        _ModeSwitch(newAccount: _newAccount, onPressed: _switchMode),
      ],
    );
    return Scaffold(
      body: AutofillGroup(
        // Keluar tanpa berhasil masuk: jangan tawarkan menyimpan sandi.
        // Layar bisa tertutup sendiri begitu sesi masuk, sebelum [_submit]
        // selesai; itu berarti berhasil.
        onDisposeAction: _busy
            ? AutofillContextAction.commit
            : AutofillContextAction.cancel,
        child: Form(
          key: _form,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _AuthHeader(newAccount: _newAccount)),
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    24,
                    0,
                    24,
                    16 + MediaQuery.paddingOf(context).bottom,
                  ),
                  child: body,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _clearError() {
    if (_authError != null) setState(() => _authError = null);
  }

  static InputDecoration _field(IconData icon, {String? hint, Widget? suffix}) {
    return InputDecoration(
      hintText: hint,
      errorMaxLines: 3,
      prefixIcon: Icon(icon, size: 21, color: YbColors.muted),
      suffixIcon: suffix,
    );
  }
}

/// Kepala layar email: maskot di lapangan dan sapaannya. Lembar isiannya
/// menutup tepi bawahnya.
class _AuthHeader extends StatelessWidget {
  const _AuthHeader({required this.newAccount});

  final bool newAccount;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final title = newAccount ? 'Buat akun' : 'Selamat\ndatang lagi';
    final mascot = newAccount ? 148.0 : 176.0;
    return YbArcHero.art(
      child: Stack(
        children: [
          const Positioned.fill(
            child: YbCourtScene(horizon: 0.2, bright: true),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  stops: const [0.3, 0.78],
                  colors: [
                    YbPalette.light.night.withValues(alpha: 0.95),
                    YbPalette.light.night.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            right: 14,
            bottom: 30,
            child: Mascot(
              pose: newAccount ? MascotPose.ajak : MascotPose.sapa,
              height: mascot,
              enter: false,
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(left: 16, top: top + 4),
                child: YbNightIconButton(
                  icon: ybBackIcon,
                  tooltip: 'Kembali',
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
              SizedBox(height: newAccount ? 24 : 32),
              Padding(
                padding: const EdgeInsets.only(left: 24, right: 150),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: YbFitText(
                        title,
                        style: YbText.hero(
                          size: 30,
                          color: YbColors.onNight,
                          height: 1.08,
                        ),
                        minSize: 20,
                        maxLines: 2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      newAccount
                          ? 'Gratis, cukup sebentar.'
                          : 'Masuk untuk lanjut main.',
                      style: YbText.body(size: 14.5, color: YbColors.onNight),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Container(
                height: 26,
                decoration: BoxDecoration(
                  color: YbColors.bg,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(26),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "Belum punya akun? Daftar" di bawah formulir, dan sebaliknya.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.newAccount, required this.onPressed});

  final bool newAccount;
  final ValueChanged<bool> onPressed;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(
        newAccount ? 'Sudah punya akun?' : 'Belum punya akun?',
        style: YbText.body(),
      ),
      TextButton(
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          minimumSize: const Size(48, 48),
        ),
        onPressed: () => onPressed(!newAccount),
        child: Text(newAccount ? 'Masuk' : 'Daftar'),
      ),
    ],
  );
}

/// Logo "G" Google empat warna, digambar tanpa berkas gambar.
class GoogleLogo extends StatelessWidget {
  const GoogleLogo({super.key, this.size = 20});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: const CustomPaint(painter: _GooglePainter()),
    ),
  );
}

class _GooglePainter extends CustomPainter {
  const _GooglePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final stroke = w * 0.2;
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, w - stroke, w - stroke);
    Paint arc(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    const deg = 3.1415926535 / 180;
    // Sudut dari arah jam 3, searah jarum jam.
    canvas.drawArc(rect, 0 * deg, 45 * deg, false, arc(GoogleBrand.blue));
    canvas.drawArc(rect, 45 * deg, 100 * deg, false, arc(GoogleBrand.green));
    canvas.drawArc(rect, 145 * deg, 70 * deg, false, arc(GoogleBrand.yellow));
    canvas.drawArc(rect, 215 * deg, 100 * deg, false, arc(GoogleBrand.red));
    // Batang mendatar biru.
    canvas.drawRect(
      Rect.fromLTWH(w / 2, w / 2 - stroke / 2, w / 2, stroke),
      Paint()..color = GoogleBrand.blue,
    );
  }

  @override
  bool shouldRepaint(_GooglePainter oldDelegate) => false;
}
