import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../app/platform.dart';
import '../../app/theme.dart';
import '../../features/manage/pages/manage_widgets.dart'
    show confirmDestructive, confirmProceed;
import 'action_sheet.dart';
import 'motion.dart';

enum PhotoSource { camera, gallery }

/// Mengambil foto dan menyimpannya di folder app. Mengembalikan path berkas,
/// atau null kalau pengguna batal. Nanti diganti unggah ke Supabase Storage.
abstract interface class PhotoPicker {
  Future<String?> pick(PhotoSource source);
}

class DevicePhotoPicker implements PhotoPicker {
  const DevicePhotoPicker();

  @override
  Future<String?> pick(PhotoSource source) async {
    final file = await ImagePicker().pickImage(
      source: source == PhotoSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (file == null) return null;
    final cropped = await cropPhoto(file.path);
    if (cropped == null) return null;
    // Berkas dari picker bisa dihapus sistem, jadi salin ke folder app.
    final dir = Directory(
      p.join((await getApplicationDocumentsDirectory()).path, 'foto'),
    );
    await dir.create(recursive: true);
    final target = p.join(
      dir.path,
      '${DateTime.now().microsecondsSinceEpoch}${p.extension(cropped)}',
    );
    await File(cropped).copy(target);
    return target;
  }
}

/// Pilihan rasio di layar potong foto. Nama bawaan paket ("original",
/// "square") tampil dalam bahasa Inggris, jadi diberi nama sendiri.
const cropPresets = <CropAspectRatioPresetData>[
  _CropPreset('Asli'),
  _CropPreset('Persegi', (1, 1)),
  CropAspectRatioPreset.ratio4x3,
  // Tegak, untuk foto orang dan poster.
  _CropPreset('3:4', (3, 4)),
  CropAspectRatioPreset.ratio16x9,
];

/// Satu pilihan rasio. Tanpa [data] berarti mengikuti bentuk asli foto.
class _CropPreset implements CropAspectRatioPresetData {
  const _CropPreset(this.name, [this.data]);
  @override
  final String name;
  @override
  final (int, int)? data;
}

/// Membuka layar potong bawaan sistem (di iOS sama dengan app Foto) dengan
/// pilihan rasio Asli, Persegi, 4:3, 3:4, dan 16:9, ditambah bingkai bebas
/// dan putar. Mengembalikan path hasil potongan, atau null kalau batal.
/// Kalau layar potong gagal dibuka, foto asli dipakai apa adanya.
Future<String?> cropPhoto(String path) async {
  try {
    final result = await ImageCropper().cropImage(
      sourcePath: path,
      maxWidth: 1600,
      maxHeight: 1600,
      compressQuality: 85,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Potong foto',
          toolbarColor: YbColors.surface,
          toolbarWidgetColor: YbColors.ink,
          statusBarLight: !YbColors.isDark,
          navBarLight: !YbColors.isDark,
          backgroundColor: YbColors.bg,
          activeControlsWidgetColor: YbColors.primary,
          initAspectRatio: cropPresets.first,
          lockAspectRatio: false,
          aspectRatioPresets: cropPresets,
        ),
        IOSUiSettings(
          doneButtonTitle: 'Selesai',
          cancelButtonTitle: 'Batal',
          aspectRatioPresets: cropPresets,
        ),
      ],
    );
    return result?.path;
  } catch (_) {
    return path;
  }
}

final photoPickerProvider = Provider<PhotoPicker>(
  (ref) => const DevicePhotoPicker(),
);

/// Hasil memilih foto: path baru, atau null kalau foto dihapus.
typedef PhotoChange = ({String? path});

