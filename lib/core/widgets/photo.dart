import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show OpacityLayer, PipelineOwner, RenderProxyBox;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../app/platform.dart';
import '../../app/theme.dart';
import '../data/photo_cache.dart';
import '../../features/manage/pages/manage_widgets.dart'
    show confirmDestructive, confirmProceed;
import 'action_sheet.dart';
import 'delete_button.dart';
import 'fit_text.dart' show ybWithText;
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
      if (hasPhoto)
        (label: 'Lihat foto', icon: Icons.visibility_outlined, value: 'view'),
      (label: 'Ambil foto', icon: Icons.photo_camera_outlined, value: 'camera'),
      (
        label: 'Pilih dari galeri',
        icon: Icons.photo_library_outlined,
        value: 'gallery',
      ),
      if (hasPhoto)
        (label: 'Hapus foto', icon: YbDeleteButton.icon, value: 'remove'),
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
      message: 'Kamu bisa menambahkan foto lain kapan saja.',
      confirmLabel: 'Hapus foto',
    );
    return ok ? (path: null) : null;
  }

  final path = await pickPhoto(
    context,
    ref,
    choice == 'camera' ? PhotoSource.camera : PhotoSource.gallery,
  );
  return path == null ? null : (path: path);
}

/// Membuka kamera atau galeri. Null kalau pengguna batal, atau kalau izinnya
/// belum ada (jalan keluarnya langsung disebut).
Future<String?> pickPhoto(
  BuildContext context,
  WidgetRef ref,
  PhotoSource source,
) async {
  try {
    return await ref.read(photoPickerProvider).pick(source);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text(photoDenied)));
    }
    return null;
  }
}

/// Kamera atau galeri tidak bisa dibuka, hampir selalu karena izinnya.
const photoDenied =
    'Foto tidak bisa dibuka. Izinkan akses kamera atau galeri di Pengaturan, '
    'lalu coba lagi.';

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
    this.ownHeight = false,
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

  /// Selebar tempatnya, tingginya mengikuti perbandingan fotonya di antara
  /// tinggi terkecil dan terbesar yang diberikan. Untuk poster.
  final bool ownHeight;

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
  static ImageProvider? _known(ImageProvider full, List<int> widths) {
    for (final width in widths) {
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
      height: expand && !ownHeight ? double.infinity : null,
      frameBuilder: meanwhile == null
          ? null
          : (_, child, frame, _) => frame == null ? meanwhile : child,
      errorBuilder: (_, _, _) => meanwhile ?? fallback,
    );
    if (expand && thumb) return show(ResizeImage(full, width: _small));
    // Jendela foto memakai foto utuh supaya tetap tajam saat diperbesar.
    // Selagi dimuat, yang tadi terlihat di layar sebelumnya langsung tampil.
    final wide = _wide(context);
    final known = _known(full, [if (!expand) wide, _small]);
    return show(
      expand ? ResizeImage(full, width: wide) : full,
      meanwhile: known == null ? null : show(known),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (path == null || path!.isEmpty) return fallback;
    final p = path!;
    if (p.startsWith('http')) {
      final cache = photoCache;
      return _image(
        context,
        cache == null ? NetworkImage(p) : SavedPhoto(p, cache),
      );
    }
    if (p.startsWith(storagePrefix)) {
      // Berkas di bucket privat (bukti transfer): tautan bertanda tangan, dan
      // tidak disimpan di HP.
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

/// "Ganti …" dan ikon tong sampah di bawah atau di samping sebuah foto.
class PhotoActions extends StatelessWidget {
  const PhotoActions({
    super.key,
    required this.noun,
    required this.onChange,
    required this.onRemove,
    this.short = false,
  });

  /// Sebutan fotonya, misalnya "sampul" atau "poster".
  final String noun;
  final VoidCallback? onChange;
  final VoidCallback? onRemove;

  /// Tulisannya cukup "Ganti", untuk di samping foto.
  final bool short;

  /// Lebar paling kecil supaya "Ganti" utuh di samping tong sampahnya.
  static double shortWidth(BuildContext context) =>
      ybWithText(context, 48) + 48 + 8 + ybMinTap;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: OutlinedButton(
          onPressed: onChange,
          child: Text(
            short ? 'Ganti' : 'Ganti $noun',
            semanticsLabel: 'Ganti $noun',
          ),
        ),
      ),
      const SizedBox(width: 8),
      YbDeleteButton(
        tooltip: 'Hapus $noun',
        outlined: true,
        onPressed: onRemove,
      ),
    ],
  );
}

