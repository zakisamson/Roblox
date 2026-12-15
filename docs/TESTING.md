# Testing — TRUE OR FALSE MVP

Referensi: SDD §15 (Testing Strategy). Semua uji dilakukan di Roblox Studio
setelah membuka `TrueOrFalse.rbxlx`.

---

## 1. Persiapan

| Uji | Setup |
|---|---|
| Single player | `GameConfig.DevMode = true`, tekan Play |
| Auto-masuk Ranked Race | `GameConfig.DevMode = true` + `DevAutoReadyMode = "RankedRace"` (tanpa klik READY) |
| 2 pemain | Test → Clients and Servers → Players = 2 |
| 8 pemain | Test → Clients and Servers → Players = 8 (perlu RAM cukup) |
| 20 pemain | Gunakan server live/test, bukan Studio lokal |
| DataStore | Game Settings → Security → Enable Studio Access to API Services |

Untuk mempercepat pengujian, sementara ubah di `GameConfig`:

- `DevMode = true` (minimum 1 pemain per mode, countdown 3 detik)
- `DevAutoReadyMode = "RankedRace"` untuk auto-antre tanpa klik READY
  (set `nil` saat menguji alur lobby/ready manual)
- `DevQueueCountdown = 2`, `DevFullQueueCountdown = 1`
- `ResultsDuration = 5`
- `SessionDuration = 60` (akan memotong match, berguna untuk uji end condition)

Kembalikan ke nilai SDD setelah selesai.

---

## 2. Lobby, mode & ready-up (Lobby SDD v1.0)

> Jalankan bagian ini dengan `GameConfig.DevAutoReadyMode = nil`, karena
> auto-ready memindahkan pemain ke platform Ranked Race dan langsung
> mengantrekannya.

| # | Skenario | Ekspektasi |
|---|---|---|
| 1 | Setelah match selesai | Pemain kembali ke lobby, **tidak** otomatis masuk match baru |
| 2 | Berjalan di lobby | Karakter bergerak bebas; panel kanan bisa disembunyikan lewat HIDE MENU |
| 3 | Mendekati platform | Panel menampilkan nama, deskripsi, count, min/max, status queue mode itu |
| 4 | Berdiri di platform | Mode terpilih, tetapi **tidak** otomatis Ready |
| 5 | Tekan READY | Pemain masuk queue; count naik; tombol berubah UNREADY |
| 6 | Belum cukup pemain | Status WAITING FOR PLAYERS, countdown tidak jalan |
| 7 | Mencapai minimum | Countdown mulai dari deadline server; label STARTING di platform |
| 8 | Tekan UNREADY saat countdown | Countdown batal jika turun di bawah minimum |
| 9 | Melompat/terbang di atas platform saat READY | Tetap READY selama posisi horizontal masih di area platform |
| 10 | Keluar dari area platform lalu kembali dalam ≤0,5 detik | Tetap READY |
| 11 | Keluar dari area platform lebih dari 0,5 detik saat READY | Auto-Unready sebelum lock, alasan tampil di panel |
| 12 | Melompat ke platform mode lain saat READY | READY langsung di-reset |
| 13 | Ready di mode lain saat sudah ready | Ditolak: "Unready from … first" |
| 14 | Dua pemain ready di mode berbeda | Queue terisolasi; hanya mode yang memenuhi minimum yang jalan |
| 15 | Queue penuh | Countdown dipercepat ke full-queue countdown, READY ditolak |
| 16 | Countdown selesai | Roster dikunci; hanya pemain ready dipindah ke arena |
| 17 | Tekan READY/UNREADY setelah lock | Ditolak (roster beku) |
| 18 | Player tidak ready saat match mulai | Tetap di lobby, tidak melihat HUD soal |
| 19 | Player join saat match berjalan | Spectator; bisa pilih mode, countdown menunggu match selesai |
| 20 | Tereliminasi | Kembali ke lobby, panel aktif, bisa ready untuk match berikutnya |
| 21 | Disconnect saat READY | Dikeluarkan dari queue; countdown dievaluasi ulang |
| 22 | BattleGround | Tidak ada recovery HP; berakhir saat tersisa 1 pemain |
| 23 | RankedRace | Statistik tersimpan di counter terpisah (mode lain tidak mengubahnya) |

Cek juga: jumlah "n / max" di panel dan papan nama platform bertambah saat
pemain ready, dan panel lobby otomatis tampil lagi setelah `RETURN_TO_LOBBY`.

---

## 3. Gameplay (SDD §15.2)

