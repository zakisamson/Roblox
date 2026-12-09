# Ranked Race — Implementation Notes

Implementasi prototipe dari PRD **True or False: Ranked Race v1.0**.
Ranked Race berjalan sebagai jalur gameplay terpisah dan tidak mengubah
alur Battle Ground / Casual Stage.

## Ringkasan gameplay

- Track logis 0–25, satu unit progress = satu node fisik. Dua varian map
  (`Gladiator Run`, `Neon Circuit`) memakai aturan dan panjang track yang sama.
- Jawaban benar `+1`, salah/timeout `-1` (posisi 0–20) atau `-2`
  (posisi 21–25), selalu di-clamp 0–25.
- Timer soal dikunci saat soal diterbitkan: 7/6/5/4/3 detik sesuai posisi.
- Setiap pemain punya siklus soal dan deadline server sendiri.
- `GlobalProgressPeak` hanya naik. `DestructionThreshold = max(0, peak - 7)`.
- Node melewati `Intact → Unstable → Crumbled`; tidak ada regenerasi di
  tengah match.
- Pemain yang mendarat di `Unstable` harus mendarat di `Intact` pada soal
  berikutnya. Mendarat lagi di `Unstable`/`Crumbled` = eliminasi.
- Mendarat di `Crumbled` = eliminasi langsung.
- Menang lewat **First to Finish**, **Last Player Standing**, atau
  **No Winner** bila semua tereliminasi/terputus.

## File utama

| File | Fungsi |
|---|---|
| `src/shared/RankedRaceConfig.lua` | Semua angka gameplay terpusat |
| `src/shared/RankedRaceMath.lua` | Kalkulasi murni: timer, movement, threshold, landing, match-end |
| `src/server/RankedRace/RankedRaceService.lua` | Orkestrasi match, soal, jawaban, eliminasi, winner |
| `src/server/RankedRace/MapService.lua` | Track fisik + state platform otoritatif |
| `src/server/RankedRace/QuestionService.lua` | Pemilihan soal per pemain, answer key tetap server |
| `src/server/RankedRace/EffectService.lua` | Queue effect, charge power-up, counter Global Debuff |
| `src/client/Controllers/RankedRaceController.lua` | Remote → UI, kirim intent jawaban/power-up |
| `src/client/Controllers/RankedRaceUIController.lua` | HUD race, timer, track, target picker, results |

## Integrasi lobby

`MatchService` tetap menjadi dispatch loop. Saat queue `RankedRace` terkunci,
roster diteruskan ke `RankedRaceService.RunMatch()` alih-alih match quiz biasa.
Lobby, Ready/Unready, countdown, dan pengembalian peserta tetap dimiliki
`LobbyService`.

## Power-up prototipe

Power-up belum memakai Developer Product/uang. Server memberikan charge awal:

- Self Buff: 2 charge
- Targeted Debuff: 2 charge
- Setiap 5 jawaban benar: +1 Self Buff dan +1 Targeted Debuff
- Global Debuff memakai counter bersama 3 aktivasi dan cooldown 30 detik

Semua charge, target eligibility, counter, dan cooldown divalidasi server.
Tidak ada purchase fulfillment pada scope prototipe ini.

## Konfigurasi penting

Semua di `src/shared/RankedRaceConfig.lua`:

- `TrackLength`, `SafetyGap`
- `AnswerTimers`
- `Movement`
- `Effects.GlobalDebuffCooldown`
- `Platform.WarningDuration`
- `Match.StartingDuration`, `QuestionGap`, `ResultsDuration`,
  `EliminationLobbyDelay`
- `Map.Variants` (dua layout/palet), `Map.NodeSize`

## Testing

Test rule murni tersedia sebagai ModuleScript:

```lua
require(game.ServerScriptService.Server.RankedRace.RankedRaceMathTest).Run()
```

Hasil yang sudah dijalankan di Roblox Studio (Edit → command bar) dan lulus:

- Timer Q01–Q05, Q11
- Movement M01–M09
- Threshold C01–C03, C13
- Landing/escape C07–C11, C14
- Power-up P12–P16 (termasuk cooldown reset)
- Global peak tidak turun C04

Smoke test single-player (Studio, 1 client) berhasil:

- Queue Ranked Race → match start
- Soal independen muncul dengan timer sesuai posisi
- Jawaban benar menggerakkan pemain
- `GlobalProgressPeak` naik; node menjadi `Unstable` lalu `Crumbled`
- Finish di posisi 25 memicu First to Finish dan results
- Pemain kembali ke lobby; tidak ada match kedua yang ter-start otomatis
- Skenario mundur ke node `Crumbled` memicu eliminasi dan **No Winner**
- Dua varian map dapat dibangun dan memakai node/track yang sama

## Batasan yang belum diverifikasi

- Multiplayer 2–8 client belum dijalankan otomatis dari environment ini.
  Logika Last Player Standing, target debuff, dan Global Debuff sudah
  diimplementasikan serta diuji unit pada bagian kalkulasi/counter, tetapi
  perlu playtest multiplayer nyata.
- Tidak ada paid purchase / Developer Product.
- Tidak ada rank matchmaking, MMR, season, spectator, atau reconnect.
- `WarningDuration` adalah parameter visual; aturan survival tetap berbasis
  resolusi soal, bukan timer visual semata.