/// Menghapus foto yang belum disimpan. Langsung hilang tanpa ditanya, dan
/// bisa dikembalikan lewat "Batalkan" di pesannya.
void removePhoto(
  BuildContext context, {
  required String noun,
  required VoidCallback remove,
  required VoidCallback restore,
}) {
  remove();
  showYbUndo(
    ScaffoldMessenger.of(context),
    '${noun[0].toUpperCase()}${noun.substring(1)} dihapus',
    () {
      if (context.mounted) restore();
    },
  );
}

/// Satu foto di formulir, misalnya sampul artikel atau poster lomba. Selagi
/// kosong hanya ada tombol untuk memilihnya; setelah terisi, [preview] bisa
/// ditekan untuk melihat fotonya utuh, dengan [PhotoActions] di bawahnya.
class PhotoField extends ConsumerWidget {
  const PhotoField({
    super.key,
    required this.path,
    required this.title,
    required this.noun,
    required this.addLabel,
    required this.preview,
    required this.onChanged,
    this.place = const PhotoPlace(corner: YbRadius.md),
    this.enabled = true,
  });

  final String? path;

  /// Judul lembar pilihan kamera dan galeri.
  final String title;

  /// Sebutan fotonya di tombol dan pesan, misalnya "sampul" atau "poster".
  final String noun;
  final String addLabel;
  final Widget preview;

  /// Cara [preview] memotong fotonya.
  final PhotoPlace place;

  /// Menerima null kalau fotonya dihapus.
  final ValueChanged<String?> onChanged;
  final bool enabled;

