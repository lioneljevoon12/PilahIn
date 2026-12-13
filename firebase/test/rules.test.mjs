// Tes aturan keamanan Firestore. Dijalankan di Firebase Emulator (lihat `npm run test:rules`);
// memakai proyek "demo-pilahin", jadi tidak menyentuh project Firebase yang sebenarnya.

import test, { before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  Timestamp,
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  limit,
  orderBy,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
} from 'firebase/firestore';

const here = path.dirname(fileURLToPath(import.meta.url));
const RULES_PATH = path.resolve(here, '../firestore.rules');
const ROOT = path.resolve(here, '../..');

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-pilahin',
    firestore: { rules: fs.readFileSync(RULES_PATH, 'utf8') },
  });
});

after(async () => {
  await env.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
});

// ------------------------------------------------------------------ alat bantu

const asGoogle = (uid) => env.authenticatedContext(uid, { firebase: { sign_in_provider: 'google.com' } }).firestore();
const asAnonymous = (uid) => env.authenticatedContext(uid, { firebase: { sign_in_provider: 'anonymous' } }).firestore();
const asGuest = () => env.unauthenticatedContext().firestore();

const entryRef = (db, uid, id = 'e1') => doc(db, 'users', uid, 'history', id);
const profileRef = (db, uid) => doc(db, 'users', uid);

const validEntry = (over = {}) => ({
  ts: Timestamp.now(),
  item_name: 'Botol plastik PET',
  category: 'anorganik',
  material: 'pet',
  source: 'photo',
  ...over,
});

const validProfile = (over = {}) => ({ city: 'surabaya', updated_at: serverTimestamp(), ...over });

/** Menulis data langsung (melewati aturan) sebagai keadaan awal tes. */
async function seed(uid, id = 'e1', data = validEntry()) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(entryRef(ctx.firestore(), uid, id), data);
  });
}

async function seedProfile(uid) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(profileRef(ctx.firestore(), uid), { city: 'surabaya', updated_at: Timestamp.now() });
  });
}

// ------------------------------------------------------------------ tanpa login

test('tanpa login: tidak bisa membaca atau menulis apa pun', async () => {
  await seed('alice');
  await seedProfile('alice');
  const db = asGuest();
  await assertFails(getDoc(entryRef(db, 'alice')));
  await assertFails(getDoc(profileRef(db, 'alice')));
  await assertFails(setDoc(entryRef(db, 'alice', 'baru'), validEntry()));
  await assertFails(setDoc(profileRef(db, 'alice'), validProfile()));
  await assertFails(deleteDoc(entryRef(db, 'alice')));
  await assertFails(getDocs(collection(db, 'users', 'alice', 'history')));
});

// ------------------------------------------------------------------ pemilik

test('pemilik: membuat, membaca, memperbarui, dan menghapus riwayatnya sendiri', async () => {
  const db = asGoogle('alice');
  await assertSucceeds(setDoc(entryRef(db, 'alice'), validEntry()));
  await assertSucceeds(getDoc(entryRef(db, 'alice')));
  await assertSucceeds(setDoc(entryRef(db, 'alice'), validEntry({ item_name: 'Diperbarui' })));
  await assertSucceeds(deleteDoc(entryRef(db, 'alice')));
});

test('pemilik: daftar riwayat terbaru dulu dengan batas (kueri yang dipakai app)', async () => {
  await seed('alice', 'a');
  await seed('alice', 'b');
  const db = asGoogle('alice');
  const snapshot = await assertSucceeds(
    getDocs(query(collection(db, 'users', 'alice', 'history'), orderBy('ts', 'desc'), limit(200)))
  );
  assert.equal(snapshot.size, 2);
});

test('pemilik: profil kota dibuat, dibaca, diperbarui, dan dihapus', async () => {
  const db = asGoogle('alice');
  await assertSucceeds(setDoc(profileRef(db, 'alice'), validProfile()));
  await assertSucceeds(getDoc(profileRef(db, 'alice')));
  await assertSucceeds(setDoc(profileRef(db, 'alice'), validProfile({ city: 'bandung' })));
  await assertSucceeds(deleteDoc(profileRef(db, 'alice')));
});

test('pengguna anonim juga pemilik datanya sendiri (sesuai PRD: hanya pemilik)', async () => {
  const db = asAnonymous('anon1');
  await assertSucceeds(setDoc(entryRef(db, 'anon1'), validEntry()));
  await assertFails(getDoc(entryRef(db, 'alice')));
});

test('pemilik: menghapus semua riwayat satu per satu (hapus akun)', async () => {
  await seed('alice', 'a');
  await seed('alice', 'b');
  const db = asGoogle('alice');
  const snapshot = await getDocs(collection(db, 'users', 'alice', 'history'));
  for (const d of snapshot.docs) await assertSucceeds(deleteDoc(d.ref));
  const after = await getDocs(collection(db, 'users', 'alice', 'history'));
  assert.equal(after.size, 0);
});

