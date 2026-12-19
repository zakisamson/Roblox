# AGENTS.md — TrueOrFalse (Roblox)

Panduan untuk agent AI yang bekerja di repo ini.

## Aturan utama: JANGAN buka Roblox Studio baru

- **Jangan pernah** menjalankan `Start-Process RobloxStudioBeta.exe`,
  `Invoke-Item`, atau cara apa pun untuk membuka Studio / file `.rbxlx`.
- **Jangan** menutup (`Stop-Process`) atau me-restart Roblox Studio milik user.
- **Jangan** menghapus `*.rbxlx.lock` — lock itu milik sesi Studio user.

Alasannya: user sudah membuka Studio sendiri dan tersambung ke MCP. Membuka
Studio baru membuat window ganda, konflik lock file, dan perubahan tidak
tersinkron.

### Cara kerja yang benar

1. Sebelum menyentuh Studio, panggil `list_roblox_studios` untuk melihat
   instance yang terhubung.
2. Pilih instance yang `name`-nya cocok dengan place user, lalu teruskan
   `studio_id` itu ke **setiap** tool Roblox berikutnya.
3. Verifikasi perubahan lewat MCP pada instance tersebut:
   - `execute_luau` untuk cek/inspect instance atau menjalankan kode uji.
   - `get_console_output` untuk membaca Output (error/warn/print).
   - `screen_capture` untuk cek visual.
   - `start_stop_play` hanya jika perlu playtest, lalu **selalu** stop lagi.
   - `save_place` / publish **hanya** kalau user memintanya secara eksplisit.
4. Kalau `list_roblox_studios` kosong / Studio tidak terhubung: **berhenti**,
   jangan cari jalan sendiri. Minta user membuka Studio dan mengaktifkan
   MCP server (Studio → Assistant settings → MCP server).

## Alur build & sinkronisasi

- Rojo project: `default.project.json`
  - `src/shared` → `ReplicatedStorage.Shared`
  - `src/server` → `ServerScriptService.Server`
  - `src/client` → `StarterPlayer.StarterPlayerScripts`
- Aset fisik (lobby, platform mode, pad Trivia, arena, peta Ranked Race) disimpan
  di place, **bukan** di repo dan tidak dikelola Rojo. User memindah/mengubahnya
  di editor Studio lalu save/publish; kode hanya mencarinya (lihat
  `src/server/MapBuilder.lua`: tag `LobbySpawn`, `ArenaSpawn`, `ModeZone` +
  atribut `ModeId`, `TriviaZone`, `SniperBarrel`, part `Sign_<ModeId>`).
- Sinkronisasi normal: `rojo serve`, lalu user connect lewat plugin Rojo di
  Studio-nya. **Jangan** rebuild lalu buka file `.rbxlx` sebagai gantinya.
- Build file place (hanya jika diminta / untuk validasi CI):
  - `rojo build default.project.json -o TrueOrFalse.rbxlx`
  - `python build.py` (menghasilkan `TrueOrFalse.rbxlx`, isinya script saja)
- `TrueOrFalse.rbxlx` adalah artefak hasil build dan ikut ter-track di git;
  jangan commit kalau user tidak minta.

## Mulai kerja & sinkronisasi antar session

