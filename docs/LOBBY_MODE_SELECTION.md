# Lobby & Mode Selection — Implementasi

Referensi: **True_or_False_Lobby_Mode_Selection_SDD_v1.0**.

Dokumen ini memetakan kebutuhan SDD ke file yang benar-benar ada di repo,
beserta catatan perilaku dan pengujian.

---

## 1. Peta kebutuhan → implementasi

| SDD | Kebutuhan | Implementasi |
|---|---|---|
| §4.1 | Area lobby, spawn, jalur, area aman | `MapBuilder.buildLobby`, rail perimeter |
| §4.2 | Platform per `ModeId` + info mode | `MapBuilder.buildModePlatforms`, papan `BillboardGui` dengan count/status |
| §4.3 | Deteksi platform server-side | `LobbyService.platformOf` + volume `ModeZone` (bukan `Touched`) |
| §5 | Mode panel & button states | `UIController.UpdateModePanel`, `UpdateQueues`, `Controllers/LobbyController` |
| §6 | Konfigurasi queue per mode | `Shared/ModeConfig.lua` (`queue`, alias flat, `PLATFORM_LAYOUT`) |
| §7.1 | Isolasi queue per mode | `LobbyService.queues[modeId]` |
| §7.2 | Satu queue per pemain | `playerMode[userId]` + validasi `HandleReady` |
| §7.3 | Validasi Ready 8 langkah | `LobbyService.HandleReady` |
| §7.4 | Unready sebelum lock | `HandleUnready` → `dropFromQueue` |
| §7.5 | Auto-Unready keluar platform | `tick()` membandingkan `platformOf` dengan queue aktif |
| §7.6 | Minimum & countdown | `evaluateQueue` |
| §7.7 | Maximum & full countdown | `evaluateQueue` (`full` flag + percepatan) |
| §7.8 | Queue lock & snapshot | `lockQueue` → `pendingDispatch` |
| §8.1 | Player state | `LobbyService.PlayerState` + transisi di `ConfirmDispatch`/`OnMatchEnd` |
| §8.2 | Queue state | `LobbyService.QueueState` |
| §8.3 | Disconnect | `HandlePlayerRemoving`, character reset di `bindPlayer` |
| §9 | Arsitektur & tanggung jawab | `Main`, `LobbyService`, `MatchService`, `MapBuilder`, client controllers |
| §10 | Remote & security | `RequestReady`, `RequestUnready`, `QueueUpdate`, `LobbyStateUpdate`, `ModePanelUpdate` |
| §11 | Match dispatch | `MatchService` dispatch loop (`TakeDispatch`, `ConfirmDispatch`, `OnMatchEnd`, `FailDispatch`) |
| §13 | Analytics | `AnalyticsService.RecordLobbyEvent` |
| §17 | Acceptance criteria | lihat checklist di bawah |

Catatan: SDD menyarankan folder modular (`ServerScriptService/Lobby/*`).
Implementasi saat ini menggabungkan queue engine dalam satu
`Services/LobbyService.lua` agar mudah diaudit dalam satu tempat; batas
tanggung jawab tetap sama (lobby tidak berisi aturan gameplay).

---

## 2. Alur server

```
Player join
  └─ LobbyService.Start: bindPlayer, playerState = LOBBY

Step on platform (server detects zone)
  └─ sendPanel(ModePanelUpdate)

RequestReady { modeId }
  ├─ validasi: terhubung, mode valid & enabled, state LOBBY,
  │            benar-benar di platform, belum di queue lain,
  │            queue tidak locked/full
  ├─ queue.players += player; playerState = READY
  └─ evaluateQueue

evaluateQueue
  ├─ count < min        → WAITING_FOR_PLAYERS, cancel timer
  ├─ count >= min       → COUNTDOWN(15s atau DevQueueCountdown)
  ├─ count >= max       → COUNTDOWN full (5s atau DevFullQueueCountdown)
  └─ turun dari max     → restart countdown normal

countdown habis
  └─ lockQueue → validasi ulang → playerState = LOCKED/DISPATCHING
       └─ pendingDispatch = { modeId, roster }

MatchService dispatch loop
  ├─ TakeDispatch → ConfirmDispatch (IN_MATCH) → RunMatch
  ├─ sukses → OnMatchEnd (COOLDOWN → WAITING, evaluasi queue lain)
  └─ gagal  → FailDispatch (kembali ke lobby, queue direset)
```

---

## 3. Bentuk payload (ringkas)

`ModePanelUpdate`:

```lua
{
    modeId, label, shortLabel, description, accent,
    onPlatform, activeMode, ready, playerState,
    queueState, readyCount, minPlayers, maxPlayers, deadline,
    button,   -- READY | UNREADY | SWITCH | STARTING | UNAVAILABLE | FULL | WAIT
    canAct, reason,
}
```

`QueueUpdate`:

```lua
{
    queues = {
        [modeId] = { state, readyCount, minPlayers, maxPlayers, deadline },
    },
    matchRunning = true/false,
}
```

`LobbyStateUpdate`:

```lua
{ state = "LOBBY" | "READY" | "LOCKED" | "DISPATCHING" | "IN_MATCH", modeId, reason }
```

Semua nilai dihitung server. Client hanya menampilkan dan mengirim intent.

---

## 4. Mengubah mode / menambah mode baru

1. Tambahkan entry di `ModeConfig.Modes` dengan `id` yang sama dengan key.
2. Isi `queue.Enabled`, `MinPlayers`, `MaxPlayers`, `QueueCountdownSeconds`,
   `FullQueueCountdownSeconds`.
3. Tambahkan posisi platform di `PLATFORM_LAYOUT`.
4. Tambahkan `ModeConfig.Order` (urutan kartu & platform).
5. Tidak perlu mengubah queue engine: pemilihan roster, lock, dan dispatch
   semuanya generic terhadap `ModeId`.

Gameplay khusus mode (recovery, podium) tetap dibaca dari entry yang sama.

---

## 5. Security checklist

- [x] Posisi platform divalidasi server (volume check), bukan `Touched` client.
- [x] `ModeId` divalidasi terhadap config; payload malformed diabaikan.
- [x] Rate limit request Ready/Unready (`LobbyActionCooldown`, 0.4s di server).
- [x] Ready hanya dari state `LOBBY`; setelah lock ditolak.
- [x] Satu entry queue per pemain (idempotent terhadap spam).
- [x] Roster divalidasi ulang sebelum lock dan sebelum match.
- [x] `readyCount`, `queueState`, `isOnPlatform` tidak pernah diterima dari client.
- [x] Dispatch failure mengembalikan pemain ke lobby.

---

## 6. Acceptance checklist

- [x] Pemain join dan wander di lobby.
- [x] Mode dipilih lewat platform fisik.
- [x] Menyentuh/berdiri di platform tidak otomatis Ready.
- [x] Ready/Unready mengikuti queue state.
- [x] Satu pemain tidak bisa berada di beberapa queue.
- [x] Queue per mode terisolasi.
- [x] Min/max ditegakkan server-side.
- [x] Countdown bisa mulai, batal, dan lock.
- [x] Keluar platform mengeluarkan pemain sebelum lock.
- [x] Roster yang dikirim ke match = roster yang dikunci.
- [x] Dispatch failure tidak membuat pemain stuck.
- [x] Semua keputusan queue penting ditentukan server.

---

## 7. Pengujian manual

Lihat `docs/TESTING.md` bagian **2. Lobby, mode & ready-up**. Gunakan
`Clients and Servers` di Studio untuk skenario multiplayer, dan Command Bar
untuk menguji payload palsu pada remote `RequestReady`/`RequestUnready`.
