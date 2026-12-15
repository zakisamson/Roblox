# Trivia Race UI — Technical Requirements

## Tujuan

Dokumen ini menerjemahkan mockup **Roblox Trivia Race UI Showcase** menjadi
requirement visual dan struktur widget Roblox UI. Dokumen ini hanya menetapkan
presentasi UI; bukan spesifikasi gameplay, remote, ekonomi, atau perubahan
server.

## Referensi dan batas akurasi

- Referensi visual: `Roblox Trivia Race UI Showcase.png`.
- Kanvas referensi: sekitar **1672 × 941 px**.
- Mockup adalah showcase beberapa panel/state yang disusun dalam satu gambar.
  Jangan menganggap seluruh panel harus terlihat bersamaan di satu layar.
- Ukuran, warna, posisi, font, dan teks di bawah adalah estimasi visual dari
  mockup. Gunakan sebagai baseline, lalu verifikasi pada Roblox Studio.
- Gambar karakter, ikon, confetti, piala, coin, dan thumbnail memerlukan asset
  tersendiri. Asset ID tidak dapat ditentukan dari mockup.

### Konversi koordinat

Rect yang dicantumkan sebagai `(x, y, width, height)` mengacu ke kanvas gambar.
Konversi langsung ke skala kanvas:

```lua
Position = UDim2.fromScale(x / 1672, y / 941)
Size     = UDim2.fromScale(width / 1672, height / 941)
```

Contoh untuk panel Power-ups `(990, 20, 422, 266)`:

```lua
Position = UDim2.new(0.592, 0, 0.021, 0)
Size     = UDim2.new(0.252, 0, 0.283, 0)
```

Nilai tersebut hanya untuk merekonstruksi susunan showcase. Untuk UI game,
atur ulang posisi dan anchor per layar/aspect ratio; jangan memakai posisi
kanvas showcase sebagai layout final untuk semua perangkat.

## Style tokens

| Token | Nilai RGB perkiraan | Penggunaan |
|---|---:|---|
| `PanelDark` | `(25, 31, 47)` | Panel utama |
| `PanelInner` | `(39, 48, 67)` | Panel dalam, tab nonaktif |
| `OutlineDark` | `(7, 10, 18)` | Stroke/outline |
| `AccentYellow` | `(255, 211, 25)` | Header, tab aktif, highlight |
| `ActionGreen` | `(17, 200, 46)` | True, Play, Self Buff |
| `ActionRed` | `(226, 31, 40)` | False, Leave, counter merah |
| `ActionBlue` | `(20, 111, 245)` | Stage aktif, Resume |
| `AccentPurple` | `(126, 35, 223)` | Global Debuff |
| `AccentOrange` | `(222, 111, 17)` | Targeted Debuff |
| `TextWhite` | `(255, 255, 255)` | Teks utama |
| `TextMuted` | `(205, 211, 222)` | Teks sekunder |

RGB adalah perkiraan dari gambar, bukan hasil color sampling. Sesuaikan agar
kontras teks dan ikon tetap baik.

### Tipografi dan bentuk

- Judul dekoratif / tombol besar: `Enum.Font.Bangers`.
- Angka penting / label yang tebal: `Enum.Font.GothamBlack`.
- Teks isi / nama pemain: `Enum.Font.GothamBold`.
- Estimasi ukuran: judul `28–48`, isi `16–24`, angka besar `30–42`.
- Warna teks utama putih; judul/header sering menggunakan kuning.
- Panel: `BorderSizePixel = 0`, `BackgroundTransparency = 0`.
- Panel umum: `UICorner.CornerRadius = UDim.new(0, 12–18)`.
- Outline: `UIStroke.Color = OutlineDark`, `Thickness = 3–5`.
- Teks judul dapat menggunakan `TextStrokeColor3 = OutlineDark` dan
  `TextStrokeTransparency = 0.1–0.25`.
- Utamakan `TextSize` eksplisit dan `TextWrapped` sesuai kebutuhan daripada
  mengandalkan `TextScaled` untuk semua label.

## Struktur UI yang disarankan

Gunakan satu `ScreenGui` dengan panel terpisah berdasarkan state. Komponen
bersama boleh berupa ModuleScript/helper sesuai pola repo.

```text
ScreenGui
├─ GameplayHUD
│  ├─ RaceHeader
│  ├─ RaceProgress
│  ├─ PowerUpsPanel
│  ├─ CurrencyAndNavigation
│  ├─ EffectSummary
│  ├─ QuestionPanel
│  └─ TimerPanel
├─ RaceResult
│  ├─ WinnerBanner
│  └─ Leaderboard
├─ MainMenu
│  └─ RankedRaceCard
├─ ShopPanel
├─ PausePanel
└─ RewardToast
```

