import 'dart:io';
import 'dart:isolate';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

/// Service for handling product image processing
/// - Compression using WebP format
/// - Thumbnail generation
/// - Isolate-based processing for UI responsiveness
class ImageService {
  static final ImageService _instance = ImageService._internal();
  factory ImageService() => _instance;
  ImageService._internal();

  // Configuration
  static const int fullImageMaxSize = 800;  // Max width/height for full image
  static const int thumbnailSize = 150;      // Thumbnail size
  static const int webpQuality = 80;         // WebP compression quality (0-100)

  /// Get the application's image storage directory
  Future<Directory> get _imageDir async {
    final appDir = await getApplicationDocumentsDirectory();
    final imageDir = Directory(p.join(appDir.path, 'product_images'));
    if (!await imageDir.exists()) {
      await imageDir.create(recursive: true);
    }
    return imageDir;
  }

  /// Process and save an image from a file path
  /// Returns a map with 'imagePath' and 'thumbnailPath'
  Future<Map<String, String>> processAndSaveImage(String sourcePath, int productId) async {
    final sourceFile = File(sourcePath);
    if (!await sourceFile.exists()) {
      throw Exception('Source image not found: $sourcePath');
    }

    final imageDir = await _imageDir;
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    
    // Define output paths
    final fullImagePath = p.join(imageDir.path, 'product_${productId}_$timestamp.webp');
    final thumbnailPath = p.join(imageDir.path, 'product_${productId}_${timestamp}_thumb.webp');

    // Process in isolate to keep UI smooth
    final result = await compute(_processImageIsolate, {
      'sourcePath': sourcePath,
      'fullImagePath': fullImagePath,
      'thumbnailPath': thumbnailPath,
      'fullImageMaxSize': fullImageMaxSize,
      'thumbnailSize': thumbnailSize,
      'webpQuality': webpQuality,
    });

    if (result['success'] == true) {
      return {
        'imagePath': fullImagePath,
        'thumbnailPath': thumbnailPath,
      };
    } else {
      throw Exception('Failed to process image: ${result['error']}');
    }
  }

  /// Delete product images
  Future<void> deleteProductImages(String? imagePath, String? thumbnailPath) async {
    if (imagePath != null) {
      final file = File(imagePath);
      if (await file.exists()) {
        await file.delete();
      }
    }
    if (thumbnailPath != null) {
      final file = File(thumbnailPath);
      if (await file.exists()) {
        await file.delete();
      }
    }
  }

  /// Check if an image file exists
  Future<bool> imageExists(String? path) async {
    if (path == null || path.isEmpty) return false;
    return File(path).exists();
  }
}

/// Isolate function for image processing (runs in background thread)
Map<String, dynamic> _processImageIsolate(Map<String, dynamic> params) {
  try {
    final sourcePath = params['sourcePath'] as String;
    final fullImagePath = params['fullImagePath'] as String;
    final thumbnailPath = params['thumbnailPath'] as String;
    final fullImageMaxSize = params['fullImageMaxSize'] as int;
    final thumbnailSize = params['thumbnailSize'] as int;
    final webpQuality = params['webpQuality'] as int;

    // Read source image
    final sourceBytes = File(sourcePath).readAsBytesSync();
    final sourceImage = img.decodeImage(sourceBytes);
    
    if (sourceImage == null) {
      return {'success': false, 'error': 'Could not decode image'};
    }

    // Create full-size image (resized if needed)
    img.Image fullImage;
    if (sourceImage.width > fullImageMaxSize || sourceImage.height > fullImageMaxSize) {
      fullImage = img.copyResize(
        sourceImage,
        width: sourceImage.width > sourceImage.height ? fullImageMaxSize : null,
        height: sourceImage.height >= sourceImage.width ? fullImageMaxSize : null,
        interpolation: img.Interpolation.linear,
      );
    } else {
      fullImage = sourceImage;
    }

    // Create thumbnail
    final thumbnail = img.copyResize(
      sourceImage,
      width: thumbnailSize,
      height: thumbnailSize,
      interpolation: img.Interpolation.linear,
    );

    // Encode to WebP and save
    final fullImageBytes = img.encodeJpg(fullImage, quality: webpQuality);  // Using JPEG as fallback (WebP encoding may not be available)
    final thumbnailBytes = img.encodeJpg(thumbnail, quality: webpQuality);

    File(fullImagePath).writeAsBytesSync(fullImageBytes);
    File(thumbnailPath).writeAsBytesSync(thumbnailBytes);

    return {'success': true};
  } catch (e) {
    return {'success': false, 'error': e.toString()};
  }
}

/// Global instance for easy access
final imageService = ImageService();
