import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart' show ybWithText;
import '../../../core/widgets/half_sheet.dart';
import '../../../core/widgets/photo.dart'
    show PhotoActions, changePhoto, removePhoto;
import '../../../core/widgets/yb_widgets.dart';
import '../../content/data/content_models.dart';
import '../../content/data/fact_gallery.dart';
import '../../content/widgets/article_art.dart';

/// Gambar satu poin atau jenis di formulir artikel. Poin Tips Legenda hanya
/// memakai unggahan sendiri dan boleh kosong. Jenis di Tahukah Kamu? wajib
/// bergambar: dari galeri, atau foto sendiri.
class ArticlePictureField extends ConsumerWidget {
  const ArticlePictureField({
    super.key,
    required this.path,
    required this.kind,
    required this.topic,
    required this.name,
    required this.onChanged,
    this.original,
    this.enabled = true,
  });

  final String? path;

  /// Gambar saat formulirnya dibuka, tujuan tombol Reset.
  final String? original;
  final ArticleKind kind;
  final ArticleTopic? topic;

  /// Poin atau jenis yang digambarkan.
  final String name;

  /// Menerima null kalau gambarnya dihapus.
  final ValueChanged<String?> onChanged;
  final bool enabled;

  static const _frame = 8.0;
  static const _gap = 12.0;

  /// Hasil lembar pilihan kalau admin memakai fotonya sendiri.
  static const _own = 'foto-sendiri';

  Future<void> _pick(BuildContext context, WidgetRef ref) async {
    final tips = kind == ArticleKind.tips;
    if (!tips) {
      final choice = await showYbHalfSheet<String>(
        context,
        builder: (context, controller) =>
            _Gallery(current: path, controller: controller),
      );
      if (choice == null || !context.mounted) return;
      if (choice != _own) return onChanged(choice);
    }
    final change = await changePhoto(
      context,
      ref,
      title: tips ? 'Gambar poin' : 'Foto sendiri',
    );
    if (change != null && context.mounted) onChanged(change.path);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pick = enabled ? () => _pick(context, ref) : null;
    final picture = path;
    if (!hasArticlePicture(picture)) {
      return SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: pick,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: Text(
            kind == ArticleKind.tips ? 'Tambah gambar' : 'Pilih gambar',
          ),
        ),
      );
    }
    final tips = kind == ArticleKind.tips;
    final width = tips ? 92.0 : 104.0;
    // Latarnya sama dengan papan biru di halaman artikelnya.
    final preview = Container(
      padding: const EdgeInsets.all(_frame),
      decoration: BoxDecoration(
        color: YbColors.night,
        borderRadius: BorderRadius.circular(YbRadius.md),
      ),
      child: Semantics(
        container: true,
        label: switch (articleArtName(picture)) {
          final art? => galleryLabel(art),
          null => null,
        },
        child: ArticlePicture(
          path: picture!,
          name: name,
          topic: topic ?? ArticleTopic.of(kind).first,
          width: width,
          aspect: tips ? ArticlePicture.tip : ArticlePicture.fact,
        ),
      ),
    );
    // Di Tahukah Kamu? gambarnya wajib, jadi tidak ada tombol hapus.
    Widget actions({required bool short}) => !tips
        ? _ChangeOrReset(
            onChange: pick,
            onReset: enabled && picture != original
                ? () => onChanged(original)
                : null,
          )
        : PhotoActions(
            noun: 'gambar',
            short: short,
            onChange: pick,
            onRemove: enabled
                ? () => removePhoto(
                    context,
                    noun: 'gambar',
                    remove: () => onChanged(null),
                    restore: () => onChanged(picture),
                  )
                : null,
          );
    return LayoutBuilder(
      builder: (context, box) {
        final beside = box.maxWidth - width - _frame * 2 - _gap;
        // Di layar sempit atau dengan huruf besar, tombolnya di bawah gambar,
        // sama seperti foto lain di formulir.
        final needed = tips
            ? PhotoActions.shortWidth(context)
            : _ChangeOrReset.width(context);
        if (beside < needed) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(alignment: Alignment.centerLeft, child: preview),
              const SizedBox(height: _gap),
              actions(short: false),
            ],
          );
        }
        return Row(
          children: [
            preview,
            const SizedBox(width: _gap),
            Expanded(child: actions(short: true)),
          ],
        );
      },
    );
  }
}