`RaceResult`, `MainMenu`, `ShopPanel`, `PausePanel`, dan `RewardToast` adalah
panel/state terpisah. Atur `Visible` dan `ZIndex` berdasarkan state yang
memang berlaku; jangan tampilkan semua contoh showcase bersamaan.

## Spesifikasi widget

### 1. Gameplay HUD

| Widget | Rect referensi `(x, y, w, h)` | Komponen utama |
|---|---:|---|
| Race header | `(32, 20, 439, 84)` | `Frame`, ikon, `TextLabel` |
| Progress/counter | `(500, 22, 418, 75)` | `Frame`, beberapa `TextLabel` |
| Stage strip | `(60, 107, 854, 77)` | `Frame`, tombol stage, `UIListLayout` |
| Power-ups | `(990, 20, 422, 266)` | `Frame`, header, 3 kartu |
| Currency | `(1452, 22, 200, 62)` | `Frame`, ikon, angka, tombol |
| Navigation | `(1438, 108, 222, 72)` | 3 `ImageButton` |
| Effect summary | `(44, 203, 124, 158)` | `Frame`, 3 baris efek |

#### Race header

- Panel gelap berbentuk kapsul/persegi membulat.
- Ikon bendera di kiri dan teks `RANKED RACE` di kanan.
- Teks putih, `Bangers`, estimasi `TextSize = 40`.
- Ikon bendera memakai `ImageLabel` atau `ImageButton` jika interaktif.

#### Progress dan counter

- Progress memakai panel gelap dengan label kuning `PROGRESS` dan angka besar
  `7 / 25`.
- Label: `Bangers`, estimasi `TextSize = 24`; angka: `GothamBlack`,
  estimasi `TextSize = 38`.
- Counter `CRUMBLE BELOW` berupa panel merah terpisah dengan angka besar di
  sebelah kanan.
- Teks pada counter harus mengikuti state gameplay yang diberikan controller;
  jangan hardcode nilai berjalan.

#### Stage strip

- Horizontal, `UIListLayout.FillDirection = Enum.FillDirection.Horizontal`.
- Jarak antar sel sekitar `6 px`; sel persegi, sekitar `55–65 px`.
- Selesai: hijau; aktif: biru; mendatang: abu-abu gelap.
- Nomor rata tengah, `GothamBlack`, estimasi `TextSize = 28`.
- Gunakan label `...` bila stage antara tidak ditampilkan.
- Indikator segitiga untuk stage aktif dapat berupa `ImageLabel` atau `Frame`
  dekoratif di bawah sel.
- Bedakan visual stage selesai/aktif/mendatang; interaksi klik tidak
  ditunjukkan dalam mockup.

#### Power-ups

- Panel gelap dengan header kuning `POWER-UPS`.
- Tiga kolom: `SELF BUFF`, `TARGETED DEBUFF`, `GLOBAL DEBUFF`.
- Tiap kartu memuat ikon besar, label, lalu nilai seperti `+1` atau `-1`.
- Warna aksen masing-masing: hijau, oranye, ungu.
- Susun kolom secara horizontal dengan `UIListLayout` dan `UIPadding`
  sekitar `8–12 px`.
- Nilai efek: `GothamBlack`, estimasi `TextSize = 30`.
- Tombol, charge, cooldown, dan availability harus mencerminkan data/controller
  yang ada; jangan menambah aturan gameplay baru dari mockup.

#### Currency dan navigation

- Currency menampilkan ikon coin, angka (contoh mockup: `125`), dan tombol
  tambah hijau.
- Cart, statistik, dan settings masing-masing berupa `ImageButton`.
- Ukuran visual tombol navigasi sekitar `65 × 65 px`, jarak sekitar `8 px`.
- Perilaku tombol tujuan halaman tidak dijelaskan oleh mockup; wiring perlu
  mengikuti fitur yang sudah ada atau diklarifikasi.

#### Effect summary

- Tiga baris berisi ikon efek dan nilainya: `+1`, `-1`, `-1`.
- Baris berupa panel gelap membulat dengan ikon di kiri dan angka di kanan.
- Warna ikon mengikuti jenis efek terkait.

### 2. Pertanyaan dan timer