// ------------------------------------------------------------------ pengguna lain

test('pengguna A tidak bisa membaca data pengguna B', async () => {
  await seed('bob');
  await seedProfile('bob');
  const db = asGoogle('alice');
  await assertFails(getDoc(entryRef(db, 'bob')));
  await assertFails(getDoc(profileRef(db, 'bob')));
  await assertFails(getDocs(collection(db, 'users', 'bob', 'history')));
  await assertFails(getDocs(query(collection(db, 'users', 'bob', 'history'), orderBy('ts', 'desc'), limit(200))));
});

test('pengguna A tidak bisa menulis, memperbarui, atau menghapus data pengguna B', async () => {
  await seed('bob');
  await seedProfile('bob');
  const db = asGoogle('alice');
  await assertFails(setDoc(entryRef(db, 'bob', 'baru'), validEntry()));
  await assertFails(setDoc(entryRef(db, 'bob'), validEntry({ item_name: 'Dibajak' })));
  await assertFails(updateDoc(entryRef(db, 'bob'), { item_name: 'Dibajak' }));
  await assertFails(deleteDoc(entryRef(db, 'bob')));
  await assertFails(setDoc(profileRef(db, 'bob'), validProfile()));
  await assertFails(deleteDoc(profileRef(db, 'bob')));

  // dan data B tetap utuh
  const asBob = asGoogle('bob');
  const snap = await assertSucceeds(getDoc(entryRef(asBob, 'bob')));
  assert.equal(snap.data().item_name, 'Botol plastik PET');
});

test('uid pada jalur harus sama persis (tidak ada pencocokan sebagian)', async () => {
  const db = asGoogle('alice');
  await assertFails(setDoc(entryRef(db, 'alice2'), validEntry()));
  await assertFails(setDoc(entryRef(db, 'alic'), validEntry()));
  await assertFails(setDoc(entryRef(db, 'ALICE'), validEntry()));
});

// ------------------------------------------------------------------ validasi isi

test('field yang tidak dikenal ditolak (mis. nama, email, foto)', async () => {
  const db = asGoogle('alice');
  for (const extra of [
    { email: 'a@b.test' },
    { display_name: 'Lionel' },
    { name: 'Lionel' },
    { photo: 'data:image/png;base64,AAAA' },
    { image: 'x' },
    { photo_url: 'https://x.test/a.jpg' },
    { uid: 'alice' },
    { apa_saja: 1 },
  ]) {
    await assertFails(setDoc(entryRef(db, 'alice'), validEntry(extra)));
  }
});

test('profil: nama, email, dan field lain ditolak', async () => {
  const db = asGoogle('alice');
  for (const extra of [{ email: 'a@b.test' }, { display_name: 'Lionel' }, { photo: 'x' }, { uid: 'alice' }]) {
    await assertFails(setDoc(profileRef(db, 'alice'), validProfile(extra)));
  }
});

test('field wajib tidak boleh hilang', async () => {
  const db = asGoogle('alice');
  for (const key of ['ts', 'item_name', 'category', 'material', 'source']) {
    const data = validEntry();
    delete data[key];
    await assertFails(setDoc(entryRef(db, 'alice'), data));
  }
  await assertFails(setDoc(profileRef(db, 'alice'), { city: 'surabaya' }));
  await assertFails(setDoc(profileRef(db, 'alice'), { updated_at: serverTimestamp() }));
});

test('tipe yang salah ditolak', async () => {
  const db = asGoogle('alice');
  await assertFails(setDoc(entryRef(db, 'alice'), validEntry({ ts: '2026-12-13' })));
  await assertFails(setDoc(entryRef(db, 'alice'), validEntry({ ts: 1760000000000 })));
  await assertFails(setDoc(entryRef(db, 'alice'), validEntry({ item_name: 123 })));
  await assertFails(setDoc(entryRef(db, 'alice'), validEntry({ item_name: ['a'] })));
  await assertFails(setDoc(entryRef(db, 'alice'), validEntry({ category: 5 })));
  await assertFails(setDoc(entryRef(db, 'alice'), validEntry({ material: null })));
  await assertFails(setDoc(entryRef(db, 'alice'), validEntry({ source: {} })));
  await assertFails(setDoc(profileRef(db, 'alice'), validProfile({ city: 5 })));
  await assertFails(setDoc(profileRef(db, 'alice'), validProfile({ updated_at: 'kemarin' })));
});

