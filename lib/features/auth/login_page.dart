import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/widgets/yb_brand.dart';
import '../../core/widgets/yb_widgets.dart';
import '../manage/pages/manage_widgets.dart' show LabeledField, PageHeader;
import '../pb/state/providers.dart';
import 'state/auth_providers.dart';

/// P1 Masuk. Penjelasan fitur sudah ada di pengenalan, jadi layar ini
/// cukup merek, satu kalimat, dan cara masuk.
class LoginPage extends ConsumerWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pbCount = ref.watch(nearbyPbProvider).value?.length;
    final area = ref.watch(preferencesProvider).area;

    final hero = YbArcHero(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      child: _HeroContent(pbCount: pbCount, area: area),
    );
    final actions = SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 32, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: () => context.push('/masuk/email'),
              icon: const Icon(Icons.mail_outline_rounded),
              label: const Text('Masuk dengan email'),
            ),
            const _OrDivider(),
            // Tombol Google mengikuti pedoman merek Google: latar
            // putih (gelap di mode gelap), garis abu-abu, logo "G".
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: GoogleBrand.fill,
                foregroundColor: GoogleBrand.text,
                side: BorderSide(color: GoogleBrand.stroke),
              ),
              // Halaman masuk Google dibuka di browser. Setelah
              // selesai, app dibuka lagi lewat tautan balik dan router
              // mengarahkan ke Beranda atau Preferensi. Tanpa Supabase
              // (mode lokal), yang muncul hanya pesan.
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final outcome = await ref
                    .read(authServiceProvider)
                    .signInWithGoogle();
                final error = outcome.error;
                if (error == null) return;
                messenger
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(content: Text(error.message)));
              },
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const GoogleLogo(size: 20),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      'Lanjut dengan Google',
                      overflow: TextOverflow.ellipsis,
                      style: YbText.body(
                        size: 16,
                        weight: FontWeight.w600,
                        color: GoogleBrand.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Dengan masuk, kamu setuju dengan Syarat dan Ketentuan YukBadmin.',
              textAlign: TextAlign.center,
              style: YbText.label(),
            ),
          ],
        ),
      ),
    );
    // Hero hanya memakai bagian atas, jadi tombol masuk berada dekat tengah
    // layar, tidak menempel di bawah. Di layar pendek tinggi hero tetap.
    // Seluruh layar bisa digulir, supaya teks besar tidak memotong tombol.
    return Scaffold(
      body: Stack(
        children: [
          LayoutBuilder(
            builder: (context, box) => ListView(
              padding: EdgeInsets.zero,
              physics: const ClampingScrollPhysics(),
              children: [
                SizedBox(
                  height: box.maxHeight < 700 ? 340 : box.maxHeight * 0.58,
                  child: hero,
                ),
                actions,
              ],
            ),
          ),
          // Bukan cara masuk, jadi tidak diberi bentuk tombol masuk: tautan
          // kecil di pojok kanan atas, seperti "lewati" di app lain.
          Positioned(
            top: 0,
            right: 8,
            child: SafeArea(
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: YbColors.onNight,
                  minimumSize: const Size(44, 44),
                ),
                onPressed: () {
                  ref.read(guestProvider.notifier).enter();
                  context.go('/beranda');
                },
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: const Text('Masuk tanpa akun'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pemisah "atau" di antara dua cara masuk.
class _OrDivider extends StatelessWidget {
  const _OrDivider();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        const Expanded(child: Divider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text('atau', style: YbText.label()),
        ),
        const Expanded(child: Divider()),
      ],
    ),
  );
}

class _HeroContent extends StatelessWidget {
  const _HeroContent({required this.pbCount, required this.area});

  final int? pbCount;
  final String area;

  @override
  Widget build(BuildContext context) {
    // Di layar pendek atau teks besar, isi diperkecil supaya tidak terpotong.
    return LayoutBuilder(
      builder: (context, box) => Align(
        alignment: Alignment.bottomLeft,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.bottomLeft,
          child: SizedBox(
            width: box.maxWidth,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const YbLogoMark(width: 72, onDark: true),
                const SizedBox(height: 16),
                Semantics(
                  header: true,
                  child: Text(
                    'YukBadmin',
                    style: YbText.hero(size: 44, color: YbColors.onNight),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Main badminton bareng PB, lebih rutin.',
                  style: YbText.body(
                    size: 17,
                    color: YbColors.onNight.withValues(alpha: 0.85),
                  ),
                ),
                if (pbCount != null && pbCount! > 0) ...[
                  const SizedBox(height: 20),
                  // Angka asli dari daftar PB, bukan angka karangan.
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: YbBrand.nightRaised,
                      borderRadius: BorderRadius.circular(YbRadius.pill),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.groups_rounded,
                          size: 18,
                          color: YbColors.accent,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '$pbCount PB aktif di $area',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: YbText.body(
                              size: 14,
                              weight: FontWeight.w600,
                              color: YbColors.onNight,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 28),
              ],
            ),
          ),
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

  void _switchMode(bool newAccount) => setState(() {
    _newAccount = newAccount;
    _authError = null;
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: YbCollapsingTitle(
        title: _newAccount ? 'Daftar' : 'Masuk',
        back: true,
        child: SafeArea(
          child: Form(
            key: _form,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeader(title: _newAccount ? 'Daftar' : 'Masuk'),
                  const SizedBox(height: 12),
                  YbPageTitle(
                    _newAccount ? 'Buat akun' : 'Masuk dengan email',
                    subtitle: _newAccount
                        ? 'Akun disimpan di HP ini sampai app tersambung ke server.'
                        : 'Pakai email yang sudah terdaftar.',
                  ),
                  const SizedBox(height: 20),
                  YbSegmented<bool>(
                    options: const [
                      (false, 'Masuk', null),
                      (true, 'Daftar', null),
                    ],
                    selected: _newAccount,
                    onChanged: _switchMode,
                  ),
                  const SizedBox(height: 20),
                  if (_newAccount)
                    LabeledField(
                      label: 'Nama',
                      child: TextFormField(
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.name],
                        decoration: const InputDecoration(
                          hintText: 'Nama lengkap',
                        ),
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
                      autofillHints: const [AutofillHints.email],
                      onChanged: (_) {
                        if (_authError != null) {
                          setState(() => _authError = null);
                        }
                      },
                      forceErrorText: _authError?.onEmail == true
                          ? _authError!.message
                          : null,
                      decoration: const InputDecoration(
                        hintText: 'nama@email.com',
                        errorMaxLines: 3,
                      ),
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
                      onChanged: (_) {
                        if (_authError != null) {
                          setState(() => _authError = null);
                        }
                      },
                      forceErrorText: _authError?.onPassword == true
                          ? _authError!.message
                          : null,
                      onFieldSubmitted: (_) => _submit(),
                      autofillHints: [
                        _newAccount
                            ? AutofillHints.newPassword
                            : AutofillHints.password,
                      ],
                      decoration: InputDecoration(
                        hintText: _newAccount ? 'Minimal 8 karakter' : null,
                        errorMaxLines: 3,
                        suffixIcon: IconButton(
                          tooltip: _hidden
                              ? 'Tampilkan kata sandi'
                              : 'Sembunyikan kata sandi',
                          onPressed: () => setState(() => _hidden = !_hidden),
                          icon: Icon(
                            _hidden
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (v) {
                        final value = v ?? '';
                        if (!_newAccount) {
                          return value.isEmpty ? 'Isi kata sandimu.' : null;
                        }
                        return value.length < 8
                            ? 'Kata sandi minimal 8 karakter.'
                            : null;
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: _submit,
                    child: Text(
                      _busy ? 'Memuat…' : (_newAccount ? 'Buat akun' : 'Masuk'),
                    ),
                  ),
                  if (!_newAccount)
                    TextButton(
                      onPressed: () => ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Atur ulang kata sandi tersedia setelah app tersambung ke server.',
                            ),
                          ),
                        ),
                      child: const Text('Lupa kata sandi?'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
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
