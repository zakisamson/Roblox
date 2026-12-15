# TRUE OR FALSE — Roblox MVP

Implementasi dari:

- `True_or_False_SDD_v1.1.md` — gameplay multiplayer quiz survival
  (5 ronde / 45 soal, HP, streak, sniper, ranking, reward Book).
- `True_or_False_Lobby_Mode_Selection_SDD_v1.0.md` — lobby sosial, platform
  mode fisik, queue per mode, Ready/Unready eksplisit, countdown, lock, dan
  dispatch ke match.
- `True or False: Ranked Race PRD v1.0` — race progres 0–25, soal independen,
  platform runtuh, power-up, First to Finish / Last Player Standing.
- `True or False: Ranked Race Map Design PRD v1.0` — dua map Ranked Race
  (**Straight Track** dan **Spiraling Tower**), 26 node logis 0–25, platform
  runtuh berbasis Progress ID, map dipilih acak tiap match.

Server sepenuhnya authoritative: posisi platform, isi queue, countdown,
roster, dan hasil match semuanya diputuskan server.

**File siap buka:** `TrueOrFalse.rbxlx` — buka di Roblox Studio
(File → Open from File), lalu tekan **Play**.

> **Penting:** lobby, platform mode, dan arena dibuat oleh `MapBuilder` saat
> server mulai, jadi baru muncul setelah **Play**. Namun **kedua map Ranked
> Race sudah ada sebagai Instance di Workspace** (`Workspace.RankedRaceMaps`),
> sehingga terlihat dan bisa diedit langsung di viewport/Explorer saat mode
> edit. Ini bukan file rusak.
>
> Pesan `You must publish this place to the web to access DataStore` normal
> untuk place lokal yang belum dipublish. Game tetap jalan; hanya statistik
> yang tidak tersimpan.

---

## 1. Cara menjalankan

### Single player (development)

1. Buka `TrueOrFalse.rbxlx` di Roblox Studio.
2. Tekan **Play** (F5). Dengan `GameConfig.DevMode = true` dan
   `GameConfig.DevAutoReadyMode = "RankedRace"` (default), karaktermu otomatis
   dipindah ke platform Ranked Race dan langsung masuk antrean, jadi tidak
   perlu klik READY. Setelah countdown dev selesai, race dimulai.
3. Ingin memilih mode sendiri? Set `GameConfig.DevAutoReadyMode = nil`, lalu
   jalan ke salah satu platform mode dan tekan **READY**. Dengan `DevMode =
   true` minimum tiap mode menjadi 1 pemain dan countdown dipersingkat
   (`DevQueueCountdown`), jadi match langsung berjalan.

### Multiplayer di Studio

1. Tab **Test** → **Clients and Servers**.
2. Set **Players** = 2–4 (bisa sampai 8).
3. **Start**. Setiap client punya karakter sendiri di lobby yang sama.
4. Setiap pemain harus berdiri di platform mode dan menekan READY.
   Dengan `DevAutoReadyMode` aktif, semua client otomatis antre di mode itu.
5. Match dimulai hanya untuk roster yang sudah READY, setelah countdown
   server selesai.

### Sebelum publish

- Set `GameConfig.DevMode = false` agar minimum mengikuti `ModeConfig`.
- Set `GameConfig.DevAutoReadyMode = nil` agar pemain memilih mode sendiri.
- Aktifkan **Game Settings → Security → Enable Studio Access to API Services**
  supaya DataStore berfungsi.

---

## 2. Alur lobby & mode selection

1. Pemain join dan spawn di lobby; bebas berjalan (wander).
2. Tiga platform mode tersedia: **BATTLE GROUND**, **CASUAL STAGE**,
   **RANKED RACE**. Berdiri di platform hanya **memilih** mode.
3. Papan melayang di atas platform menampilkan nama mode, `ready / max`,
   minimum pemain, status queue, dan countdown. Panel kanan hanya berisi
   tombol READY/UNREADY (plus alasan bila aksi ditolak server).
4. Pemain menekan **READY** untuk masuk queue. Berdiri di platform **tidak**
   otomatis Ready.
5. Satu pemain hanya boleh berada di satu queue. Ready di mode lain ditolak
   dengan alasan jelas ("Unready from ... first").