/// Menampilkan pilihan kamera, galeri, atau hapus foto, lalu menjalankannya.
/// Mengembalikan null kalau pengguna batal.
Future<PhotoChange?> changePhoto(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  String? current,
}) async {
  final hasPhoto = current != null && current.isNotEmpty;
  final choice = await showYbActionSheet<String>(
    context,
    title: title,
    message: hasPhoto
        ? 'Lihat, ganti, atau hapus foto yang sekarang.'
        : 'Ambil foto baru atau pilih yang sudah ada.',
    actions: [
      if (hasPhoto) (label: 'Lihat foto', value: 'view'),
      (label: 'Ambil foto', value: 'camera'),
      (label: 'Pilih dari galeri', value: 'gallery'),
      if (hasPhoto) (label: 'Hapus foto', value: 'remove'),
    ],
    destructiveValue: 'remove',
  );
  if (choice == null || !context.mounted) return null;

  if (choice == 'view') {
    await showPhotoViewer(context, [current!]);
    return null;
  }

  if (choice == 'remove') {
    final ok = await confirmDestructive(
      context,
      title: 'Hapus foto ini?',
      message: 'Foto dihapus dari profil. Kamu bisa menambahkan foto lain kapan saja.',
      confirmLabel: 'Hapus foto',
    );
    return ok ? (path: null) : null;
  }

  try {
    final path = await ref
        .read(photoPickerProvider)
        .pick(choice == 'camera' ? PhotoSource.camera : PhotoSource.gallery);
    return path == null ? null : (path: path);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Foto tidak bisa dibuka. Izinkan akses kamera atau galeri di Pengaturan, lalu coba lagi.',
          ),
        ),
      );
    }
    return null;
  }
}

/// Folder dokumen app, diisi sekali di `main`.
String? photoDocumentsDir;

/// Path foto yang masih bisa dibuka. Di iOS letak folder app bisa berubah
/// setelah update, jadi foto yang disalin app dicari lagi berdasarkan nama
/// berkasnya di folder foto yang sekarang.
String resolvePhotoPath(String path, String? documentsDir) {
  if (documentsDir == null ||
      p.basename(p.dirname(path)) != 'foto' ||
      File(path).existsSync()) {
    return path;
  }
  return p.join(documentsDir, 'foto', p.basename(path));
}

/// Awalan path berkas di Supabase Storage (`storage://bucket/path`).
const storagePrefix = 'storage://';

/// Membuat tautan bertanda tangan untuk `bucket/path`. Diisi saat Supabase
/// aktif; null berarti tidak ada server.
Future<String?> Function(String bucketPath)? signedPhotoUrl;

/// Tautan yang sudah dibuat, supaya tidak diminta lagi setiap kali halamannya
/// dibangun ulang. Berlaku satu jam, jadi dibuat baru setelah 50 menit.
final _links = <String, ({DateTime at, Future<String?> url})>{};

Future<String?> _signedLink(String bucketPath) {
  final now = DateTime.now();
  final known = _links[bucketPath];
  if (known != null && now.difference(known.at).inMinutes < 50) {
    return known.url;
  }
  final url = signedPhotoUrl!(bucketPath);
  _links[bucketPath] = (at: now, url: url);
  // Yang gagal dicoba lagi saat halamannya dibuka lagi.
  url.then(
    (link) {
      if (link == null) _links.remove(bucketPath);
    },
    onError: (Object _) {
      _links.remove(bucketPath);
    },
  );
  return url;
}

/// Foto dari server atau dari berkas di HP. Kalau [path] kosong atau fotonya
/// tidak bisa dibuka, [fallback] yang ditampilkan.
class YbPhoto extends StatelessWidget {
  const YbPhoto({
    super.key,
    required this.path,
    required this.fallback,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.expand = true,
    this.thumb = false,
  });

  final String? path;
  final Widget fallback;
  final BoxFit fit;

  /// Kalau false, foto mengikuti perbandingan ukurannya sendiri dan tidak
  /// memenuhi ruang yang tersedia (dipakai di jendela foto).
  final bool expand;

  /// Bagian foto yang tetap terlihat saat dipotong [fit].
  final Alignment alignment;

  /// Foto kecil, paling lebar sepertiga layar: avatar, logo, pin peta, galeri,
  /// dan gambar di baris daftar.
  final bool thumb;

  /// Lebar foto kecil saat dibaca, dalam piksel.
  static const _small = 360;

  /// Lebar foto di halaman saat dibaca, dalam piksel. Foto dari kamera jauh
  /// lebih besar dari layar HP, dan membacanya utuh menghabiskan memori HP
  /// lama. Sedikit lebih lebar dari layar, karena foto mendatar diperbesar
  /// sampai menutup kepala halaman yang tinggi.
  static int _wide(BuildContext context) =>
      (MediaQuery.sizeOf(context).width *
              MediaQuery.devicePixelRatioOf(context) *
              1.25)
          .round();