  /// Foto yang besar berganti jadi satu tombol setinggi [actions]. Gulirannya
  /// ikut mundur setinggi fotonya, supaya yang ada di bawahnya diam di tempat
  /// dan kolom ini tidak hilang dari layar.
  static void _holdBelow(BuildContext field, BuildContext actions) {
    final position = Scrollable.maybeOf(field)?.position;
    final full = field.size?.height;
    final rest = actions.size?.height;
    if (position == null || full == null || rest == null) return;
    position.jumpTo(
      math.max(position.minScrollExtent, position.pixels - (full - rest)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photo = path;
    Future<void> pick() async {
      final change = await changePhoto(context, ref, title: title);
      if (change != null && context.mounted) onChanged(change.path);
    }

    if (photo == null || photo.isEmpty) {
      return SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: enabled ? pick : null,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: Text(addLabel),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ZoomablePhoto(
          paths: [photo],
          label: 'Lihat $noun',
          place: place,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(place.corner),
            child: preview,
          ),
        ),
        const SizedBox(height: 8),
        Builder(
          builder: (actions) => PhotoActions(
            noun: noun,
            onChange: enabled ? pick : null,
            onRemove: enabled
                ? () => removePhoto(
                    context,
                    noun: noun,
                    remove: () {
                      _holdBelow(context, actions);
                      onChanged(null);
                    },
                    restore: () => onChanged(photo),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}

/// Tombol di atas foto sampul PB dan toko: ganti, dan hapus kalau ada fotonya.
class CoverButtons extends StatelessWidget {
  const CoverButtons({
    super.key,
    required this.hasCover,
    required this.onChange,
    required this.onRemove,
  });

  final bool hasCover;
  final VoidCallback onChange;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: YbColors.surface,
          foregroundColor: YbColors.ink,
          side: BorderSide(color: YbColors.control),
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 14),
        ),
        onPressed: onChange,
        icon: const Icon(Icons.photo_camera_outlined, size: 18),
        label: Text(hasCover ? 'Ganti sampul' : 'Tambah sampul'),
      ),
      if (hasCover) ...[
        const SizedBox(width: 8),
        YbDeleteButton(
          tooltip: 'Hapus sampul',
          outlined: true,
          onPressed: onRemove,
        ),
      ],
    ],
  );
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

/// Kotak abu untuk menambah foto: ikon dan tulisannya. Dengan [path], fotonya
/// mengisi kotak.
class PhotoTile extends StatelessWidget {
  const PhotoTile({
    super.key,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
    this.path,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback onTap;
  final String? path;

  @override
  Widget build(BuildContext context) {
    final empty = Padding(
      padding: const EdgeInsets.all(8),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 25, color: YbColors.muted),
            const SizedBox(height: 2),
            Text(label, style: YbText.body(size: 13, color: YbColors.muted)),
          ],
        ),
      ),
    );
    return Semantics(
      button: true,
      label: tooltip,
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: YbColors.pendingSoft,
          borderRadius: BorderRadius.circular(YbRadius.md),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox.square(
              dimension: PhotoStrip._side,
              child: path == null
                  ? empty
                  : YbPhoto(path: path, fallback: empty, thumb: true),
            ),
          ),
        ),
      ),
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
    this.addLabel = 'Foto PB',
    this.leading,
  });

  final List<String> paths;
  final ValueChanged<List<String>> onChanged;
  final int max;
  final String addTitle;
  final String removeMessage;

  /// Label di foto pertama, misalnya "Sampul" atau "Utama".
  final String coverLabel;

  /// Tulisan di kotak tambahnya.
  final String addLabel;

  /// Kotak lain di depan foto-fotonya, misalnya logo ([LogoTile]).
  final Widget? leading;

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

    final lead = leading == null ? 0 : 1;
    return SizedBox(
      height: _side,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: lead + paths.length + (paths.length < max ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (_, slot) {
          if (slot < lead) return leading;
          final i = slot - lead;
          if (i == paths.length) {
            return PhotoTile(
              icon: Icons.add_photo_alternate_outlined,
              label: addLabel,
              tooltip: 'Tambah foto',
              onTap: add,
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
                      child: Icon(
                        YbDeleteButton.icon,
                        size: 18,
                        color: YbColors.error,
                      ),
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
        itemBuilder: (_, i) => Builder(
          builder: (context) {
            void open() => showPhotoViewer(
              context,
              paths,
              initialIndex: i,
              place: const PhotoPlace(corner: YbRadius.sm),
            );
            return Semantics(
              button: true,
              label:
                  'Foto ${i + 1} dari ${paths.length}. Tekan untuk memperbesar.',
              excludeSemantics: true,
              onTap: open,
              child: InkWell(
                borderRadius: BorderRadius.circular(YbRadius.sm),
                onTap: open,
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
            );
          },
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
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.67),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          '${index + 1} dari $count',
          style: YbText.body(
            size: 13,
            weight: FontWeight.w600,
            color: YbColors.onNight,
          ),
        ),
      ),
    );
  }
}

/// Foto yang digeser sendiri ke samping (seperti halaman produk di toko
/// online), dengan penanda "2 dari 5". Tekan untuk melihat layar penuh. Tanpa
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

  /// Penanda "2 dari 5" di sudut fotonya.
  static Widget counter(int index, int count) => Positioned(
    right: 16,
    bottom: 14,
    child: PhotoCounter(index: index, count: count),
  );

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
          itemBuilder: (_, i) => Builder(
            builder: (context) {
              void open() => showPhotoViewer(
                context,
                paths,
                initialIndex: i,
                place: const PhotoPlace(),
              );
              return Semantics(
                image: true,
                button: true,
                label:
                    '${widget.semanticLabel ?? 'Foto'}, ${i + 1} dari '
                    '${paths.length}. Tekan untuk memperbesar.',
                excludeSemantics: true,
                onTap: open,
                child: GestureDetector(
                  onTap: open,
                  child: YbPhoto(path: paths[i], fallback: widget.fallback),
                ),
              );
            },
          ),
        ),
        if (paths.length > 1) PhotoCarousel.counter(_index, paths.length),
      ],
    );
  }
}