6. Ready/Unready masih diterima selama queue belum dikunci.
7. Saat READY, pemain tetap di queue selama berada di atas area platform,
   termasuk saat melompat/terbang. Keluar selama 0,5 detik atau kurang lalu
   kembali mempertahankan READY; keluar lebih lama otomatis mengeluarkan
   pemain sebelum lock. Pindah ke platform mode lain langsung me-reset READY.
8. Saat `ReadyCount >= MinPlayers`, countdown dimulai dari deadline server.
   Turun di bawah minimum → countdown batal.
9. Queue mencapai `MaxPlayers` → countdown dipercepat ke
   `FullQueueCountdownSeconds`.
10. Countdown selesai → server memvalidasi ulang, mengunci roster, lalu
    mengirim roster ke match.
11. Pemain yang tidak ikut match tetap di lobby dan bisa menyiapkan queue
    untuk match berikutnya. Pemain tereliminasi kembali ke lobby dan boleh
    queue lagi.
12. Setelah hasil match, semua peserta kembali ke lobby dan harus Ready lagi.

### Mode

| ModeId | Platform | Aturan | Queue default |
|---|---|---|---|
| `BattleGround` | Battle Ground | 3 HP, tanpa recovery, menang saat tersisa 1 | 8–20, 15s (full 5s) |
| `CasualStage` | Casual Stage | 3 HP, recovery, berakhir di top-3 | 2–20, 15s (full 5s) |
| `RankedRace` | Ranked Race | Race progres 0–25, soal independen, platform runtuh, power-up | 2–10, 15s (full 5s) |

Angka selain target Battle Ground adalah placeholder untuk playtesting
(SDD Lobby §6). Semua angka ada di `src/shared/ModeConfig.lua`.

### Player state

`LOBBY → READY → LOCKED → DISPATCHING → IN_MATCH`, dengan `READY → LOBBY`
(Unready / keluar platform) dan `IN_MATCH → LOBBY` (eliminasi / match selesai).
Transisi lain ditolak server.

---

## 3. Struktur source

```
src/
├── shared/                     → ReplicatedStorage.Shared
│   ├── GameConfig.lua          Match, timing, hardening lobby
│   ├── ModeConfig.lua          ModeId, queue, platform, gameplay per mode
│   ├── RankedRaceConfig.lua    Semua parameter Ranked Race
│   ├── RankedRaceMath.lua      Kalkulasi murni Ranked Race
│   ├── RoundConfig.lua         5 ronde + distribusi kesulitan
│   ├── ThemeConfig.lua         Tema arena/lobby
│   ├── Net.lua                 Pembuatan & akses RemoteEvent
│   └── Types.lua               Dokumentasi tipe Luau
│
├── maps/                       → Workspace.RankedRaceMaps.* (via Rojo)
│   ├── StraightTrack.rbxmx     Map linear, 26 node di satu sumbu
│   └── SpiralingTower.rbxmx    Map spiral vertikal + core dekoratif
│
├── server/                     → ServerScriptService.Server
│   ├── Main.server.lua         Bootstrap + remote handlers
│   ├── MapBuilder.lua          Lobby, platform mode, arena, sniper tower
│   ├── RankedRace/             Ranked Race prototype (terpisah dari match biasa)
│   │   ├── RankedRaceService.lua   Match, soal independen, movement, winner
│   │   ├── MapService.lua          Load/validate map + lifecycle platform 0–25
│   │   ├── QuestionService.lua     Pemilihan soal per pemain
│   │   └── EffectService.lua       Effect queue + counter Global Debuff
│   ├── Data/
│   │   ├── QuestionBank.lua    72 soal (server-only, berisi answer key)
│   │   └── Books.lua           Katalog reward Book
│   └── Services/
│       ├── LobbyService.lua        Platform detection + queue engine + lock
│       ├── MatchService.lua        Match lifecycle + dispatch loop
│       ├── RagdollService.lua      Reversible ragdoll support for character rigs
│       ├── QuestionService.lua     Seleksi, assignment, validasi jawaban
│       ├── PlayerStateService.lua  HP, skor, streak, status, survival time
│       ├── ScoringService.lua      Base score, multiplier, recovery
│       ├── DamageService.lua       Damage & deteksi eliminasi
│       ├── RankingService.lua      Ranking + tie-breaker
│       ├── RewardService.lua       Book reward
│       ├── DataService.lua         DataStore + retry + cache
│       └── AnalyticsService.lua    Log match + event lobby/queue
│
└── client/                    → StarterPlayer.StarterPlayerScripts
    ├── GameBootstrap.client.lua    Entry point (LocalScript)
    └── Controllers/
        ├── UIController.lua        HUD, panel lobby/mode, hasil
        ├── LobbyController.lua     Remote lobby → UI, Ready/Unready
        ├── MatchController.lua     MatchUpdate / state / results
        ├── QuestionController.lua  Soal, tombol TRUE/FALSE, feedback
        ├── RankedRaceController.lua    Remote race → UI
        ├── RankedRaceUIController.lua  HUD race, track, power-up, results
        ├── EffectsController.lua   Tracer, impact, flash damage
        └── AudioController.lua     Sound opsional
```