Session OpenCode tidak berbagi memori: isi file yang sudah ada di konteks
session bisa basi walau file di disk sudah berubah. Sebelum mengubah kode,
jalankan:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/git-brief.ps1
```

Script ini read-only dan mencetak branch, upstream (ahead/behind), status
ringkas, commit terakhir, dan diff stat. Artefak build (`TrueOrFalse.rbxlx`,
`Place1.rbxl`, `src/maps/*.rbxmx`, `__pycache__`) disembunyikan; pakai `-All`
bila perlu melihatnya.

Aturan:

- Jangan mengandalkan isi file dari konteks lama. Baca ulang file target dari
  disk sebelum mengedit, terutama setelah session lain commit.
- Satu session = satu task/branch. Jangan dua session mengedit file yang sama
  tanpa commit lebih dulu.
- Folder yang sama: file di disk sudah terbaru, `git pull` tidak diperlukan —
  cukup baca ulang. Worktree/clone terpisah: `git fetch` lalu merge/rebase
  branch terkait sebelum coding.
- Jika `git-brief` menampilkan `behind > 0` atau `WARNING`, selesaikan
  sinkronisasi dulu sebelum mengubah kode.
- Akhiri task dengan commit berpesan jelas agar session lain punya titik
  sinkron. Jangan commit artefak build kecuali user meminta.

## Efisiensi eksplorasi dan command

- Mulai dari pencarian spesifik pada simbol/file yang disebut user; baca hanya
  target dan caller/config langsung yang perlu untuk memahami dampak perubahan.
  Perluas pencarian hanya jika ada dependency atau perilaku yang belum jelas.
- Gabungkan pemeriksaan read-only yang independen dalam satu batch. Jangan
  mengulang grep, read, status, atau inspeksi yang sama kecuali hasil baru
  menunjukkan perlu ditindaklanjuti.
- Buat satu perubahan terkoordinasi, lalu jalankan validasi yang relevan saja:
  `rojo build` untuk validasi project/build, dan Studio untuk perilaku/runtime
  atau tampilan. Hindari mengulang dua validasi yang sudah lulus tanpa ada
  perubahan kode setelahnya.
- Untuk tes Studio, gunakan satu sesi playtest pada instance yang sudah
  terhubung; gabungkan inspeksi dan skenario uji dalam sedikit mungkin
  `execute_luau`, cek Output, lalu selalu hentikan playtest.
- Jangan menjalankan command luas atau membaca seluruh file bila pencarian
  simbol dan potongan baris terkait sudah cukup. Jangan membuat artefak build
  di repo kecuali diminta.

## Commit

- Jangan pernah commit tanpa persetujuan user.
- Setelah menyelesaikan satu unit kerja, akhiri dengan ringkasan singkat +
  usulan pesan commit, lalu tunggu user. Jangan commit sendiri.
- Saat user menyetujui: `git status` dulu, stage path eksplisit
  (`git add <file>`), jangan `git add -A` / `git add .`.
- Jangan stage/commit perubahan milik session lain atau artefak build
  (`TrueOrFalse.rbxlx`).
- Pesan: `<area>: <ringkasan imperatif>`.
- Push hanya kalau user bilang push.
- Checkpoint (sebelum refactor besar / ganti branch) boleh tanpa verifikasi;
  commit final menunggu user sudah memverifikasi hasilnya.
- Untuk rollback langkah kecil, pakai `/undo`, bukan git.

## Konvensi kode

- Luau, server authoritative: keputusan game (posisi, queue, countdown, hasil
  match, reward) hanya di `src/server`.
- Client hanya mengirim input/intent dan merender state dari server.
- Pakai `--!strict` bila file sudah memakainya; ikuti gaya file sekitarnya.
- Jangan membangun aset fisik dari kode (posisi/ukuran part hardcode). Buat
  atau ubah asetnya di place lewat Studio, beri tag/atribut, lalu kode
  mencarinya. Perubahan di Edit harus di-save/publish oleh user.
- Konfigurasi gameplay ada di `src/shared` (mis. `GameConfig`,
  `ModeConfig`, `RankedRaceConfig`), bukan hardcode di service.
- `GameConfig.DevMode = true` untuk testing (minimum pemain 1, countdown
  pendek); set `false` sebelum publish.

## Testing

- Uji perilaku di Studio user yang terhubung (lihat bagian MCP di atas).
- Skenario multiplayer: minta user memakai Test → Clients and Servers;
  jangan buka instance Studio tambahan.
- Jangan mengandalkan screenshot dari Studio baru — selalu dari instance
  yang sedang dipakai user.