test('category: hanya yang dikenal; tidak_yakin tidak pernah disimpan', async () => {
  const db = asGoogle('alice');
  for (const category of ['organik', 'anorganik', 'b3', 'residu']) {
    await assertSucceeds(setDoc(entryRef(db, 'alice', `c-${category}`), validEntry({ category })));
  }
  for (const category of ['tidak_yakin', 'Organik', 'B3', '', 'lainnya', 'organik ']) {
    await assertFails(setDoc(entryRef(db, 'alice', 'x'), validEntry({ category })));
  }
});

test('material dan source: hanya nilai yang dikenal', async () => {
  const db = asGoogle('alice');
  const materials = ['pet', 'hdpe', 'pp', 'ps', 'ldpe_film', 'kardus', 'kertas', 'kaleng_aluminium', 'logam_lain', 'kaca', 'lainnya', 'none'];
  for (const material of materials) {
    await assertSucceeds(setDoc(entryRef(db, 'alice', `m-${material}`), validEntry({ material })));
  }
  for (const source of ['photo', 'text', 'audit']) {
    await assertSucceeds(setDoc(entryRef(db, 'alice', `s-${source}`), validEntry({ source })));
  }
  await assertFails(setDoc(entryRef(db, 'alice'), validEntry({ material: 'emas' })));
  await assertFails(setDoc(entryRef(db, 'alice'), validEntry({ material: 'PET' })));
  await assertFails(setDoc(entryRef(db, 'alice'), validEntry({ source: 'kamera' })));
  await assertFails(setDoc(entryRef(db, 'alice'), validEntry({ source: '' })));
});

test('item_name: 1 sampai 120 karakter', async () => {
  const db = asGoogle('alice');
  await assertSucceeds(setDoc(entryRef(db, 'alice', 'satu'), validEntry({ item_name: 'a' })));
  await assertSucceeds(setDoc(entryRef(db, 'alice', 'batas'), validEntry({ item_name: 'a'.repeat(120) })));
  await assertFails(setDoc(entryRef(db, 'alice', 'kosong'), validEntry({ item_name: '' })));
  await assertFails(setDoc(entryRef(db, 'alice', 'panjang'), validEntry({ item_name: 'a'.repeat(121) })));
});

test('id dokumen: huruf, angka, garis bawah, strip; maksimal 64', async () => {
  const db = asGoogle('alice');
  await assertSucceeds(setDoc(entryRef(db, 'alice', 'mj4x2k9a-1b2c3d'), validEntry()));
  await assertSucceeds(setDoc(entryRef(db, 'alice', 'a'.repeat(64)), validEntry()));
  await assertFails(setDoc(entryRef(db, 'alice', 'a'.repeat(65)), validEntry()));
  await assertFails(setDoc(entryRef(db, 'alice', 'spasi ganda'), validEntry()));
  await assertFails(setDoc(entryRef(db, 'alice', 'titik.titik'), validEntry()));
});

test('profil: kota huruf kecil/angka/_/- dan 1 sampai 40 karakter', async () => {
  const db = asGoogle('alice');
  await assertSucceeds(setDoc(profileRef(db, 'alice'), validProfile({ city: 'kota-baru_2' })));
  await assertFails(setDoc(profileRef(db, 'alice'), validProfile({ city: '' })));
  await assertFails(setDoc(profileRef(db, 'alice'), validProfile({ city: 'Surabaya' })));
  await assertFails(setDoc(profileRef(db, 'alice'), validProfile({ city: 'a b' })));
  await assertFails(setDoc(profileRef(db, 'alice'), validProfile({ city: 'a'.repeat(41) })));
  await assertFails(setDoc(profileRef(db, 'alice'), validProfile({ city: '<script>' })));
});

test('memperbarui dengan field tambahan ditolak', async () => {
  await seed('alice');
  const db = asGoogle('alice');
  await assertFails(updateDoc(entryRef(db, 'alice'), { email: 'a@b.test' }));
  await assertFails(updateDoc(entryRef(db, 'alice'), { category: 'tidak_yakin' }));
  await assertSucceeds(updateDoc(entryRef(db, 'alice'), { item_name: 'Nama baru' }));
});

// ------------------------------------------------------------------ jalur lain

test('semua jalur lain ditolak, bahkan untuk pengguna yang masuk', async () => {
  const db = asGoogle('alice');
  await assertFails(setDoc(doc(db, 'publik', 'x'), { a: 1 }));
  await assertFails(getDoc(doc(db, 'publik', 'x')));
  await assertFails(setDoc(doc(db, 'users', 'alice', 'lain', 'x'), { a: 1 }));
  await assertFails(getDoc(doc(db, 'users', 'alice', 'lain', 'x')));
  await assertFails(getDocs(collection(db, 'users')));
  await assertFails(setDoc(doc(db, 'users', 'alice', 'history', 'a', 'anak', 'b'), { a: 1 }));
});