`ReplicatedStorage/Remotes` dibuat otomatis oleh server saat start:

| Remote | Arah | Isi |
|---|---|---|
| `RequestReady` | Client → Server | `{ modeId }` |
| `RequestUnready` | Client → Server | `{ modeId }` |
| `QueueUpdate` | Server → semua | `{ queues = { [modeId] = { state, readyCount, minPlayers, maxPlayers, deadline } }, matchRunning }` |
| `LobbyStateUpdate` | Server → client | `{ state, modeId, reason }` |
| `ModePanelUpdate` | Server → client | data panel mode + tombol + alasan penolakan |
| `SubmitAnswer` | Client → Server | `{ questionId, answer }` |
| `QuestionUpdate` | Server → 1 client | `{ questionId, statement, category, duration, deadline, round, ... }` |
| `AnswerFeedback` | Server → client | hasil, poin, skor, streak, multiplier, health |
| `PlayerStateUpdate` | Server → client | `{ health, maxHealth, score, streak, multiplier, status }` |
| `MatchUpdate` | Server → semua | state match, ronde, nomor soal, deadline |
| `EliminationEvent` | Server → semua | `{ playerUserId, name, remainingHealth, reason }` |
| `ResultsUpdate` | Server → client | rankings, rank pemain, reward, statistik |
| `SniperEvent` | Server → semua | efek visual (damage sudah diputuskan server) |
| `RankedRaceLifecycle` | Server → peserta | STARTING / RUNNING / RESULTS / EXIT |
| `RankedRaceState` | Server → peserta | posisi, status, peak, threshold, state platform |
| `RankedRaceQuestion` | Server → 1 client | soal + deadline; answer key tidak dikirim |
| `RankedRaceSubmitAnswer` | Client → Server | `{ questionId, answer }` |
| `RankedRaceFeedback` | Server → client | hasil jawaban, movement, eliminasi |
| `RankedRacePowerupState` | Server → client | charge, target list, cooldown global |
| `RankedRaceUsePowerup` | Client → Server | `{ powerupId, targetUserId, requestId }` |
| `RankedRaceResults` | Server → peserta | winner + ranking |
| `RankedRaceEvent` | Server → peserta | toast power-up / platform / eliminasi |

---

## 4. Konfigurasi cepat

| Yang ingin diubah | Lokasi |
|---|---|
| Mode, label, deskripsi, warna | `src/shared/ModeConfig.lua` |
| Min/max pemain & countdown per mode | `queue` di `ModeConfig` |
| Posisi/ukuran platform mode | `PLATFORM_LAYOUT` di `ModeConfig` |
| DevMode / minimum dev | `GameConfig.DevMode`, `DevMinPlayers` |
| Durasi tampilan judul ronde | `GameConfig.RoundIntroDuration` |
| Rate limit Ready/Unready | `GameConfig.LobbyActionCooldown` |
| Cooldown queue setelah match | `GameConfig.QueueCooldown` |
| HP, poin, recovery | `GameConfig` |
| Ranked Race (timer, movement, safety gap, power-up) | `src/shared/RankedRaceConfig.lua` |
| Daftar map Ranked Race & warna state | `RankedRaceConfig.Map.Maps` |
| Geometri map Ranked Race | `Workspace.RankedRaceMaps` di Studio, atau `src/maps/*.rbxmx` |
| Jumlah soal & timer ronde | `RoundConfig` |
| Soal | `src/server/Data/QuestionBank.lua` |
| Book reward | `src/server/Data/Books.lua`, `RewardService.lua` |
| Tema | `src/shared/ThemeConfig.lua` |

