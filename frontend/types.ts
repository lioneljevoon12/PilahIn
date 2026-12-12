export enum WasteCategory {
  ORGANIK = 'organik',
  ANORGANIK = 'anorganik',
  B3 = 'b3',
  RESIDU = 'residu',
  TIDAK_YAKIN = 'tidak_yakin',
}

export enum ConfidenceLevel {
  TINGGI = 'tinggi',
  SEDANG = 'sedang',
  RENDAH = 'rendah',
}

export type AppView = 'home' | 'loading' | 'result' | 'error';

export type ErrorKind =
  | 'invalid_file'
  | 'offline'
  | 'timeout'
  | 'rate_limit'
  | 'invalid_response'
  | 'server_error';

export interface ClassificationResult {
  item_name: string;
  category: WasteCategory;
  confidence: ConfidenceLevel;
  disposal_steps: string[];
  recycle_tips: string[];
  impact_fact: string;
}

export interface PreparedImage {
  base64: string;
  mimeType: string;
  previewUrl: string;
}

export interface AppErrorState {
  kind: ErrorKind;
  title: string;
  message: string;
  detail?: string;
  canRetryCurrentImage: boolean;
}

export interface CategoryMeta {
  id: WasteCategory;
  label: string;
  shortDesc: string;
  examples: [string, string];
  badgeBgClass: string;
  badgeTextClass: string;
  softBgClass: string;
  borderClass: string;
  accentTextClass: string;
  stepCircleClass: string;
}