/// Cara sebuah foto terlihat di layar sebelum dibuka: potongannya dan
/// sudutnya, supaya membesarnya dari sana tidak meloncat.
class PhotoPlace {
  const PhotoPlace({
    this.whole = false,
    this.alignment = Alignment.center,
    this.corner = 0,
  });

  /// Fotonya terlihat utuh, tidak dipotong memenuhi tempatnya.
  final bool whole;
  final Alignment alignment;
  final double corner;
}

/// Membuat [child] bisa ditekan untuk membuka [paths] di jendela foto.
/// Tanpa foto, [child] tampil apa adanya.
class ZoomablePhoto extends StatelessWidget {
  const ZoomablePhoto({
    super.key,
    required this.paths,
    required this.child,
    this.label = 'Perbesar foto',
    this.place = const PhotoPlace(),
  });

  final List<String?> paths;
  final Widget child;
  final String label;
  final PhotoPlace place;

  @override
  Widget build(BuildContext context) {
    final list = [
      for (final p in paths)
        if (p != null && p.isNotEmpty) p,
    ];
    if (list.isEmpty) return child;
    return Semantics(
      // Dibacakan sendiri, tidak menyatu dengan tulisan di sebelahnya.
      container: true,
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showPhotoViewer(context, list, place: place),
        child: child,
      ),
    );
  }
}

/// Membuka foto dalam jendela di atas layar: geser ke samping untuk foto lain,
/// cubit untuk memperbesar. Tutup lewat tombol X atau tekan di luar foto.
///
/// Isi [place] kalau [context] adalah gambar yang ditekan: fotonya membesar
/// dari sana dan kembali ke sana saat ditutup. Tanpa itu, misalnya dibuka dari
/// tombol, fotonya cukup muncul di tengah.
Future<void> showPhotoViewer(
  BuildContext context,
  List<String> paths, {
  int initialIndex = 0,
  PhotoPlace? place,
}) {
  final list = paths.where((p) => p.isNotEmpty).toList();
  if (list.isEmpty) return Future.value();
  // Dihitung lagi saat ditutup, karena layarnya bisa saja sudah diputar.
  Rect? from() {
    final box = context.mounted ? context.findRenderObject() : null;
    return box is RenderBox && box.attached && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
  }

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
      pageBuilder: (_, animation, _) => _PhotoViewer(
        paths: list,
        initialIndex: initialIndex.clamp(0, list.length - 1),
        animation: animation,
        place: place,
        from: from,
      ),
    ),
  );
}