| # | Skenario | Ekspektasi | Cara verifikasi |
|---|---|---|---|
| 1 | Jawaban benar | Skor naik 10 (streak 1–2) | HUD skor + Output analytics |
| 2 | Jawaban salah | HP berkurang 1, animasi sniper muncul | HUD hati, tracer dari tower |
| 3 | Timeout | HP berkurang 1, feedback "TIME'S UP" | Diamkan timer habis |
| 4 | Double submit | Jawaban kedua ditolak | Klik TRUE lalu FALSE cepat; hanya satu yang memproses |
| 5 | Submit setelah deadline | Ditolak | Klik tepat saat timer 0 |
| 6 | 3 benar berturut | Multiplier 1.2x | Label STREAK berubah |
| 7 | 5 benar berturut | Multiplier 1.5x | Label STREAK |
| 8 | 10 benar berturut | Multiplier 2.0x | Label STREAK |
| 9 | 1 HP + 5 benar | HP naik ke 2 | HUD hati + pesan "HP RESTORED" |
| 10 | Recovery saat HP penuh | HP tidak melebihi 3 | HUD hati |
| 11 | HP 0 | Eliminasi, overlay, kembali ke lobby | Overlay ELIMINATED |
| 12 | Tersisa 3 pemain | Match berakhir | Layar hasil muncul |
| 13 | Timer sesi habis | Match berakhir | Set `SessionDuration` kecil |
| 14 | Skor sama | Streak tertinggi menang | Bandingkan baris ranking |
| 15 | Skor & streak sama | Survival time menentukan | Bandingkan baris ranking |

Catatan: pada match dengan ≤ 3 peserta (mode dev), aturan "≤ 3 pemain"
diabaikan agar match tidak berakhir di detik pertama. Match selesai setelah
semua ronde atau saat timer sesi habis.

---

## 4. Soal & fairness (SDD §3.4)

| Cek | Ekspektasi |
|---|---|
| Soal tiap pemain | Jumlah soal per ronde sama untuk semua yang masih hidup |
| Kesulitan | Ronde 1 hanya mudah; ronde 5 hanya sulit |
| Tidak ada pengulangan | Tidak ada `questionId` sama untuk satu pemain dalam satu match |
| Kunci jawaban rahasia | `QuestionUpdate` di client tidak memiliki field `answer` |
| Soal individual | Dua client menampilkan soal berbeda |
| Keseimbangan jawaban | Rasio benar/salah mendekati seimbang (cek Output analytics) |

Cara memeriksa payload: gunakan Command Bar client atau Developer Console →
Network tidak menampilkan argumen remote; alternatifnya tambahkan sementara
`print` di `QuestionController` saat menerima `QuestionUpdate`.

---

## 5. Multiplayer & koneksi

| Skenario | Ekspektasi |
|---|---|
| Pemain join saat match berjalan | Tetap di lobby, pesan "Match in progress", ikut match berikutnya |
| Pemain leave saat match | State dihapus, match lanjut, end condition dihitung ulang |
| Pemain respawn (reset character) | Kembali ke spawn arena jika masih hidup |
| Reconnect / join ulang | Snapshot match + state dikirim ulang |
| Semua pemain leave | Match dibatalkan, kembali ke WAITING tanpa error |

---

## 6. Security (SDD §15.4)

Gunakan Command Bar/local script untuk mengirim payload tidak sah:

```lua
local remote = game.ReplicatedStorage.Remotes.SubmitAnswer
remote:FireServer({ questionId = "SCI_001", answer = true }) -- soal bukan miliknya
remote:FireServer({ questionId = 123, answer = "yes" })     -- tipe salah
remote:FireServer(nil)                                       -- payload kosong
for i = 1, 50 do remote:FireServer({ questionId = "SCI_001", answer = true }) end
```

Ekspektasi: tidak ada perubahan skor/HP, tidak ada error server, request
dibatasi rate limit, dan hanya server yang mengubah state.

Uji juga:

- Kirim jawaban setelah tereliminasi → ditolak.
- Kirim jawaban saat state `QUESTION_EVALUATION`/`WAITING` → ditolak.
- Kirim jawaban setelah deadline → ditolak.

---

## 7. UI & responsif (SDD §10.6)

| Perangkat / ukuran | Cek |
|---|---|
| Desktop 1920×1080 | HUD tidak menumpuk, teks soal terbaca |
| Laptop 1366×768 | Tombol TRUE/FALSE masih besar |
| Tablet 1024×768 | Layout tidak terpotong |
| Ponsel landscape 740×360 | Kartu soal tidak menabrak tombol |
| Ponsel portrait 360×780 | Tombol tetap bisa disentuh, timer terlihat |

Cek juga: tombol nonaktif setelah memilih jawaban, highlight pilihan, feedback
benar/salah, damage flash merah, layar hasil bisa di-scroll untuk 20 pemain.

---

## 8. Persistence

1. Aktifkan API Services.
2. Mainkan satu match sampai selesai.
3. Tekan Stop, lalu Play lagi.
4. Cek Output: data dimuat tanpa peringatan.
5. Verifikasi statistik bertambah dengan menambahkan sementara
   `print(player, DataService.Get(player))` di server, atau cek hasil match
   pada `stats` di payload `ResultsUpdate`.

Uji kegagalan: matikan API Services → Output harus menampilkan peringatan load
gagal dan **tidak** menimpa data dengan default (save dinonaktifkan sesi itu).

---

## 9. Regresi setelah mengubah config

Saat mengubah angka di `GameConfig`/`RoundConfig`, ulangi minimal:

- [ ] Match bisa start dan selesai tanpa error di Output.
- [ ] Total soal per pemain = jumlah `RoundConfig.questions` (jika tidak tereliminasi).
- [ ] Durasi match tidak melebihi `SessionDuration` + waktu transisi.
- [ ] Multiplier dan recovery sesuai tabel.
- [ ] Ranking konsisten dengan aturan §6.1.