---

## 5. Keputusan MVP untuk Open Decisions

### Lobby SDD §16

| # | Keputusan |
|---|---|
| 1 | Queue per lobby server (belum cross-server) |
| 2 | Satu queue per pemain |
| 3 | Ready harus eksplisit; platform bukan tombol Ready |
| 4 | Auto-Unready saat keluar platform sebelum lock (langsung) |
| 5 | Countdown mulai saat minimum terpenuhi, batal jika turun |
| 6 | Full queue memakai countdown lebih pendek |
| 7 | Queue lock membekukan roster |
| 8 | Party matchmaking belum didukung |
| 9 | Mode nonaktif tetap tampil sebagai `UNAVAILABLE` / Coming Soon |
| 10 | Match dijalankan satu per satu per server |

### Gameplay SDD §17

| # | Keputusan |
|---|---|
| 1 | Recovery HP bisa berkali-kali (`AllowRepeatRecovery = true`) |
| 2 | Minimum pemain dari `ModeConfig`; DevMode menurunkannya |
| 3 | Distribusi kesulitan per ronde memakai bobot |
| 4 | Tidak ada mode spectate terpisah; pemain tereliminasi kembali ke lobby |
| 5 | Book diberikan ke semua peserta yang menyelesaikan match |
| 6 | Drop rate disederhanakan berdasarkan rank/skor |
| 7 | Sniper menembak bersamaan |
| 8 | Tie-break: survival time lalu nama |
| 9 | Pemain tidak bisa masuk match berjalan; menunggu berikutnya |
| 10 | Arena tanpa hazard lingkungan |
| 11 | Lobby memakai platform + Ready eksplisit |
| 12 | BG = battle royale (tanpa recovery, menang saat tersisa 1) |
| 13 | Statistik ranked terpisah |

---

## 6. Map Ranked Race

Kedua map berada di `Workspace.RankedRaceMaps` dan **sudah berupa Part/Model
nyata di file**, jadi bisa dipilih, digeser, diwarnai, atau diganti modelnya
langsung dari Studio tanpa perlu Play.

| Model | Layout | Isi |
|---|---|---|
| `StraightTrack` | Linear sepanjang sumbu Z | `Start` 18×18, `Progress_01`–`Progress_24` 14×14, `Finish` 18×18, jarak antar-platform 15 stud |
| `SpiralingTower` | Spiral naik 4 stud/node, radius 36 | 26 node spiral 14×14, core dekoratif non-collide, finish platform 22×2×22 |

Setiap platform menyediakan slot spawn yang nyaman untuk **10 pemain**
(grid 3 kolom × 4 baris, jarak 3 stud). Roster di atas 10 tetap memakai grid
cadangan yang lebih rapat bila `MaxPlayers` dinaikkan lagi.

Aturan implementasi:

- Setiap node punya `ProgressId` (IntValue) 0–25 dan nama konsisten
  `Start` / `Progress_NN` / `Finish`.
- `MapService.LoadMap()` memvalidasi bahwa ID 0–25 ada tepat satu kali,
  punya collision, dan finish adalah Progress 25. Jika gagal, match tidak
  dimulai (`MAP_INVALID` / `MAP_MISSING`).
- Setiap match memilih map secara acak lewat `MapService.LoadRandomMap()`.
  Map yang tidak dipakai dipindahkan sementara ke `ServerStorage`
  (tidak dihapus), sehingga bisa dipakai lagi match berikutnya.
- Jika `Workspace.RankedRaceMaps` belum ada (misalnya Rojo baru menyinkronkan
  script), MapService membangun layout yang sama saat runtime agar match
  tetap bisa dimulai. Model hasil generator ini tidak menggantikan map
  editable di file; begitu aset map tersinkron, map dari Workspace dipakai.
- Runtuh/Unstable selalu dihitung dari Progress ID, bukan koordinat dunia.
  Event yang sama menghasilkan perubahan yang sama di kedua map.
- `MapService.Reset()` mengembalikan seluruh platform ke `Intact`
  (posisi, ukuran, warna, collision) sebelum match baru.