  /// [full] yang sudah dibaca lebih kecil untuk halaman di belakangnya.
  static ImageProvider? _known(BuildContext context, ImageProvider full) {
    for (final width in [_wide(context), _small]) {
      final small = ResizeImage(full, width: width);
      var ready = false;
      small
          .obtainKey(ImageConfiguration.empty)
          .then(
            (key) => ready = PaintingBinding.instance.imageCache
                .statusForKey(key)
                .tracked,
          );
      if (ready) return small;
    }
    return null;
  }

  Widget _image(BuildContext context, ImageProvider full) {
    Widget show(ImageProvider photo, {Widget? meanwhile}) => Image(
      image: photo,
      fit: fit,
      alignment: alignment,
      width: expand ? double.infinity : null,
      height: expand ? double.infinity : null,
      frameBuilder: meanwhile == null
          ? null
          : (_, child, frame, _) => frame == null ? meanwhile : child,
      errorBuilder: (_, _, _) => meanwhile ?? fallback,
    );
    if (expand) {
      return show(ResizeImage(full, width: thumb ? _small : _wide(context)));
    }
    // Jendela foto memakai foto utuh supaya tetap tajam saat diperbesar.
    // Selagi dimuat, yang tadi terlihat di halamannya langsung tampil.
    final known = _known(context, full);
    return show(full, meanwhile: known == null ? null : show(known));
  }

  @override
  Widget build(BuildContext context) {
    if (path == null || path!.isEmpty) return fallback;
    final p = path!;
    if (p.startsWith('http')) return _image(context, NetworkImage(p));
    if (p.startsWith(storagePrefix)) {
      // Berkas di bucket privat (bukti transfer): tautan bertanda tangan.
      if (signedPhotoUrl == null) return fallback;
      return FutureBuilder<String?>(
        future: _signedLink(p.substring(storagePrefix.length)),
        builder: (context, snap) => snap.data == null
            ? fallback
            : _image(context, NetworkImage(snap.data!)),
      );
    }
    return _image(
      context,
      FileImage(File(resolvePhotoPath(p, photoDocumentsDir))),
    );
  }
}

/// Lingkaran foto dengan tombol kamera kecil, untuk logo dan foto profil.
class PhotoCircle extends StatelessWidget {
  const PhotoCircle({
    super.key,
    required this.path,
    required this.fallback,
    required this.onTap,
    required this.tooltip,
    this.size = 76,
  });

  final String? path;
  final Widget fallback;
  final VoidCallback onTap;
  final String tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Stack(
              children: [
                ClipOval(
                  child: SizedBox(
                    width: size,
                    height: size,
                    child: YbPhoto(path: path, fallback: fallback, thumb: true),
                  ),
                ),
                // Tanpa foto, isi lingkaran sudah berupa ikon kamera; lencana
                // hanya dipakai kalau ada foto atau inisial.
                if (path != null || fallback is! PhotoPlaceholder)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: YbColors.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: YbColors.surface, width: 2),
                      ),
                      child: Icon(
                        Icons.photo_camera_outlined,
                        size: 14,
                        color: YbColors.onPrimary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lingkaran ikon kamera, dipakai sebagai isi [PhotoCircle] tanpa foto.
class PhotoPlaceholder extends StatelessWidget {
  const PhotoPlaceholder({super.key, this.icon = Icons.photo_camera_outlined});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: YbColors.primarySoft,
      alignment: Alignment.center,
      child: Icon(icon, color: YbColors.primary, size: 28),
    );
  }
}

/// Deretan foto yang bisa ditambah, dihapus, dan dipilih foto utamanya,
/// misalnya foto PB atau foto produk. Foto pertama adalah foto utama.
class PhotoStrip extends ConsumerWidget {
  const PhotoStrip({
    super.key,
    required this.paths,
    required this.onChanged,
    this.max = 6,
    this.addTitle = 'Tambah foto PB',
    this.removeMessage = 'Foto tidak lagi tampil di halaman PB.',
    this.coverLabel = 'Sampul',
  });

  final List<String> paths;
  final ValueChanged<List<String>> onChanged;
  final int max;
  final String addTitle;
  final String removeMessage;

  /// Label di foto pertama, misalnya "Sampul" atau "Utama".
  final String coverLabel;

  /// Sisi kotak foto. Dua kali area sentuh tombol hapus, supaya menekan
  /// tengah foto tidak mengenai tombol itu.
  static const _side = 96.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> add() async {
      final change = await changePhoto(context, ref, title: addTitle);
      final path = change?.path;
      if (path != null) onChanged([...paths, path]);
    }

