import {
  ALLOWED_EXTENSIONS,
  ALLOWED_MIME_TYPES,
  JPEG_COMPRESSION_QUALITY,
  MAX_FILE_SIZE_BYTES,
  MAX_IMAGE_DIMENSION_PX,
} from '../constants';
import { PreparedImage } from '../types';

export class ImageValidationError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'ImageValidationError';
  }
}

export function validateImageFile(file: File): void {
  const mimeLower = (file.type || '').toLowerCase();
  const nameLower = (file.name || '').toLowerCase();

  const hasValidMime = ALLOWED_MIME_TYPES.includes(mimeLower);
  const hasValidExt = ALLOWED_EXTENSIONS.some((ext) => nameLower.endsWith(ext));

  if (!hasValidMime && !hasValidExt) {
    throw new ImageValidationError(
      'Format file tidak didukung. Pilih foto berformat JPG, PNG, atau WebP.'
    );
  }

  if (file.size > MAX_FILE_SIZE_BYTES) {
    throw new ImageValidationError(
      'Ukuran foto terlalu besar. Maksimal ukuran file adalah 10 MB.'
    );
  }

  if (file.size === 0) {
    throw new ImageValidationError(
      'File foto kosong atau rusak. Silakan pilih foto lain.'
    );
  }
}

function readFileAsDataUrl(file: File): Promise<string> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => {
      if (typeof reader.result === 'string') {
        resolve(reader.result);
      } else {
        reject(new ImageValidationError('Gagal membaca file foto.'));
      }
    };
    reader.onerror = () => {
      reject(new ImageValidationError('Gagal membaca file foto. Coba pilih ulang.'));
    };
    reader.readAsDataURL(file);
  });
}

function loadImageElement(src: string): Promise<HTMLImageElement> {
  return new Promise((resolve, reject) => {
    const img = new Image();
    img.onload = () => resolve(img);
    img.onerror = () => {
      reject(
        new ImageValidationError(
          'File tidak bisa dibuka sebagai gambar. Pastikan file berupa foto JPG, PNG, atau WebP.'
        )
      );
    };
    img.src = src;
  });
}

export async function validateAndCompressImage(file: File): Promise<PreparedImage> {
  validateImageFile(file);

  const rawDataUrl = await readFileAsDataUrl(file);
  const img = await loadImageElement(rawDataUrl);

  const origWidth = img.naturalWidth || img.width;
  const origHeight = img.naturalHeight || img.height;

  if (!origWidth || !origHeight) {
    throw new ImageValidationError('Dimensi gambar tidak valid.');
  }

  let targetWidth = origWidth;
  let targetHeight = origHeight;

  const longestSide = Math.max(origWidth, origHeight);
  if (longestSide > MAX_IMAGE_DIMENSION_PX) {
    const scale = MAX_IMAGE_DIMENSION_PX / longestSide;
    targetWidth = Math.max(1, Math.round(origWidth * scale));
    targetHeight = Math.max(1, Math.round(origHeight * scale));
  }

  const canvas = document.createElement('canvas');
  canvas.width = targetWidth;
  canvas.height = targetHeight;

  const ctx = canvas.getContext('2d');
  if (!ctx) {
    throw new ImageValidationError('Browser tidak mendukung pemrosesan gambar.');
  }

  // Fill white background so PNG/WebP transparency converts cleanly to JPEG
  ctx.fillStyle = '#FFFFFF';
  ctx.fillRect(0, 0, targetWidth, targetHeight);
  ctx.drawImage(img, 0, 0, targetWidth, targetHeight);

  const compressedDataUrl = canvas.toDataURL('image/jpeg', JPEG_COMPRESSION_QUALITY);
  const commaIdx = compressedDataUrl.indexOf(',');
  if (commaIdx === -1) {
    throw new ImageValidationError('Gagal mengompres gambar.');
  }

  const base64 = compressedDataUrl.slice(commaIdx + 1);
  return {
    base64,
    mimeType: 'image/jpeg',
    previewUrl: compressedDataUrl,
  };
}