- Menambah map baru: buat Model baru di `Workspace.RankedRaceMaps` dengan
  node 0–25, lalu tambahkan entri di `RankedRaceConfig.Map.Maps`.

---

## 7. Build ulang

Alur build:

**Dengan Rojo (disarankan):**

```bash
rojo build default.project.json -o TrueOrFalse.rbxlx
rojo serve
```

**Tanpa Rojo (butuh Python 3):**

```bash
python build.py
```

Keduanya menghasilkan struktur instance yang sama, termasuk map Ranked Race.
`build.py` juga menulis ulang `src/maps/StraightTrack.rbxmx` dan
`src/maps/SpiralingTower.rbxmx`.

Alur edit map:

1. Ubah geometri di Studio (`Workspace.RankedRaceMaps`) dan uji dengan Play.
2. Agar perubahan permanen di source, salin Model yang sudah diedit
   menjadi `src/maps/<Nama>.rbxmx` (klik kanan Model → Save to File), atau
   sesuaikan generator map di `build.py`, lalu build ulang.
3. Jangan mengubah `.rbxlx` langsung tanpa memperbarui source, karena build
   berikutnya akan menimpa file tersebut.

---

## 8. Batasan MVP

- Match dijalankan serial (satu match aktif per server).
- Cross-server matchmaking belum ada.
- Party matchmaking belum ada.
- Ranked Race multiplayer 2–8 client perlu playtest manual; smoke test
  single-player, validasi kedua map, dan unit test kalkulasi sudah lulus.
- Ranked Race belum memakai paid purchase / Developer Product.
- Book baru berupa data; belum ada model/koleksi 3D.
- Analitik hanya ditulis ke Output Studio dan disimpan di memori.
- Animasi sniper masih prosedural (tracer, impact, muzzle flash).
- Elit/competitive tuning perlu playtest.

---

## 9. Troubleshooting

| Gejala | Penyebab | Solusi |
|---|---|---|
| Lobby/arena kosong saat file dibuka | Dibuat saat runtime | Tekan **Play**; map Ranked Race tetap terlihat di edit mode |
| `Workspace.RankedRaceMaps` hilang | File lama / sync Rojo tanpa aset map | Jalankan `python build.py`, sync ulang `src/maps/*.rbxmx`, atau biarkan MapService membangun fallback runtime |
| Match Ranked Race gagal mulai (`MAP_INVALID`) | Node 0–25 tidak lengkap/duplikat/tanpa collision | Cek `ProgressId` dan `CanCollide` pada Model map |
| `You must publish this place...` | Place lokal / API Services mati | Normal; aktifkan API Services untuk DataStore |
| Tidak ada UI saat Play | Error module di server | Cek Output |
| Karakter jatuh ke void | Spawn belum terbangun | Cek Output `MapBuilder` |
| READY selalu ditolak | Tidak berdiri di platform yang benar | Berdiri tepat di atas pad warna mode |
| Countdown tidak mulai | `ready < minimum` atau match lain sedang berjalan | Cek status queue di panel/papan platform |

---

## 10. Checklist singkat

- [x] Lobby + platform mode fisik + papan status
- [x] Deteksi platform server-side
- [x] Ready/Unready eksplisit, satu queue per pemain
- [x] Queue terisolasi per mode
- [x] Min/max, countdown, full-queue countdown, lock, roster snapshot
- [x] Auto-Unready keluar platform / character reset
- [x] Dispatch roster + failure recovery
- [x] State machine match 10 state dengan validasi transisi
- [x] Soal individual + deadline server + anti double submit
- [x] Scoring, streak, multiplier, recovery HP
- [x] Damage, eliminasi, efek sniper
- [x] Ranking top-3 + layar hasil + Book reward
- [x] Security: tipe payload, rate limit, platform check, satu queue
- [x] Responsive HUD + kontrol sentuh
- [x] Reconnect / late join aman
- [x] Ranked Race: track 0–25, soal independen, timer per posisi
- [x] Ranked Race: Global Peak, Safety Gap, platform Unstable/Crumbled
- [x] Ranked Race: Straight Track + Spiraling Tower, acak tiap match
- [x] Ranked Race: map editable di Studio, validasi Progress ID 0–25
- [x] Ranked Race: Self Buff, Targeted Debuff, Global Debuff shared counter
- [x] Ranked Race: First to Finish, Last Player Standing, No Winner
