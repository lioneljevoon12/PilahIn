import { CategoryMeta, ConfidenceLevel, WasteCategory } from './types';

export const MAX_FILE_SIZE_BYTES = 10 * 1024 * 1024; // 10 MB
export const MAX_IMAGE_DIMENSION_PX = 1024;
export const JPEG_COMPRESSION_QUALITY = 0.8;
export const REQUEST_TIMEOUT_MS = 20000;
export const MAX_RETRIES = 1;

export const ALLOWED_MIME_TYPES: readonly string[] = [
  'image/jpeg',
  'image/jpg',
  'image/png',
  'image/webp',
];

export const ALLOWED_EXTENSIONS: readonly string[] = [
  '.jpg',
  '.jpeg',
  '.png',
  '.webp',
];

export const GEMINI_SYSTEM_INSTRUCTION =
  "Kamu adalah asisten pemilah sampah untuk pengguna di Indonesia. Identifikasi benda utama pada foto dan klasifikasikan sesuai pemilahan sampah di Indonesia (organik, anorganik, B3, residu). Jawab hanya dalam JSON sesuai skema, Bahasa Indonesia, ringkas dan praktis. Untuk B3, selalu sertakan peringatan keselamatan dan anjuran membawa ke titik pengumpulan khusus. Jika gambar bukan sampah, buram, atau berisi banyak benda tak jelas, kembalikan category 'tidak_yakin' dan sarankan memotret ulang satu benda dari dekat. Jangan mengarang fakta; jika ragu, turunkan confidence.";

export const CATEGORY_META: Record<WasteCategory, CategoryMeta> = {
  [WasteCategory.ORGANIK]: {
    id: WasteCategory.ORGANIK,
    label: 'Organik',
    shortDesc: 'Sisa makanan, daun, kulit buah',
    examples: ['Kulit buah', 'Sisa makanan'],
    badgeBgClass: 'bg-[#22C55E]',
    badgeTextClass: 'text-white',
    softBgClass: 'bg-[#F0FDF4]',
    borderClass: 'border-[#BBF7D0]',
    accentTextClass: 'text-[#15803D]',
    stepCircleClass: 'bg-[#22C55E] text-white',
  },
  [WasteCategory.ANORGANIK]: {
    id: WasteCategory.ANORGANIK,
    label: 'Anorganik',
    shortDesc: 'Plastik, kertas, kaleng, kaca daur ulang',
    examples: ['Botol plastik', 'Kaleng & kertas'],
    badgeBgClass: 'bg-[#3B82F6]',
    badgeTextClass: 'text-white',
    softBgClass: 'bg-[#EFF6FF]',
    borderClass: 'border-[#BFDBFE]',
    accentTextClass: 'text-[#1D4ED8]',
    stepCircleClass: 'bg-[#3B82F6] text-white',
  },
  [WasteCategory.B3]: {
    id: WasteCategory.B3,
    label: 'Sampah B3',
    shortDesc: 'Baterai, lampu, elektronik, obat, kimia',
    examples: ['Baterai bekas', 'Lampu & obat'],
    badgeBgClass: 'bg-[#F97316]',
    badgeTextClass: 'text-white',
    softBgClass: 'bg-[#FFF7ED]',
    borderClass: 'border-[#FED7AA]',
    accentTextClass: 'text-[#C2410C]',
    stepCircleClass: 'bg-[#F97316] text-white',
  },
  [WasteCategory.RESIDU]: {
    id: WasteCategory.RESIDU,
    label: 'Residu',
    shortDesc: 'Puntung rokok, popok, tisu, kemasan metalik',
    examples: ['Puntung rokok', 'Popok & tisu'],
    badgeBgClass: 'bg-[#78716C]',
    badgeTextClass: 'text-white',
    softBgClass: 'bg-[#F5F5F4]',
    borderClass: 'border-[#D6D3D1]',
    accentTextClass: 'text-[#44403C]',
    stepCircleClass: 'bg-[#78716C] text-white',
  },
  [WasteCategory.TIDAK_YAKIN]: {
    id: WasteCategory.TIDAK_YAKIN,
    label: 'Tidak Yakin',
    shortDesc: 'Gambar kurang jelas atau bukan sampah',
    examples: ['Foto buram', 'Bukan sampah'],
    badgeBgClass: 'bg-[#6B7280]',
    badgeTextClass: 'text-white',
    softBgClass: 'bg-[#F3F4F6]',
    borderClass: 'border-[#D1D5DB]',
    accentTextClass: 'text-[#374151]',
    stepCircleClass: 'bg-[#6B7280] text-white',
  },
};

export const HOME_GUIDE_CATEGORIES: WasteCategory[] = [
  WasteCategory.ORGANIK,
  WasteCategory.ANORGANIK,
  WasteCategory.B3,
  WasteCategory.RESIDU,
];

export const CONFIDENCE_LABELS: Record<
  ConfidenceLevel,
  { label: string; dotClass: string; pillClass: string }
> = {
  [ConfidenceLevel.TINGGI]: {
    label: 'Keyakinan Tinggi',
    dotClass: 'bg-[#16A34A]',
    pillClass: 'bg-[#DCFCE7] text-[#14532D]',
  },
  [ConfidenceLevel.SEDANG]: {
    label: 'Keyakinan Sedang',
    dotClass: 'bg-[#D97706]',
    pillClass: 'bg-[#FEF3C7] text-[#92400E]',
  },
  [ConfidenceLevel.RENDAH]: {
    label: 'Keyakinan Rendah',
    dotClass: 'bg-[#6B7280]',
    pillClass: 'bg-[#F3F4F6] text-[#374151]',
  },
};

export const LOADING_MESSAGES: readonly string[] = [
  'Mengenali benda...',
  'Menyiapkan cara membuang...',
];