/// Tombol gambar jenis: mengganti, atau kembali ke gambar saat formulirnya
/// dibuka. Reset redup selama belum ada yang diganti, supaya letak tombolnya
/// tidak bergeser.
class _ChangeOrReset extends StatelessWidget {
  const _ChangeOrReset({required this.onChange, required this.onReset});

  final VoidCallback? onChange;
  final VoidCallback? onReset;

  /// Lebar paling kecil supaya "Ganti gambar" tetap satu baris.
  static double width(BuildContext context) => ybWithText(context, 100) + 48;

  @override
  Widget build(BuildContext context) {
    final size = Size(0, ybMinTap);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton(
          onPressed: onChange,
          style: OutlinedButton.styleFrom(minimumSize: size),
          child: const Text('Ganti gambar'),
        ),
        TextButton(
          onPressed: onReset,
          style: TextButton.styleFrom(minimumSize: size),
          child: const Text('Reset', semanticsLabel: 'Reset gambar'),
        ),
      ],
    );
  }
}

/// Galeri gambar di server, dan tombol untuk memakai foto sendiri.
class _Gallery extends ConsumerWidget {
  const _Gallery({required this.current, required this.controller});

  final String? current;
  final ScrollController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gallery = ref.watch(factGalleryNamesProvider);
    return CustomScrollView(
      controller: controller,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text('Pilih gambar', style: YbText.display(size: 20)),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () =>
                      Navigator.of(context).pop(ArticlePictureField._own),
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: const Text('Pakai foto sendiri'),
                ),
              ],
            ),
          ),
        ),
        switch (gallery) {
          AsyncValue(isLoading: true) => _note(
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: YbLoading()),
            ),
          ),
          AsyncValue(hasError: true) => _note(
            YbEmptyState(
              look: YbCardLook.soft,
              icon: Icons.cloud_off_outlined,
              title: 'Galeri gagal dimuat',
              message: 'Periksa koneksi internet, lalu coba lagi.',
              actionLabel: 'Coba lagi',
              onAction: () => ref.invalidate(factGalleryNamesProvider),
            ),
          ),
          AsyncValue(value: final names?) when names.isNotEmpty => _grid(names),
          _ => _note(
            const YbEmptyState(
              look: YbCardLook.soft,
              icon: Icons.photo_library_outlined,
              title: 'Galerinya masih kosong',
              message: 'Pakai foto sendiri dulu.',
            ),
          ),
        },
      ],
    );
  }

  Widget _note(Widget child) => SliverPadding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
    sliver: SliverToBoxAdapter(child: child),
  );

  Widget _grid(List<String> names) => SliverPadding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
    sliver: SliverGrid.builder(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 130,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: ArticlePicture.fact,
      ),
      itemCount: names.length,
      itemBuilder: (context, i) {
        final path = articleArt(names[i]);
        return _ArtTile(
          path: path,
          label: galleryLabel(names[i]),
          selected: path == current,
          onTap: () => Navigator.of(context).pop(path),
        );
      },
    ),
  );
}

class _ArtTile extends StatelessWidget {
  const _ArtTile({
    required this.path,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String path;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    child: Material(
      color: YbColors.night,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(YbRadius.md),
        side: selected
            ? BorderSide(color: YbColors.accent, width: 3)
            : BorderSide.none,
      ),
      child: InkWell(
        onTap: onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Padding(
              padding: const EdgeInsets.all(6),
              child: LayoutBuilder(
                builder: (context, box) => ArticlePicture(
                  path: path,
                  name: label,
                  topic: ArticleTopic.raket,
                  width: box.maxWidth,
                  aspect: box.maxWidth / box.maxHeight,
                ),
              ),
            ),
            if (selected)
              Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  // Centangnya berlubang; latarnya menutup gambar di baliknya.
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: YbColors.night,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_circle_rounded,
                      size: 24,
                      color: YbColors.accent,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
