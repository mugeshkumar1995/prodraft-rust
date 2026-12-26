import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../core/services/image_storage_service.dart';

/// Renders a shot/panel image from a stored path.
///
/// Handles all three forms the database may contain: managed relative
/// paths, legacy absolute paths, and legacy network URLs. Falls back to a
/// placeholder when the path is empty or the file is missing.
class ShotReferenceImage extends StatelessWidget {
  final String? storedPath;
  final double width;
  final double height;
  final BorderRadius? borderRadius;

  const ShotReferenceImage({
    Key? key,
    required this.storedPath,
    this.width = 120,
    this.height = 68,
    this.borderRadius,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.circular(4);
    final path = storedPath;

    Widget image;
    if (path == null || path.isEmpty) {
      image = _placeholder();
    } else {
      final resolved = ImageStorageService.instance.isInitialized
          ? ImageStorageService.instance.resolve(path)
          : path;
      final ImageProvider provider =
          resolved.startsWith('http://') || resolved.startsWith('https://')
              ? NetworkImage(resolved)
              : FileImage(File(resolved));
      image = LayoutBuilder(builder: (context, constraints) {
        // Gallery cards request infinite width. Use the actual viewport
        // constraints and keep a little headroom for BoxFit.cover cropping.
        final size = constraints.constrain(Size(width, height));
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final edge = size.longestSide * dpr * 1.5;
        ImageProvider source = provider;
        if (edge.isFinite && edge > 0) {
          final pixels = (edge / 64).ceil() * 64;
          source = ResizeImage(provider,
              width: pixels, height: pixels, policy: ResizeImagePolicy.fit);
        }
        return Image(
          image: source,
          width: width,
          height: height,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => _placeholder(),
        );
      });
    }

    return ClipRRect(borderRadius: radius, child: image);
  }

  Widget _placeholder() {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.grey[200],
        borderRadius: borderRadius ?? BorderRadius.circular(4),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Icon(
        Icons.movie,
        color: Colors.grey,
        size: height < 50 ? 16 : 24,
      ),
    );
  }
}