    Future<void> remove(int index) async {
      final ok = await confirmDestructive(
        context,
        title: 'Hapus foto ini?',
        message: removeMessage,
        confirmLabel: 'Hapus foto',
      );
      if (ok) onChanged([...paths]..removeAt(index));
    }

    Future<void> makeCover(int index) async {
      final ok = await confirmProceed(
        context,
        title: 'Jadikan ${coverLabel.toLowerCase()}?',
        message: 'Foto ini dipindah ke urutan pertama dan tampil paling depan.',
        confirmLabel: 'Jadikan ${coverLabel.toLowerCase()}',
      );
      if (ok) onChanged([paths[index], ...paths]..removeAt(index + 1));
    }

    return SizedBox(
      height: _side,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: paths.length + (paths.length < max ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          if (i == paths.length) {
            return Tooltip(
              message: 'Tambah foto',
              child: InkWell(
                borderRadius: BorderRadius.circular(YbRadius.sm),
                onTap: add,
                child: Container(
                  width: _side,
                  decoration: BoxDecoration(
                    color: YbColors.surface,
                    borderRadius: BorderRadius.circular(YbRadius.sm),
                    border: Border.all(color: YbColors.line, width: 1.5),
                  ),
                  child: Icon(
                    Icons.add_a_photo_outlined,
                    color: YbColors.muted,
                  ),
                ),
              ),
            );
          }
          return SizedBox(
            width: _side,
            child: Stack(
              children: [
                Semantics(
                  button: i > 0,
                  label: i == 0
                      ? 'Foto ${i + 1}, $coverLabel'
                      : 'Foto ${i + 1}. Tekan untuk menjadikan '
                            '${coverLabel.toLowerCase()}.',
                  excludeSemantics: true,
                  onTap: i == 0 ? null : () => makeCover(i),
                  child: GestureDetector(
                    onTap: i == 0 ? null : () => makeCover(i),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(YbRadius.sm),
                      child: SizedBox.expand(
                        child: YbPhoto(
                          path: paths[i],
                          thumb: true,
                          fallback: const PhotoPlaceholder(
                            icon: Icons.broken_image_outlined,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (i == 0)
                  Positioned(
                    left: 4,
                    bottom: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: YbColors.night.withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(YbRadius.pill),
                      ),
                      child: Text(
                        coverLabel,
                        style: YbText.body(size: 11, color: YbColors.onNight),
                      ),
                    ),
                  ),
                Positioned(
                  right: 0,
                  top: 0,
                  child: IconButton(
                    tooltip: 'Hapus foto ${i + 1}',
                    onPressed: () => remove(i),
                    // Lingkarannya tetap kecil supaya foto tidak tertutup,
                    // area sentuhnya penuh.
                    style: IconButton.styleFrom(
                      fixedSize: Size.square(ybMinTap),
                      minimumSize: Size.square(ybMinTap),
                      padding: const EdgeInsets.all(4),
                      alignment: Alignment.topRight,
                    ),
                    icon: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: YbColors.surface,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.close, size: 16, color: YbColors.ink),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Galeri foto untuk dilihat pemain. Tekan foto untuk memperbesar.
class PhotoGallery extends StatelessWidget {
  const PhotoGallery({super.key, required this.paths});

  final List<String> paths;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: paths.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) => Semantics(
          button: true,
          label: 'Foto ${i + 1} dari ${paths.length}. Tekan untuk memperbesar.',
          excludeSemantics: true,
          onTap: () => showPhotoViewer(context, paths, initialIndex: i),
          child: InkWell(
            borderRadius: BorderRadius.circular(YbRadius.sm),
            onTap: () => showPhotoViewer(context, paths, initialIndex: i),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(YbRadius.sm),
              child: SizedBox(
                width: 120,
                child: YbPhoto(
                  path: paths[i],
                  thumb: true,
                  fallback: const PhotoPlaceholder(
                    icon: Icons.broken_image_outlined,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Penanda urutan foto, misalnya "2/5", di atas foto.
class PhotoCounter extends StatelessWidget {
  const PhotoCounter({super.key, required this.index, required this.count});

  final int index;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Foto ${index + 1} dari $count',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: YbColors.night.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(YbRadius.pill),
        ),
        child: Text(
          '${index + 1}/$count',
          style: YbText.body(
            size: 12,
            weight: FontWeight.w600,
            color: YbColors.onNight,
          ),
        ),
      ),
    );
  }
}

/// Foto yang digeser sendiri ke samping (seperti halaman produk di toko
/// online), dengan penanda "2/5". Tekan untuk melihat layar penuh. Tanpa
/// foto, [fallback] yang tampil. Tidak bergeser otomatis.
class PhotoCarousel extends StatefulWidget {
  const PhotoCarousel({
    super.key,
    required this.paths,
    required this.fallback,
    this.semanticLabel,
  });

  final List<String> paths;
  final Widget fallback;
  final String? semanticLabel;

  @override
  State<PhotoCarousel> createState() => _PhotoCarouselState();
}

class _PhotoCarouselState extends State<PhotoCarousel> {
  final _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final paths = widget.paths;
    if (paths.isEmpty) return widget.fallback;
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          controller: _controller,
          itemCount: paths.length,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (_, i) => Semantics(
            image: true,
            button: true,
            label:
                '${widget.semanticLabel ?? 'Foto'}, ${i + 1} dari '
                '${paths.length}. Tekan untuk memperbesar.',
            excludeSemantics: true,
            onTap: () => showPhotoViewer(context, paths, initialIndex: i),
            child: GestureDetector(
              onTap: () => showPhotoViewer(context, paths, initialIndex: i),
              child: YbPhoto(path: paths[i], fallback: widget.fallback),
            ),
          ),
        ),
        if (paths.length > 1)
          Positioned(
            right: 12,
            bottom: 12,
            child: PhotoCounter(index: _index, count: paths.length),
          ),
      ],
    );
  }
}

/// Membuat [child] bisa ditekan untuk membuka [paths] di jendela foto.
/// Tanpa foto, [child] tampil apa adanya.
class ZoomablePhoto extends StatelessWidget {
  const ZoomablePhoto({
    super.key,
    required this.paths,
    required this.child,
    this.label = 'Perbesar foto',
    this.circle = false,
  });

  final List<String?> paths;
  final Widget child;
  final String label;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final list = [
      for (final p in paths)
        if (p != null && p.isNotEmpty) p,
    ];
    if (list.isEmpty) return child;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showPhotoViewer(context, list),
        child: child,
      ),
    );
  }
}

/// Membuka foto dalam jendela di atas layar: geser ke samping untuk foto lain,
/// cubit untuk memperbesar. Tutup lewat tombol X atau tekan di luar foto.
Future<void> showPhotoViewer(
  BuildContext context,
  List<String> paths, {
  int initialIndex = 0,
}) {
  final list = paths.where((p) => p.isNotEmpty).toList();
  if (list.isEmpty) return Future.value();
  return Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black87,
      barrierDismissible: true,
      barrierLabel: 'Tutup foto',
      transitionDuration: YbMotion.of(
        context,
        const Duration(milliseconds: 300),
      ),
      reverseTransitionDuration: YbMotion.of(
        context,
        const Duration(milliseconds: 300),
      ),
      pageBuilder: (_, _, _) => _PhotoViewer(
        paths: list,
        initialIndex: initialIndex.clamp(0, list.length - 1),
      ),
      transitionsBuilder: (_, animation, _, child) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: 0.94, end: 1.0).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
          ),
          child: child,
        ),
      ),
    ),
  );
}

class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer({required this.paths, required this.initialIndex});

  final List<String> paths;
  final int initialIndex;

  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  late final _controller = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final paths = widget.paths;
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: paths.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) => InteractiveViewer(
              maxScale: 4,
              // Sentuhan di area gelap menutup jendela; sentuhan di foto tidak.
              child: GestureDetector(
                key: ValueKey('latar-foto-$i'),
                behavior: HitTestBehavior.opaque,
                onTap: _close,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 64, 16, 32),
                    child: Center(
                      child: GestureDetector(
                        onTap: () {},
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(YbRadius.md),
                          child: YbPhoto(
                            path: paths[i],
                            fit: BoxFit.contain,
                            expand: false,
                            fallback: const SizedBox(
                              width: 220,
                              height: 220,
                              child: PhotoPlaceholder(
                                icon: Icons.broken_image_outlined,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  if (paths.length > 1)
                    PhotoCounter(index: _index, count: paths.length),
                  const Spacer(),
                  IconButton.filledTonal(
                    tooltip: 'Tutup foto',
                    onPressed: _close,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
