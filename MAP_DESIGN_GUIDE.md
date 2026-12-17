# Panduan Desain Map Arena Tempur WW2 (Tanpa Coding)

Map game ini dibaca langsung dari file teks/CSV **`data/maps/ww2_arena.txt`**.  
Anda bisa membukanya dengan **Google Sheets**, **Microsoft Excel**, **LibreOffice Calc**, atau teks editor biasa.

---

## Daftar Kode Simbol Map

Setiap kotak (sel) pada CSV mewakili 1 tile isometrik (`128 × 64 px`).

### 1. Terrain (Lantai)
| Kode | Arti | Biaya Gerak (AP) | Keterangan |
|---|---|---:|---|
| `.` | Rumput / Padang | 1 AP | Jalan normal |
| `=` | Jalan Batu / Aspal | 1 AP | Jalan utama / jembatan |
| `D` | Tanah / Parit | 1 AP | Pinggir jalan & area perang |
| `~` | Kawah Bom / Lumpur | 2 AP | Area berat (melambat) |
| `W` | Kanal / Sungai | - | Tidak bisa dilewati & tidak ditempati |

### 2. Cover & Rintangan (Bisa Hancur!)
| Kode | Objek | Tipe Cover | HP | Keterangan |
|---|---|---|---:|---|
| `S` | Karung Pasir | Half Cover | 45 | Berlindung dari tembakan |
| `C` | Peti Amunisi Kayu | Half Cover | 45 | Perlindungan ringan |
| `H` | Czech Hedgehog (Besi Anti-Tank) | Half Cover | 80 | Tahan peluru lebih lama |
| `#` | Tembok Reruntuhan Bata | Full Cover | 95 | Memblokir pandangan (LoS) |
| `X` | Bangkai Kendaraan / Truk | Full Cover | 130 | Memblokir LoS & sangat kuat |
| `B` | Bunker Beton | Full Cover | 140 | Paling keras, cocok di titik kunci |
| `T` | Pohon Oak Normandy | Full Cover | 70 | Memblokir LoS & penutup sisi arena |

### 3. Titik Spawn Prajurit
- **Tim Pemain (Sekutu):** `A1` (Squad Leader), `A2` (Rifleman), `A3` (Scout Sniper), `A4` (Heavy Gunner)
- **Tim Musuh:** `E1` (Rifleman), `E2` (SMG Assault), `E3` (MG Gunner), `E4` (Bridge Guard), `E5` (Officer), `E6` (Ruins Sniper)

---

## Cara Mengedit & Mengetes Map
1. Buka `data/maps/ww2_arena.txt` di Excel / Google Sheets / teks editor (kolom dipisahkan koma `,`).
2. Ubah atau susun ulang posisi tembok (`#`), karung pasir (`S`), sungai (`W`), kawah (`~`), dan titik spawn (`A1..A4`, `E1..E6`).
   - *Pastikan semua baris memiliki jumlah kolom yang sama.*
   - *Pastikan ada jalur darat (`=` / `.` / `D`) yang menghubungkan area `A` ke area `E` jika memakai sungai (`W`).*
3. Simpan kembali sebagai `data/maps/ww2_arena.txt` (format koma `,`).
4. Buka project di **Godot 4.8** lalu tekan **F5** untuk langsung mencobanya!
