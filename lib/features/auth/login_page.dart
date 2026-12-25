import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/data/supabase_config.dart' show supabaseClientProvider;
import '../../core/widgets/fit_text.dart';
import '../../core/widgets/yb_brand.dart';
import '../../core/widgets/yb_widgets.dart';
import '../manage/pages/manage_widgets.dart' show LabeledField, YbAlertCard;
import 'racket_hero.dart';
import 'state/auth_providers.dart';

/// P1 Masuk. Penjelasan fitur sudah ada di pengenalan, jadi layar ini
/// cukup merek, satu kalimat, dan cara masuk.
class LoginPage extends ConsumerWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const hero = YbArcHero.art(child: RacketHero(bottomInset: 34));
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
              label: const YbFitLabel('Masuk dengan email'),
            ),
            const SizedBox(height: 10),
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
                    child: YbFitLabel(
                      'Masuk dengan Google',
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
            // Bukan cara masuk ke akun, jadi hanya teks, tanpa bentuk tombol.
            // Teksnya dirapatkan ke atas supaya terbaca satu kelompok dengan
            // tombol masuk, sementara area sentuhnya tetap setinggi 48.
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(44, 48),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                alignment: Alignment.topCenter,
              ),
              onPressed: () {
                ref.read(guestProvider.notifier).enter();
                context.go('/beranda');
              },
              child: const Text('Masuk tanpa akun'),
            ),
            // Catatan syarat menempel di bawah layar, terpisah dari pilihan.
            const Spacer(),
            const SizedBox(height: 12),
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
      body: LayoutBuilder(
        builder: (context, box) => CustomScrollView(
          physics: const ClampingScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: SizedBox(
                height: box.maxHeight < 700 ? 340 : box.maxHeight * 0.58,
                child: hero,
              ),
            ),
            SliverFillRemaining(hasScrollBody: false, child: actions),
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
    const title = 'Pakai email';
    final local = ref.watch(supabaseClientProvider) == null;
    return Scaffold(
      body: YbCollapsingTitle(
        title: title,
        back: true,
        child: AutofillGroup(
          // Keluar tanpa berhasil masuk: jangan tawarkan menyimpan sandi.
          // Layar bisa tertutup sendiri begitu sesi masuk, sebelum [_submit]
          // selesai; itu berarti berhasil.
          onDisposeAction: _busy
              ? AutofillContextAction.commit
              : AutofillContextAction.cancel,
          child: Form(
            key: _form,
            child: Builder(
              builder: (context) => SingleChildScrollView(
                padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    YbNightHeader(
                      title: title,
                      bottom: YbNightSegmented<bool>(
                        options: const [(false, 'Masuk'), (true, 'Daftar')],
                        selected: _newAccount,
                        onChanged: _switchMode,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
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
                                autovalidateMode:
                                    AutovalidateMode.onUserInteractionIfError,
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
                              autofillHints: const [
                                AutofillHints.username,
                                AutofillHints.email,
                              ],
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
                              autovalidateMode:
                                  AutovalidateMode.onUserInteractionIfError,
                              validator: (v) =>
                                  _emailPattern.hasMatch((v ?? '').trim())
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
                                hintText: _newAccount
                                    ? 'Minimal 8 karakter'
                                    : null,
                                errorMaxLines: 3,
                                suffixIcon: IconButton(
                                  tooltip: _hidden
                                      ? 'Tampilkan kata sandi'
                                      : 'Sembunyikan kata sandi',
                                  onPressed: () =>
                                      setState(() => _hidden = !_hidden),
                                  icon: Icon(
                                    _hidden
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                              ),
                              autovalidateMode:
                                  AutovalidateMode.onUserInteractionIfError,
                              validator: (v) {
                                final value = v ?? '';
                                if (!_newAccount) {
                                  return value.isEmpty
                                      ? 'Isi kata sandimu.'
                                      : null;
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
                              _busy
                                  ? 'Memuat…'
                                  : (_newAccount ? 'Buat akun' : 'Masuk'),
                            ),
                          ),
                          if (!_newAccount)
                            TextButton(
                              onPressed: _forgotPassword,
                              child: const Text('Lupa kata sandi?'),
                            )
                          // Hanya di app tanpa server (mode uji).
                          else if (local) ...[
                            const SizedBox(height: 12),
                            Text(
                              'Akun disimpan di HP ini sampai app tersambung ke server.',
                              style: YbText.body(
                                size: 13,
                                color: YbColors.muted,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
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
