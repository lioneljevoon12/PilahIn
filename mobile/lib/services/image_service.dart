import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

import '../core/config.dart';
import '../core/errors.dart';
import '../core/image_math.dart';
import '../core/image_validation.dart';
import '../models/enums.dart';
import '../models/prepared_image.dart';

/// Mengambil foto dari kamera/galeri, memvalidasi, lalu mengompresnya.
///
/// Berkas sementara dari pemilih foto dihapus segera setelah dibaca, dan hasil
/// kompresi hanya disimpan di memori. Dengan begitu klaim "foto tidak disimpan" tetap benar.
class ImageService {
  ImageService({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// Mengembalikan `null` jika pengguna membatalkan pemilihan.
  ///
  /// [onPicked] dipanggil begitu foto dipilih, sebelum kompresi, supaya layar
  /// bisa langsung berpindah ke keadaan memuat.
  Future<PreparedImage?> pickAndPrepare(
    ImageSource source, {
    void Function()? onPicked,
  }) async {
    final XFile? picked;
    try {
      picked = await _picker.pickImage(source: source);
    } on PlatformException catch (e) {
      final what = source == ImageSource.camera ? 'Kamera' : 'Galeri';
      throw ClassifyException(
        ErrorKind.invalidFile,
        '$what tidak bisa dibuka',
        'Periksa izin aplikasi, lalu coba lagi.',
        detail: '${e.code}: ${e.message ?? ''}',
      );
    }
    if (picked == null) return null;

    onPicked?.call();

    final file = File(picked.path);
    try {
      final size = await file.length();
      validateImageFile(name: picked.name, sizeBytes: size, mimeType: picked.mimeType);
      final bytes = await file.readAsBytes();
      return await prepareBytes(bytes, name: picked.name, mimeType: picked.mimeType);
    } on ClassifyException {
      rethrow;
    } catch (e) {
      throw ClassifyException(
        ErrorKind.invalidFile,
        'Gagal memproses foto',
        'Foto tidak dapat diproses. Pastikan file berupa gambar JPG, PNG, atau WebP.',
        detail: '$e',
      );
    } finally {
      await _deleteQuietly(file);
    }
  }

  /// Mengecilkan gambar sampai sisi terpanjang <= 1024 px dan mengubahnya ke JPEG.
  Future<PreparedImage> prepareBytes(
    Uint8List source, {
    required String name,
    String? mimeType,
  }) async {
    final original = await _readSize(source);
    final target = computeTargetSize(
      original.width,
      original.height,
      AppConfig.maxImageDimension,
    );

    var input = source;
    if (mayHaveTransparency(name: name, mimeType: mimeType)) {
      // JPEG tidak punya transparansi; tanpa langkah ini area transparan menjadi hitam.
      input = await _flattenOnWhite(source, target);
    }

    var jpeg = await _compress(input, target);

    // Rotasi EXIF bisa membuat ukuran akhir berbeda dari perkiraan di atas.
    // Ukur hasilnya dan kecilkan sekali lagi jika masih terlalu besar.
    final result = await _readSize(jpeg);
    if (result.longestSide > AppConfig.maxImageDimension + 2) {
      final fix = computeTargetSize(
        result.width,
        result.height,
        AppConfig.maxImageDimension,
      );
      jpeg = await _compress(jpeg, fix);
    }

    return PreparedImage(
      base64: base64Encode(jpeg),
      mimeType: 'image/jpeg',
      previewBytes: jpeg,
    );
  }

  Future<Uint8List> _compress(Uint8List input, PixelSize target) async {
    final out = await FlutterImageCompress.compressWithList(
      input,
      minWidth: target.width,
      minHeight: target.height,
      quality: AppConfig.jpegQuality,
      format: CompressFormat.jpeg,
      autoCorrectionAngle: true,
      keepExif: false,
    );
    if (out.isEmpty) {
      throw const ClassifyException(
        ErrorKind.invalidFile,
        'Gagal memproses foto',
        'Foto tidak dapat dikompres. Coba pilih foto lain.',
      );
    }
    return out;
  }

  /// Membaca ukuran gambar dari header saja, tanpa mendekode seluruh piksel.
  Future<PixelSize> _readSize(Uint8List bytes) async {
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    try {
      buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      if (descriptor.width <= 0 || descriptor.height <= 0) {
        throw const FormatException('Dimensi gambar tidak valid.');
      }
      return PixelSize(descriptor.width, descriptor.height);
    } catch (e) {
      throw ClassifyException(
        ErrorKind.invalidFile,
        'File foto tidak sesuai',
        'File tidak bisa dibuka sebagai gambar. Pastikan file berupa foto JPG, PNG, atau WebP.',
        detail: '$e',
      );
    } finally {
      descriptor?.dispose();
      buffer?.dispose();
    }
  }

  /// Menggambar ulang gambar di atas latar putih pada ukuran [target], hasilnya PNG.
  Future<Uint8List> _flattenOnWhite(Uint8List bytes, PixelSize target) async {
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: target.width,
      targetHeight: target.height,
    );
    try {
      final frame = await codec.getNextFrame();
      final decoded = frame.image;

      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawRect(
        ui.Rect.fromLTWH(0, 0, target.width.toDouble(), target.height.toDouble()),
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      );
      canvas.drawImage(decoded, ui.Offset.zero, ui.Paint());

      final picture = recorder.endRecording();
      final flattened = await picture.toImage(target.width, target.height);
      final data = await flattened.toByteData(format: ui.ImageByteFormat.png);

      decoded.dispose();
      flattened.dispose();
      picture.dispose();

      if (data == null) {
        throw const FormatException('Gagal menyiapkan gambar.');
      }
      return data.buffer.asUint8List();
    } finally {
      codec.dispose();
    }
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Gagal menghapus berkas sementara tidak boleh mengganggu alur utama.
    }
  }
}
