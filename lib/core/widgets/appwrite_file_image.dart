import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/storage/appwrite_storage_service.dart';
import '../theme/app_theme.dart';

/// Shows an Appwrite Storage file, falling back to an external URL or a calm
/// placeholder. Keeps image decoding off the UI thread and never throws at
/// layout time.
class AppwriteFileImage extends ConsumerWidget {
  const AppwriteFileImage({
    super.key,
    this.fileId,
    this.remoteUrl,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.cacheWidth,
    this.cacheHeight,
    this.borderRadius,
    this.placeholderIcon = Icons.image_outlined,
  });

  final String? fileId;
  final String? remoteUrl;
  final BoxFit fit;
  final double? width;
  final double? height;

  /// Optional decode-size hint in physical pixels. Pass a value sized for the
  /// on-screen slot (`logicalSize * devicePixelRatio`) to avoid decoding and
  /// holding a full-resolution bitmap for small thumbnails in scrolling lists.
  final int? cacheWidth;
  final int? cacheHeight;
  final BorderRadius? borderRadius;
  final IconData placeholderIcon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = fileId?.trim() ?? '';
    Widget child;
    if (id.isNotEmpty) {
      child = ref
          .watch(appwriteFileBytesProvider(id))
          .when(
            data: (bytes) => _ImageBytes(
              bytes: bytes,
              fit: fit,
              width: width,
              height: height,
              cacheWidth: cacheWidth,
              cacheHeight: cacheHeight,
              placeholderIcon: placeholderIcon,
            ),
            loading: () => _Placeholder(
              width: width,
              height: height,
              icon: placeholderIcon,
            ),
            error: (_, _) => _RemoteOrPlaceholder(
              remoteUrl: remoteUrl,
              fit: fit,
              width: width,
              height: height,
              cacheWidth: cacheWidth,
              cacheHeight: cacheHeight,
              placeholderIcon: placeholderIcon,
            ),
          );
    } else {
      child = _RemoteOrPlaceholder(
        remoteUrl: remoteUrl,
        fit: fit,
        width: width,
        height: height,
        cacheWidth: cacheWidth,
        cacheHeight: cacheHeight,
        placeholderIcon: placeholderIcon,
      );
    }

    if (borderRadius == null) return child;
    return ClipRRect(borderRadius: borderRadius!, child: child);
  }
}

class _ImageBytes extends StatelessWidget {
  const _ImageBytes({
    required this.bytes,
    required this.fit,
    required this.width,
    required this.height,
    required this.cacheWidth,
    required this.cacheHeight,
    required this.placeholderIcon,
  });

  final Uint8List bytes;
  final BoxFit fit;
  final double? width;
  final double? height;
  final int? cacheWidth;
  final int? cacheHeight;
  final IconData placeholderIcon;

  @override
  Widget build(BuildContext context) {
    return Image.memory(
      bytes,
      fit: fit,
      width: width,
      height: height,
      cacheWidth: cacheWidth,
      cacheHeight: cacheHeight,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) =>
          _Placeholder(width: width, height: height, icon: placeholderIcon),
    );
  }
}

class _RemoteOrPlaceholder extends StatelessWidget {
  const _RemoteOrPlaceholder({
    required this.remoteUrl,
    required this.fit,
    required this.width,
    required this.height,
    required this.cacheWidth,
    required this.cacheHeight,
    required this.placeholderIcon,
  });

  final String? remoteUrl;
  final BoxFit fit;
  final double? width;
  final double? height;
  final int? cacheWidth;
  final int? cacheHeight;
  final IconData placeholderIcon;

  @override
  Widget build(BuildContext context) {
    final url = remoteUrl?.trim() ?? '';
    if (url.isEmpty || !url.startsWith('http')) {
      return _Placeholder(width: width, height: height, icon: placeholderIcon);
    }
    return Image.network(
      url,
      fit: fit,
      width: width,
      height: height,
      cacheWidth: cacheWidth,
      cacheHeight: cacheHeight,
      errorBuilder: (_, _, _) =>
          _Placeholder(width: width, height: height, icon: placeholderIcon),
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return _Placeholder(
          width: width,
          height: height,
          icon: placeholderIcon,
        );
      },
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({this.width, this.height, required this.icon});

  final double? width;
  final double? height;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      width: width,
      height: height,
      color: colors.brandTint,
      alignment: Alignment.center,
      child: Icon(icon, color: colors.brandStrong, size: 30),
    );
  }
}

/// Small square/grid fallback used when a product has no photo at all.
class ProductImagePlaceholder extends StatelessWidget {
  const ProductImagePlaceholder({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      color: colors.brandTint,
      alignment: Alignment.center,
      child: Icon(
        Icons.inventory_2_outlined,
        color: colors.brandStrong,
        size: size,
      ),
    );
  }
}
