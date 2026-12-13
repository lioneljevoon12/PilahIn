// Mengisi data/prices.json dari pencarian bersumber (Gemini + Google Search grounding).
//
//   npm run prices:refresh                          semua bahan, semua kota
//   npm run prices:refresh -- --city surabaya       satu kota
//   npm run prices:refresh -- --material pet        satu bahan
//   npm run prices:refresh -- --dry-run             tampilkan hasil tanpa menulis berkas
//
// Hanya hasil yang lolos batas kewajaran dan punya sumber yang ditulis; sisanya dibiarkan.
// Butuh kredensial Gemini yang sama dengan server (GEMINI_API_KEY atau Vertex AI).

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createGenAIClient } from '../lib/genai-client.mjs';
import { refreshPrices } from '../lib/price-refresh.mjs';
import {
  PRICES_FILE,
  PRICE_MATERIALS,
  SUPPORTED_CITIES,
  normalizeCityId,
  readJsonFile,
  writeJsonAtomic,
} from '../lib/prices.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));

export function parseArgs(argv) {
  const args = { city: null, material: null, dryRun: false, model: null, delayMs: 1500, help: false };
  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (a === '--dry-run') args.dryRun = true;
    else if (a === '--help' || a === '-h') args.help = true;
    else if (a === '--city') args.city = argv[++i];
    else if (a === '--material') args.material = argv[++i];
    else if (a === '--model') args.model = argv[++i];
    else if (a === '--delay-ms') args.delayMs = Number(argv[++i]);
    else throw new Error(`Argumen tidak dikenal: ${a}`);
  }
  return args;
}

const HELP = `Penggunaan: npm run prices:refresh -- [--city ID] [--material ID] [--dry-run] [--model NAMA]
Kota: ${SUPPORTED_CITIES.map((c) => c.id).join(', ')}
Bahan: ${PRICE_MATERIALS.join(', ')}`;

function fmt(entry) {
  return entry ? `${entry.min}-${entry.max}` : '-';
}

export async function main(argv = process.argv.slice(2)) {
  const args = parseArgs(argv);
  if (args.help) {
    console.log(HELP);
    return 0;
  }

  const envFile = path.resolve(here, '../../.env');
  if (fs.existsSync(envFile) && typeof process.loadEnvFile === 'function') process.loadEnvFile(envFile);

  const cities = args.city ? [normalizeCityId(args.city)] : SUPPORTED_CITIES.map((c) => c.id);
  if (cities.includes(null)) throw new Error(`Kota tidak didukung: ${args.city}\n${HELP}`);
  const materials = args.material ? [args.material] : PRICE_MATERIALS;
  for (const m of materials) {
    if (!PRICE_MATERIALS.includes(m)) throw new Error(`Bahan tidak dikenal: ${m}\n${HELP}`);
  }

  const dataDir = process.env.PRICES_DIR || path.resolve(here, '../data');
  const file = path.join(dataDir, PRICES_FILE);
  const existing = await readJsonFile(file);
  const ai = createGenAIClient();
  const model = args.model || process.env.GEMINI_MODEL || 'gemini-3.8-flash';

  console.log(`Mengisi harga: ${cities.join(', ')} | ${materials.length} bahan | model ${model}${args.dryRun ? ' | DRY RUN' : ''}`);

  const { data, report } = await refreshPrices({
    ai,
    model,
    cities,
    materials,
    existing,
    delayMs: args.delayMs,
    log: (r) => {
      const detail = r.status === 'updated' ? `${fmt(r.before)} -> ${fmt(r.after)} Rp/kg` : r.reason;
      console.log(`  [${r.status.padEnd(8)}] ${r.city}/${r.material}: ${detail}`);
    },
  });

  const count = (s) => report.filter((r) => r.status === s).length;
  console.log(`Selesai: ${count('updated')} diperbarui, ${count('kept')} dibiarkan (nilai lama), ${count('rejected')} ditolak.`);

  if (args.dryRun) {
    console.log('DRY RUN: tidak ada berkas yang ditulis.');
  } else if (count('updated') > 0) {
    await writeJsonAtomic(file, data);
    console.log(`Ditulis: ${file}`);
  } else {
    console.log('Tidak ada yang lolos validasi, berkas tidak diubah.');
  }
  return 0;
}

const isMain = process.argv[1] && pathToFileURL(path.resolve(process.argv[1])).href === import.meta.url;
if (isMain) {
  main().then(
    (code) => process.exit(code),
    (err) => {
      console.error(`Gagal: ${err instanceof Error ? err.message : err}`);
      process.exit(1);
    }
  );
}