| Widget | Rect referensi `(x, y, w, h)` | Komponen utama |
|---|---:|---|
| Timer | `(18, 388, 190, 222)` | `Frame`, ikon, teks, progress bar |
| Question panel | `(188, 354, 641, 280)` | `Frame`, prompt, 2 tombol |
| Question header | `(332, 352, 283, 52)` | `TextLabel`/`Frame` kuning |

#### Question panel

- Panel gelap, sudut sekitar `18 px`, outline tebal.
- `ClipsDescendants = false` agar header dapat menumpang di atas tepi panel.
- Header kuning berisi `QUESTION 7 / 25`, `Bangers`, estimasi
  `TextSize = 28`.
- Prompt di tengah, putih, `GothamBlack`, estimasi `TextSize = 32`,
  `TextWrapped = true`, `TextXAlignment = Center`.
- Dua tombol besar di bawah prompt:
  - `TRUE`: hijau.
  - `FALSE`: merah.
- Masing-masing tombol dapat disusun dari `TextButton` + ikon (`ImageLabel`)
  + teks (`TextLabel`) agar ikon dan label dapat disejajarkan terpisah.
- Teks tombol: `Bangers`, estimasi `TextSize = 34`.
- Prompt, nomor, dan ketersediaan jawaban berasal dari state soal, bukan teks
  hardcode UI.

#### Timer

- Panel terpisah di sisi kiri question panel.
- Isi: ikon stopwatch, teks waktu (contoh `4.5s`), dan progress bar.
- Angka berwarna kuning, `GothamBlack`, estimasi `TextSize = 40`.
- Progress bar terdiri dari track gelap dan fill kuning yang mengikuti waktu
  tersisa dari state/controller.

### 3. Hasil balapan

| Widget | Rect referensi `(x, y, w, h)` | Komponen utama |
|---|---:|---|
| Winner banner | `(875, 336, 437, 309)` | Banner, teks, crown, dekorasi |
| Leaderboard | `(1333, 321, 324, 320)` | Header, tab, 5 baris |

#### Winner banner

- Banner kuning miring dengan teks putih `RACE FINISHED!` dan outline gelap.
- Teks utama: `Bangers`, estimasi `TextSize = 48`.
- Baris bawah berisi ikon crown dan teks `You're the winner!` pada panel
  gelap.
- Karakter/confetti adalah dekorasi terpisah dari panel teks.
- Jika karakter ditampilkan sebagai UI 3D, pertimbangkan `ViewportFrame`;
  jika karakter berada di dunia game, render sebagai karakter 3D dalam scene.
- State hasil selain winner belum diwakili secara visual; jangan mengarang
  varian hasil tanpa requirement tambahan.

#### Leaderboard

- Panel gelap dengan ikon piala dan judul `RACE LEADERBOARD`.
- Dua tab: `Most Wins` dan `Most Answers`; tab aktif kuning, nonaktif gelap.
- Lima baris pemain: peringkat, nama, skor.
- Susun baris vertikal menggunakan `UIListLayout`; pakai satu template baris.
- Peringkat 1–3 mendapat warna/aksen khusus; skor rata kanan.
- Nama: `GothamBold`; skor: `GothamBlack`.
- Isi leaderboard harus memakai sumber data yang disepakati; mockup tidak
  menentukan apakah data real-time, statis, global, atau per-session.

### 4. Main menu / mode card

| Widget | Rect referensi `(x, y, w, h)` |
|---|---:|
| Ranked Race card | `(19, 674, 494, 242)` |

- Panel gelap dengan outline dan header kuning `RANKED RACE`.
- Thumbnail mode di kiri; judul/deskripsi di kanan.
- Deskripsi contoh: `Race to the finish, answer your way!`, `GothamBold`,
  putih, `TextWrapped = true`.
- Tombol `PLAY` hijau lebar di bagian bawah, dengan ikon play.
- Label tombol: `Bangers`, estimasi `TextSize = 36`.
- Tujuan dan transisi tombol mengikuti flow mode/lobby yang sudah ada.

### 5. Shop

| Widget | Rect referensi `(x, y, w, h)` |
|---|---:|
| Shop panel | `(547, 664, 440, 254)` |

- Panel gelap dengan header kuning `SHOP`.
- Tab kategori: `Auras`, `Effects`, `Titles`, `Emotes`.
- Tab aktif kuning; tab nonaktif gelap.
- Area item berupa grid kartu; gunakan `UIGridLayout` bila jumlah item/kolom
  dinamis.
- Kartu memuat ikon/item dan harga coin di bagian bawah.
- Harga menampilkan ikon coin kecil + angka (`200` atau `300` pada mockup).
- Harga: `GothamBlack`, estimasi `TextSize = 18`.
- Mockup hanya menjelaskan tampilan; purchase flow, inventory, dan katalog
  tidak didefinisikan di dokumen ini.