class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer({
    required this.paths,
    required this.initialIndex,
    required this.animation,
    required this.place,
    required this.from,
  });

  final List<String> paths;
  final int initialIndex;
  final Animation<double> animation;
  final PhotoPlace? place;
  final ValueGetter<Rect?> from;

  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  late final _controller = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;
  final _zoom = TransformationController();
  late final _move = CurvedAnimation(
    parent: widget.animation,
    curve: Curves.fastOutSlowIn,
    reverseCurve: Curves.fastOutSlowIn.flipped,
  );

  @override
  void dispose() {
    _controller.dispose();
    _zoom.dispose();
    _move.dispose();
    super.dispose();
  }

  /// Foto kembali ke tempat asalnya hanya kalau masih foto yang sama dan tidak
  /// sedang diperbesar.
  Rect? _from() =>
      widget.place != null &&
          _index == widget.initialIndex &&
          _zoom.value.getMaxScaleOnAxis() < 1.01
      ? widget.from()
      : null;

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
              transformationController: i == widget.initialIndex ? _zoom : null,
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
                        child: _FromPlace(
                          shown: widget.animation,
                          move: _move,
                          place: widget.place ?? const PhotoPlace(),
                          from: _from,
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
          FadeTransition(
            opacity: widget.animation,
            child: SafeArea(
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
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Menggambar foto di antara tempat asalnya dan tengah jendela foto. Hanya
/// gambarnya yang bergerak; susunan jendelanya tidak dihitung ulang.
class _FromPlace extends SingleChildRenderObjectWidget {
  const _FromPlace({
    required this.shown,
    required this.move,
    required this.place,
    required this.from,
    super.child,
  });

  /// Jalannya pembukaan, dan yang sama tetapi sudah diperhalus.
  final Animation<double> shown;
  final Animation<double> move;
  final PhotoPlace place;

  /// Kotak asalnya di layar. Null kalau fotonya cukup muncul di tengah.
  final ValueGetter<Rect?> from;

  @override
  _RenderFromPlace createRenderObject(BuildContext context) =>
      _RenderFromPlace(shown, move, place, from);

  @override
  void updateRenderObject(BuildContext context, _RenderFromPlace box) => box
    ..place = place
    ..from = from;
}

class _RenderFromPlace extends RenderProxyBox {
  _RenderFromPlace(this.shown, this.move, this.place, this.from);

  final Animation<double> shown;
  final Animation<double> move;
  PhotoPlace place;
  ValueGetter<Rect?> from;

  static const _corner = Radius.circular(YbRadius.md);

  @override
  bool get alwaysNeedsCompositing => child != null;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    shown.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    shown.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null || size.isEmpty) return;
    final full = Offset.zero & size;
    var photo = full;
    var hole = RRect.fromRectAndRadius(full, _corner);
    var opacity = 1.0;
    if (!shown.isCompleted) {
      final t = move.value;
      final from = this.from();
      if (from == null) {
        photo = Rect.fromCenter(
          center: full.center,
          width: size.width * (0.94 + 0.06 * t),
          height: size.height * (0.94 + 0.06 * t),
        );
        hole = RRect.fromRectAndRadius(photo, _corner);
        opacity = shown.value;
      } else {
        final box = globalToLocal(from.topLeft) & from.size;
        final (wide, tall) = (box.width / size.width, box.height / size.height);
        final start = place.alignment.inscribe(
          size * (place.whole ? math.min(wide, tall) : math.max(wide, tall)),
          box,
        );
        photo = Rect.lerp(start, full, t)!;
        hole = RRect.lerp(
          RRect.fromRectAndRadius(
            start.intersect(box),
            Radius.circular(place.corner),
          ),
          hole,
          t,
        )!;
        // Tepat di atas gambar asalnya, jadi memudarnya tidak terlihat sebagai
        // dua foto.
        opacity = (shown.value / 0.2).clamp(0.0, 1.0);
      }
    }
    void paintPhoto(PaintingContext context, Offset offset) =>
        context.pushClipRRect(
          true,
          offset,
          photo,
          hole,
          (context, offset) => context.pushTransform(
            true,
            offset,
            Matrix4.translationValues(photo.left, photo.top, 0)..scaleByDouble(
              photo.width / size.width,
              photo.height / size.height,
              1,
              1,
            ),
            super.paint,
          ),
        );
    if (opacity == 1) {
      layer = null;
      paintPhoto(context, offset);
    } else {
      layer = context.pushOpacity(
        offset,
        (opacity * 255).round(),
        paintPhoto,
        oldLayer: layer as OpacityLayer?,
      );
    }
  }
}
