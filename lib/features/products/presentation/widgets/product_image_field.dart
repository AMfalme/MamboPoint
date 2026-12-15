import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/constants/product_limits.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_snack.dart';

/// A picked-but-not-yet-uploaded product image.
@immutable
class PickedProductImage {
  const PickedProductImage({required this.bytes, required this.fileName});

  final Uint8List bytes;
  final String fileName;
}

/// Image selection + preview for the Add/Edit product forms.
///
/// Owns picking (gallery on web/mobile, camera as an extra option on
/// mobile), format/size validation (JPG/JPEG/PNG/WEBP, max 5 MB), and
/// preview/replace/remove *UI state*. Uploading is deliberately deferred
/// to save time so a failed upload can never leave a half-saved product.
///
/// State model:
/// * [picked] — a newly selected local image (takes precedence).
/// * otherwise [existingUrl] — the product's current Cloudinary image.
/// * [removed] — the existing image was removed in this edit.
class ProductImageField extends StatefulWidget {
  const ProductImageField({
    super.key,
    required this.picked,
    required this.removed,
    required this.existingUrl,
    required this.onPicked,
    required this.onRemovedChanged,
    this.enabled = true,
    this.picker,
  });

  /// Currently picked local image, or null.
  final PickedProductImage? picked;

  /// Whether the existing remote image was removed in this edit.
  final bool removed;

  /// Current saved image URL (edit mode), or null (add mode).
  final String? existingUrl;

  /// Called with the new pick, or null when the pick is cleared and the
  /// existing image (if any) should show again.
  final ValueChanged<PickedProductImage?> onPicked;

  /// Called when the user removes/restores the existing image.
  final ValueChanged<bool> onRemovedChanged;

  final bool enabled;

  /// Injectable picker for tests (defaults to the platform plugin).
  final ImagePicker? picker;

  @override
  State<ProductImageField> createState() => _ProductImageFieldState();
}

class _ProductImageFieldState extends State<ProductImageField> {
  bool _picking = false;

  ImagePicker get _picker => widget.picker ?? ImagePicker();

  Future<void> _pickFrom(ImageSource source) async {
    if (_picking || !widget.enabled) return;
    setState(() => _picking = true);

    try {
      final XFile? file = await _picker.pickImage(
        source: source,
        imageQuality: 85,
      );
      if (!mounted || file == null) return;

      final PickedProductImage? validated = await validatePickedImage(file);
      if (!mounted || validated == null) return;

      widget.onPicked(validated);
      widget.onRemovedChanged(false);
    } catch (error) {
      if (!mounted) return;
      AppSnack.error(context, 'Could not select that image. Please try again.');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  /// Shared validation: format + 5 MB cap. Returns the picked image, or
  /// null after showing why it was rejected.
  ///
  /// Extension is resolved from the file name, then the path, then the
  /// MIME type (some in-memory XFiles carry no name, only a mime type).
  Future<PickedProductImage?> validatePickedImage(XFile file) async {
    String name = file.name;
    if (name.trim().isEmpty) {
      try {
        final String path = file.path;
        if (path.isNotEmpty) {
          name = path.replaceAll('\\', '/').split('/').last;
        }
      } catch (_) {
        // Path unsupported on this platform; fall through to mimeType.
      }
    }

    String extension = name.contains('.')
        ? name.substring(name.lastIndexOf('.') + 1).toLowerCase()
        : '';

    if (extension.isEmpty) {
      extension = switch (file.mimeType?.toLowerCase()) {
        'image/jpeg' => 'jpg',
        'image/png' => 'png',
        'image/webp' => 'webp',
        _ => '',
      };
      if (extension.isNotEmpty && name.trim().isEmpty) {
        name = 'product.$extension';
      }
    }

    const Set<String> allowed = <String>{'jpg', 'jpeg', 'png', 'webp'};
    if (!allowed.contains(extension)) {
      AppSnack.error(
        context,
        'Only JPG, JPEG, PNG and WEBP images are supported.',
      );
      return null;
    }

    final int size = await file.length();
    if (size > ProductLimits.maxImageBytes) {
      AppSnack.error(context, 'Image is too large. Maximum size is 5 MB.');
      return null;
    }
    if (size == 0) {
      AppSnack.error(context, 'That image appears to be empty.');
      return null;
    }

    final Uint8List bytes = await file.readAsBytes();
    return PickedProductImage(bytes: bytes, fileName: name);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final PickedProductImage? picked = widget.picked;
    final bool hasExisting =
        !widget.removed && (widget.existingUrl ?? '').trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: picked != null
              ? Image.memory(
                  picked.bytes,
                  width: double.infinity,
                  height: 180,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _emptyPreview(context),
                )
              : hasExisting
              ? Image.network(
                  widget.existingUrl!,
                  width: double.infinity,
                  height: 180,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _emptyPreview(context),
                )
              : _emptyPreview(context),
        ),
        const SizedBox(height: 8),
        if (picked != null)
          Text(
            picked.fileName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall,
          ),
        const SizedBox(height: 8),
        _buildActions(picked: picked, hasExisting: hasExisting),
        const SizedBox(height: 4),
        Text(
          'JPG, JPEG, PNG or WEBP · Maximum 5 MB',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildActions({
    required PickedProductImage? picked,
    required bool hasExisting,
  }) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: <Widget>[
        OutlinedButton.icon(
          onPressed: widget.enabled && !_picking
              ? () => _pickFrom(ImageSource.gallery)
              : null,
          icon: _picking
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.photo_library_outlined),
          label: Text(
            picked == null && !hasExisting ? 'Select image' : 'Replace image',
          ),
        ),
        if (!kIsWeb)
          OutlinedButton.icon(
            onPressed: widget.enabled && !_picking
                ? () => _pickFrom(ImageSource.camera)
                : null,
            icon: const Icon(Icons.photo_camera_outlined),
            label: const Text('Take photo'),
          ),
        if (picked != null)
          TextButton.icon(
            onPressed: widget.enabled ? () => widget.onPicked(null) : null,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Remove selected'),
          ),
        if (picked == null && hasExisting)
          TextButton.icon(
            onPressed: widget.enabled
                ? () => widget.onRemovedChanged(true)
                : null,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Remove image'),
          ),
        if (picked == null && widget.removed)
          TextButton.icon(
            onPressed: widget.enabled
                ? () => widget.onRemovedChanged(false)
                : null,
            icon: const Icon(Icons.restore_outlined),
            label: const Text('Restore image'),
          ),
      ],
    );
  }

  Widget _emptyPreview(BuildContext context) {
    return Container(
      height: 180,
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.image_outlined, size: 36),
            SizedBox(height: 8),
            Text('No product image selected'),
          ],
        ),
      ),
    );
  }


}