### 6. Pause menu

| Widget | Rect referensi `(x, y, w, h)` |
|---|---:|
| Pause panel | `(1020, 666, 309, 254)` |

- Panel gelap dengan header kuning `PAUSED`.
- Tiga tombol vertikal:
  - `Resume`: biru.
  - `Rules`: abu-abu.
  - `Leave`: merah.
- Tiap tombol memuat ikon di kiri dan label di tengah.
- Susun dengan `UIListLayout.FillDirection = Vertical`, jarak sekitar
  `6–8 px`.
- Label: `GothamBlack`, estimasi `TextSize = 22`.
- Jika dibutuhkan, tampilkan scrim/latar gelap transparan di belakang panel.
  Mockup tidak menetapkan opacity scrim atau perilaku tombol.

### 7. Reward toast

| Widget | Rect referensi `(x, y, w, h)` |
|---|---:|
| Reward toast | `(1357, 723, 294, 103)` |

- Panel gelap membulat dengan outline; ikon bintang di kiri.
- Teks utama `+25 Coins`: kuning, `GothamBlack`, estimasi `TextSize = 22`.
- Deskripsi `For winning the match!`: putih, `GothamBold`, estimasi
  `TextSize = 16`.
- Durasi tampil, animasi masuk/keluar, dan stacking toast belum ditentukan
  oleh mockup.

## Responsiveness dan Roblox UI

- Gunakan `ScreenGui` dan panel `Frame` terpisah, dengan `ZIndex` yang
  konsisten untuk panel, outline, ikon, teks, dan overlay.
- Pertahankan safe area untuk tombol penting; jangan meletakkan kontrol di
  bawah topbar/CoreGui atau tepi layar yang berisiko tertutup.
- Gunakan `UIListLayout`, `UIGridLayout`, `UIPadding`, dan
  `UIAspectRatioConstraint` jika sesuai, bukan posisi manual untuk setiap
  item berulang.
- Tambahkan `UIScale` atau breakpoint layout jika diperlukan setelah target
  perangkat/resolusi diputuskan.
- Uji minimal pada aspect ratio PC widescreen dan mobile. Mockup berorientasi
  landscape; layout mobile belum ditentukan.
- Asset yang belum tersedia perlu ditandai sebagai placeholder, bukan diganti
  dengan asset ID tebakan.

## Batas implementasi

- Dokumen ini adalah spesifikasi visual; tidak mengizinkan perubahan pada
  aturan/gameplay server.
- UI menampilkan state dari controller/data yang sudah ada. Jangan memindahkan
  keputusan gameplay, hasil match, reward, atau validasi ke client.
- Jangan menambah perilaku tombol yang tidak didefinisikan di atas tanpa
  konfirmasi/requirement lain.
- Ikuti struktur, helper, dan gaya kode UI yang sudah ada di repo.
- Sebelum mengimplementasikan, baca ulang file target terbaru di disk karena
  repo dapat berubah oleh session/agent lain.

## Hal yang masih perlu diputuskan sebelum final polish

1. Target utama: PC saja atau PC dan mobile?
2. Apakah Shop, Leaderboard, dan Settings sudah memiliki flow/data yang harus
   dihubungkan, atau visual placeholder dahulu?
3. Asset final untuk ikon, thumbnail, karakter, confetti, dan item shop.
4. Apakah hasil selain winner perlu state/banner tersendiri?
5. Durasi dan animasi untuk reward toast.
6. Apakah leaderboard menampilkan data global, per-session, atau data lain.

## Acceptance checklist

- [ ] Panel dan widget dipisah sesuai state; showcase tidak dirender sebagai
      satu layar penuh secara bersamaan.
- [ ] Warna, bentuk, typography, dan hirarki visual mendekati token di dokumen.
- [ ] Stage progress membedakan selesai, aktif, dan mendatang.
- [ ] Timer dan progress bar mencerminkan state yang diterima UI.
- [ ] Tombol jawaban, Play, Resume, Rules, Leave, tab, dan navigasi dapat
      dibedakan secara visual.
- [ ] Konten dinamis (soal, pemain, skor, currency, efek) tidak di-hardcode
      sebagai data gameplay.
- [ ] UI diuji pada resolusi/aspect ratio target dan tidak terpotong.
- [ ] Asset yang belum ada tetap ditandai sebagai placeholder.
- [ ] Perubahan tidak mengubah aturan gameplay atau otoritas server.
