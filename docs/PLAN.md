# PELAN PROJEK — Gold Scalper Toolkit (Beta)

> Dokumen kerja. Rujuk `SPEC.md` untuk peraturan penuh, `CLAUDE.md` untuk peraturan kod.
> Status: **Fasa 1 — kod ditulis** (branch `claude/fasa1`), tunggu compile & uji di laptop. Panduan: [`fasa1-uji.md`](fasa1-uji.md).

---

## Gambaran besar: dari kosong ke AUTO

```
Fasa 0  Persediaan        → laptop, repo, data broker, jawab soalan terbuka
Fasa 1  Asas              → Risk, Gatekeeper, TradeManager, Panel, Journal (trade MANUAL sahaja)
Fasa 2  Mata              → GoldMapper indicator + NewsFilter
Fasa 3  Setup             → SetupSweep + SetupORB + BACKTEST §8
Fasa 4  Automasi          → alert phone, laporan jurnal mingguan
──────────────────────────────────────────────────────────────
Naik pangkat ke AUTO      → Tester lulus → Demo 4–8 minggu → Live SEMI → Live AUTO lot minimum
```

Peraturan emas: **satu fasa satu masa**. Fasa seterusnya tak mula selagi fasa sekarang belum compile bersih (0 error, 0 warning) dan diuji.

---

## FASA 0 — Persediaan (sebelum tulis kod)

### 0.1 Tugas pemilik (bila laptop on)
| # | Tugas | Kenapa |
|---|---|---|
| 1 | ~~Buat repo GitHub~~ ✅ `Rdzn00/Gold-Scalper-EA` | Simpan source + sejarah perubahan |
| 2 | Hidupkan Remote Control (app desktop Claude → Settings → Claude Code → Remote Control), kongsi folder projek | Claude boleh compile & baca log sendiri |
| 3 | Pastikan MT5 (Wine) jalan & login **akaun demo cent** | Ujian Fasa 1 |
| 4 | Download sejarah XAUUSD.m M5 + tick seberapa jauh boleh (sasaran 2022→) | Backtest Fasa 3 |
| 5 | Pasang app MT5 di phone, ambil **MetaQuotes ID**, masukkan dalam MT5 laptop (Tools → Options → Notifications) | `SendNotification` ke phone |

### 0.2 Data broker yang Claude akan semak sendiri (melalui skrip kecil)

> ✅ **Keputusan (JustMarkets-Demo6, 2026-12-16)** — penuh dalam [`broker_info.txt`](broker_info.txt):
> - GMT offset **+2** (Disember). Musim panas berkemungkinan +3 → soalan #1 (DST) masih terbuka.
> - `XAUUSD.m`: **2 digit, point = 0.01**. 35 point = $0.35. Spread biasa 26 point.
> - 0.01 lot = **$1 per $1 gerak harga**. Lot min/step 0.01. Stops level 0. Filling **FOK sahaja** (set dalam CTrade).
> - Pasaran tutup **00:00–01:00 masa server** setiap hari. Swap mahal (−71/−84) → elak tahan semalaman.
> - Sejarah M5 dalam terminal hanya dari 2026-11-09; server ada dari 2011 → perlu muat turun sebelum backtest.
> - Baki $100 → lot 0.00 untuk risiko 1% dengan SL $5 → semua trade di-skip. **Diputuskan: demo baru Standard, baki $2,000.**
>
> Skrip: `MQL5/Scripts/GoldScalper/GS_BrokerInfo.mq5` (baca sahaja, tiada order). Cara jalankan: [`docs/fasa0-panduan.md`](fasa0-panduan.md).

- Path sebenar folder MT5 (`~/.mt5/drive_c/Program Files/...`).
- Spesifikasi simbol `XAUUSD.m`: digits, point, contract size, tick value/size, lot min/max/step, stops level, freeze level, mata wang akaun.
- **GMT offset server** broker sekarang (banding masa server vs UTC).
- Spread biasa ikut sesi (Asia/London/NY).

### 0.3 Soalan terbuka — PERLU jawapan pemilik

> ✅ **Status: 14/14 dijawab (2026-12-16).** Pemilik: "1 ya, 6 baki je, 8 amaran je, lain setuju". #5 dijawab oleh data broker. Semua keputusan dimasukkan ke `SPEC.md`.
>
> Ringkasan: 1 AutoDST ya · 2 kill zone kekal GMT · 3 hari = 00:00 server · 4 SL dalam harga · 6 **baki awal hari sahaja (tanpa floating)** · 7 BE bukan rugi · 8 **butang manual: amaran sahaja walaupun kunci** · 9 manual dikira · 10 partial = 1 trade · 11 FVG terdekat BOS · 12 OPPOSITE_LIQ terdekat RR ≥ MinRR · 13 tiada setup semula · 14 SEMI = limit.
Ikut CLAUDE.md: "jangan reka peraturan sendiri". Ini perkara yang SPEC tak jelas.
Cadangan Claude ditanda **(cadangan)** — pemilik boleh setuju atau ubah.

**Masa & sesi**
1. **DST (waktu musim panas):** kebanyakan broker tukar GMT+2 ↔ GMT+3. `BrokerGMTOffset` tetap akan silap separuh tahun, dan backtest 2022→ akan merentas banyak tukaran.
   (cadangan) Tambah input `AutoDST` (ikut jadual DST US/EU) selain offset manual.
2. **Kill zone ikut DST juga?** London/NY buka sejam lebih awal dalam GMT masa summer.
   (cadangan) Kill zone kekal dalam GMT seperti SPEC dulu; uji versi "ikut DST" dalam Fasa 3 sebagai perbandingan.
3. **"Hari" bermula bila?** (untuk reset kiraan trade/rugi harian & PDH/PDL)
   (cadangan) 00:00 masa server.

**Unit & ukuran**
4. **"Pip" emas** untuk `MaxSL_Pips`: 1 pip = 0.10 atau 0.01? (cadangan) Guna input dalam **harga** ($), contoh `MaxSL_Price = 8.0`, elak kekeliruan.
5. ~~**Spread 35 point** — bergantung digits broker.~~ ✅ **Dijawab oleh data:** `XAUUSD.m` 2 digit → 35 point = $0.35.

**Gatekeeper**
6. **Had rugi harian 3%** dikira dari baki awal hari, atau equity semasa (termasuk floating)? (cadangan) Baki awal hari + floating.
7. **Trade breakeven (BE)** dikira kalah untuk "2 rugi berturut"? (cadangan) Tak — hanya P/L < 0 selepas komisen.
8. **Butang manual bila Gatekeeper KUNCI** (contoh dah rugi 3%): sekat terus, atau amaran sahaja? (cadangan) **Sekat** untuk kunci harian; amaran sahaja untuk luar kill zone / spread.
9. Trade manual dikira dalam "maks 3 trade sehari"? (cadangan) Ya.
10. Partial close = 1 trade atau 2 dalam kiraan & jurnal? (cadangan) 1 trade.

**Setup Sweep**
11. Jika ada lebih dari satu FVG dalam leg displacement — guna yang mana? (cadangan) Yang terakhir (paling dekat BOS).
12. `OPPOSITE_LIQ` bila paras yang di-sweep ialah PDH/PDL — sasaran = PDL/PDH atau Asia sisi bertentangan? (cadangan) Paras bertentangan yang terdekat dengan RR ≥ MinRR.
13. Limit order tak kena dalam `EntryExpiryBars` tapi kill zone masih buka — setup baru boleh terbentuk di paras sama? SPEC kata "satu setup per paras per hari" → (cadangan) Tak boleh.

**Mod SEMI**
14. Butang "AMBIL TRADE" letak limit order di paras FVG, atau market order? (cadangan) Limit, sama macam AUTO.

### 0.4 Selesai Fasa 0 bila
- [x] Repo wujud (`Rdzn00/Gold-Scalper-EA`) & Claude boleh push
- [x] `deploy.sh` + `compile.sh` jalan di laptop pemilik → CLEAN ✓ (Remote Control: pilihan, belum disambung)
- [x] Akaun demo $2,000 → kiraan lot disahkan (risiko 1% = $20, SL $5 → lot 0.04)
- [x] Sejarah M5 dimuat turun · notifikasi phone diuji
- [x] Spesifikasi simbol & GMT offset direkod dalam `docs/broker_info.txt` (output GS_BrokerInfo, 2026-12-16)
- [x] Soalan 0.3 dijawab & SPEC.md dikemas kini

---

## FASA 1 — Asas (trade manual dengan disiplin)

Matlamat: EA boleh dipasang di chart, tunjuk panel, butang BUY/SELL manual dengan lot & SL auto, dan Gatekeeper halang trade bila tak patut. **Belum ada setup automatik.**

### Urutan kerja (setiap langkah = 1 commit kecil)
| # | Item | Isi | Cara uji |
|---|---|---|---|
| 1.1 ✅ | `scripts/compile.sh` | Compile semua `.mq5`, cetak ringkasan error/warning dari log | Compile fail kosong → "0 error, 0 warning" |
| 1.2 ✅ | `scripts/deploy.sh` | Salin source repo → folder MQL5 | Fail muncul dalam Navigator MT5 |
| 1.3 ✅ | `Sessions.mqh` | GMT↔server, kill zone, range Asia, "hari" | Skrip ujian cetak masa untuk beberapa tarikh (termasuk tarikh DST) |
| 1.4 ✅ | `Risk.mqh` | Kira lot ikut tick value/size/step, bundar ke bawah, had keras 2%, `MaxLot`, skip jika < lot min | Skrip ujian: bandingkan dengan kiraan tangan untuk 5 kes (SL kecil, besar, baki kecil, dll.) |
| 1.5 📝 | `Journal.mqh` | CSV setiap trade: masa, arah, entry, SL, TP, lot, R, hasil, setup, status Gatekeeper, sesi | Buka trade demo → semak baris CSV |
| 1.6 📝 | `Gatekeeper.mqh` | Maks trade, rugi berturut, had rugi harian, sasaran harian, spread, kill zone. Kunci simpan dalam `GlobalVariable` | Paksa keadaan (ubah input kecil) → pastikan kunci; restart MT5 → kunci kekal |
| 1.7 📝 | `TradeManager.mqh` | BE di 1R, partial 50% di TP1, trailing ATR. Semua boleh OFF | Strategy Tester visual + demo |
| 1.8 📝 | `Panel.mqh` | Susun atur ikut mockup: Trade Manager → Gatekeeper → Hari ini. Checklist ✓/✕, "BOLEH MASUK / JANGAN MASUK", butang BUY/SELL | Tengok di chart demo |
| 1.9 📝 | `GoldScalperEA.mq5` | EA nipis gabung semua; `Mode` default `ALERT_ONLY`; tiada SL = tiada order | Compile bersih + uji end-to-end di demo |

> 📝 = kod ditulis, belum compile di MetaEditor. Skrip `GS_SelfTest.mq5` uji 1.3 & 1.4.

### Selesai Fasa 1 bila
- [x] Compile 0 error, 0 warning (laptop, 2026-12-16)
- [ ] 10+ trade manual di demo: lot tepat, SL sentiasa ada, jurnal lengkap
- [ ] Gatekeeper terbukti kunci (rugi berturut & rugi harian) dan kekal selepas restart
- [x] Panduan uji dalam BM ditulis dalam `docs/fasa1-uji.md`

---

## FASA 2 — Mata

| Item | Isi |
|---|---|
| `Levels.mqh` | PDH/PDL, Asia H/L, swing fractal, ATR(14) |
| `GoldMapper.mq5` | Indicator: lukis paras, kotak Asia, swing, kill zone. **Tiada trade.** |
| `NewsFilter.mqh` | Live: `CalendarValueHistory` (US, impak tinggi). Tester: `news.csv` |
| Skrip jana `news.csv` | + panduan BM cara isi/kemas kini |

Selesai bila: indicator betul di chart (banding mata kasar dengan paras sebenar), Gatekeeper sekat 30 min sebelum/selepas berita di demo & tester.

---

## FASA 3 — Setup + Backtest (fasa paling penting)

### Langkah (pelan dipersetujui 2026-12-16)
| # | Siapa | Apa | Status |
|---|---|---|---|
| 3.1 | Claude | `SetupSweep.mqh` (SPEC §5A disemak) + `SetupDraw.mqh` + alert ditapis Gatekeeper + jurnal `SETUP` | ✅ compile CLEAN; tester laju; peraturan sweep dilonggarkan (3 bar) |
| 3.2 | Pemilik + Claude | Tester visual: semak 20–30 setup satu-satu, betulkan bug | ⬜ |
| 3.3 | Claude | `SetupORB.mqh` (§5B, default OFF) + mod SEMI (butang AMBIL TRADE) + AUTO (tester/demo) | ⬜ |
| 3.4 | Claude | `scripts/bt_report.py` (kira kriteria §8 dari jurnal tester) + panduan backtest BM | ⬜ |
| 3.5 | Pemilik jalan, Claude analisis | IS → pilih tetapan → OOS sekali → `docs/backtest-results.md` | ⬜ |
| 3.6 | Pemilik | Jika lulus: forward test demo 1 bulan (AUTO) | ⬜ |

### 3.2 Backtest (§8)
1. Data: real ticks, 2022 → sekarang. Bahagi **70% in-sample / 30% out-of-sample** (tarikh potong direkod).
2. Optimasi **hanya** in-sample, julat kecil (contoh `SweepMinATR` 0.3/0.6/1.0). Elak optimasi berlebihan.
3. Jalankan tetapan terpilih SEKALI di out-of-sample. Tak boleh ubah lepas tengok keputusan OOS.
4. Perbandingan wajib:
   - Sweep: TrendFilter OFF vs ON
   - Sweep vs ORB
   - Kill zone sahaja vs semua sesi
5. Kriteria LULUS (OOS): ≥100 trade · PF ≥1.3 · expectancy > 0 selepas spread · max DD ≤20% · buang 3 trade terbesar → masih positif.
6. Tulis `docs/backtest-results.md` dalam BM. Setup gagal → kekal OFF.

> Realiti: kemungkinan setup GAGAL memang ada. Itu keputusan yang berguna — ia jimat duit. Kalau gagal, kita bincang ubah suai berdasarkan data, bukan tambah penapis sampai "nampak cantik".

---

## FASA 4 — Automasi & Laporan
- Alert phone hanya bila Gatekeeper = BOLEH MASUK.
- Skrip Python baca jurnal CSV → laporan mingguan: win rate, purata RR, % ikut peraturan, untung ikut sesi/jam, setup mana menyumbang.

---

## Naik pangkat ke AUTO (selepas Fasa 3 lulus)
| Peringkat | Syarat untuk naik |
|---|---|
| 1. Tester AUTO | Lulus §8 |
| 2. Demo AUTO, 4–8 minggu | Keputusan hampir sama dengan backtest; tiada bug (lot, SL, order berganda, reconnect) |
| 3. Live cent SEMI | Pemilik klik setiap trade; 20+ trade ikut peraturan |
| 4. Live cent AUTO, lot minimum | Keputusan konsisten; naik lot sedikit-sedikit |

Turun pangkat serta-merta jika: drawdown live > drawdown backtest terburuk, atau bug ditemui.

---

## Perkara yang DILARANG (sepanjang projek)
- Martingale, grid, averaging down, recovery lot.
- Order tanpa SL.
- Tukar default `Mode` dari `ALERT_ONLY`.
- Risiko > 2% (had keras dalam kod).
- Uji di akaun live.
- DLL.

---

## Log keputusan
| Tarikh | Keputusan |
|---|---|
| 2026-12-13 | Compile melalui Remote Control laptop pemilik (pilihan 2). Mula bila laptop on. |
| 2026-12-13 | Repo GitHub `Rdzn00/Gold-Scalper-EA` disediakan: struktur folder cermin MQL5, README, SPEC, PLAN. |
| 2026-12-13 | `deploy.sh`, `compile.sh` (diuji dengan MT5 palsu) dan skrip `GS_BrokerInfo` siap. Belum compile dengan MetaEditor sebenar. |
| 2026-12-16 | Broker: JustMarkets, simbol `XAUUSD.m` (ganti `XAUUSD.vxc`). Akaun demo Standard $100 — terlalu kecil untuk risiko 2% dengan SL emas biasa; pemilik pilih: demo cent / naikkan baki demo. |
| 2026-12-16 | **Keputusan:** akaun ujian = demo Standard USD baru, baki $2,000 (risiko 1% = $20 → SL $5–8 muat lot 0.02–0.04). |
| 2026-12-16 | Fasa 0 teknikal siap: compile CLEAN di laptop (Raye Linux + Wine), lot 0.04 disahkan pada baki $2,000, sejarah M5 & notifikasi phone OK. Tinggal soalan §0.3. |
| 2026-12-16 | 14/14 soalan dijawab → SPEC dikemas kini. **Fasa 0 SIAP.** Nota: #8 (butang manual tak disekat semasa kunci) dipilih pemilik walaupun melemahkan perlindungan trade emosi; jurnal akan rekod trade yang diambil walaupun ada amaran. |
| 2026-12-16 | Fasa 1: semua modul + EA v1.00 + `GS_SelfTest` ditulis di `claude/fasa1`. Mod default kekal ALERT_ONLY; butang manual hantar order dengan SL wajib + had keras 2%/MaxLot. |
| 2026-12-16 | Fasa 1 compile CLEAN di laptop; `GS_SelfTest` 31 PASS, 0 FAIL (lot, DST, offset, kill zone). |
| 2026-12-16 | Ujian awal Fasa 1 lulus: panel & lot betul di demo (SELL 0.02, SL/TP ada); tester visual (input TEST tester-only) — BE/partial/trail berfungsi menurut pemilik. Pembetulan: harga dikira semula selepas pengesahan, MessageBox & klik butang tak jalan di tester (guna input TEST), teks "Label" kosong, Max consecutive losses 0 = OFF. |
| 2026-12-16 | Log tester disemak: trailing ubah SL setiap tick → tambah step trailing (default 50 pt). Peratus risiko kini peratus sebenar lot. **Keputusan pemilik:** SL terlalu dekat = tolak setup (SKIP), had = max(0.5×ATR, 3×spread), kedua-dua jadi input untuk dilaras dalam backtest Fasa 3. SelfTest kini 35 semakan. |
| 2026-12-16 | Selepas pembetulan (trail step, risiko sebenar, had SL minimum): compile CLEAN, `GS_SelfTest` 35 PASS, 0 FAIL. |
| 2026-12-16 | Panel v2 (PANEL_V2.md dari pemilik): panel ditulis semula guna CCanvas di branch `claude/panel-v2` — 3 keadaan STANDBY / CLEARED TO TRADE / LOCKED, butang risiko 0.5/1/2% (had keras 2% kekal), DebugForceState + screenshot automatik. **Perubahan peraturan:** semasa LOCKED klik BUY/SELL diabaikan (dulu Fasa 0 #8: amaran sahaja). Logik Gatekeeper/Risk/TradeManager tak berubah. Menunggu compile di laptop. |
| 2026-12-16 | Panel v2 terlalu kecil di laptop (chart ±575 px). Pemilik setuju **panel v3** (mock-up artboard "EA panel v3"): 760 × 460, dua lajur, teks 13–26 px. Kod `Panel.mqh` ditukar; logik EA tak berubah. |
| 2026-12-16 | v3 terlalu besar. Pemilik pilih **panel v4** (mock-up "EA panel v4"): kad kompak ±296 × 320 + tab anak panah yang buka laci NEW ORDER. Kod ditukar; logik EA tak berubah. |
| 2026-12-16 | Panel v4 compile CLEAN di laptop; pemilik puas hati dengan rupa dan laci order. |
| 2026-12-17 | Ujian 3.1 (Nov–Dis 2026): 37 sweep → 21 reclaim → **0 signal** (12 batal "tutup balik", 8 tiada disp+BOS). Diubah: batal hanya bila tutup melepasi hujung sweep; `DispBodyATR` 1.0 → 0.7. Tester dipercepat (panel/timer). **Nota OOS:** Nov–Dis 2026 ialah out-of-sample — hanya kiraan funnel dilihat (tiada P/L). Mulai sekarang ujian pembangunan guna data **2025** sahaja. |
| 2026-12-17 | IS 18 bulan (Jan 2025–Jun 2026), Setup A penuh: 556 sweep → 281 reclaim → 43 disp+BOS → **11 signal** (LIMIT_FVG) / 8 (MARKET_BOS). Terlalu jarang untuk diuji atau diguna. Keputusan: entry asas **MARKET_RECLAIM** jadi default (ukur edge corak asas dulu, tambah penapis hanya jika IS buktikan), had SL ikut ATR (4×) bukan $8, funnel tunjuk net R / PF anggaran. |
| 2026-12-17 | **Setup A (corak asas) GAGAL saringan IS:** 183 trade / 18 bulan, selepas spread R/trade ≈ 0 untuk RR 1–3 (PF 0.96–1.03); pecahan sesi/paras cuma noise (±0.1R). Setup A kekal OFF untuk trading. Seterusnya: Setup B (ORB) dengan alat diagnostik sama (`RScore.mqh`). |
| 2026-12-18 | Saringan IS akhir (bar data, selepas spread, peraturan keputusan ditetapkan **sebelum** keputusan dilihat: ≥150 trade, PF ≥1.2, ≥0.1R/trade). Setup A tanpa had SL (T6b, sweep 0.3): 274 tr, terbaik RR3 +0.10R, PF 1.15. Sweep 0.6 (T8): 180 tr, −0.16R RR2, PF 0.77. Sweep 1.0 (T9): 99 tr, −0.14R RR2. Setup B ORB 13:30 GMT (T7): 375 tr, terbaik RR2.5 +0.10R, PF 1.15 (RR2 +0.05R). **Tiada yang lulus.** Sweep lebih dalam = lebih teruk → tiada edge pada Setup A. **Keputusan: Setup A ditutup.** ORB juga tak lulus (PF 1.15 < 1.2, +0.10R ≈ 1.2 SE, dan RR2.5 dipilih dari 5 pilihan). Pecahan Short +0.12R / Long −0.02R tidak diguna (data-mining). Langkah seterusnya menunggu keputusan pemilik. |
| 2026-12-18 | **Pemilik setuju pusingan akhir ORB.** Pembetulan: masa ORB kini ikut waktu tempatan + DST (NY / London); dulu 13:30 GMT tetap = 08:30 New York (waktu berita) semasa musim sejuk. **Pra-daftar (sebelum keputusan dilihat):** 4 variasi sahaja — B1 NY 09:30 15 min, B2 NY 09:30 30 min, B3 London 08:00 15 min, B4 London 08:00 30 min; window 90 min, SL 1.0×ATR, IS Jan 2025–Jun 2026, bar data. Peraturan lulus sama (≥150 tr, PF ≥1.2, ≥0.1R/tr selepas spread, pada RR 1–3). Lulus → backtest sebenar (real ticks) → OOS sekali. Tiada yang lulus → tiada setup mekanikal; EA jadi alat disiplin sementara dan cari idea strategi baru. Tiada variasi tambahan selepas keputusan dilihat. |
| 2026-12-18 | **Keputusan pusingan akhir ORB (pra-daftar):** B1 NY 09:30/15 min 371 tr, terbaik +0.02R (PF 1.03); B2 NY/30 min 341 tr, negatif semua RR (PF ≤0.95); B3 London 08:00/15 min 366 tr, −0.08 hingga −0.23R; B4 London/30 min 351 tr, −0.05 hingga −0.22R. **Tiada yang lulus → Fasa 3: tiada setup mekanikal yang layak.** Setup A & B kekal OFF. Pemerhatian (BUKAN keputusan, perlu ujian berasingan): ORB 13:30 GMT tetap (+0.10R) lebih baik dari NY 09:30 sebenar (+0.02R) → mungkin hari musim sejuk julat 08:30 NY (berita US) yang menyumbang; London breakout rugi konsisten. Kedua-duanya dilihat selepas data — tak boleh disahkan dengan IS yang sama. |
| 2026-12-18 | Pemilik setuju: data Dukascopy + 3.3. **Data:** `scripts/duka_fetch.py` (M1 2015–2024, masa server, spread sebenar, boleh sambung) + skrip `GS_ImportDuka` → custom symbol `XAUUSD.duk`. Peraturan: 2015–2022 pembangunan, 2023–2024 ujian kedua sekali, kemudian XAUUSD.m IS→OOS. **3.3:** SEMI = butang TAKE SETUP dalam laci (sah 10 min, satu klik satu cubaan); AUTO = order sendiri, **hanya tester atau akaun DEMO** (dulu: tolak REAL sahaja). Order setup perlu Gatekeeper OK, SL setup, slip ≤0.3×SL, satu posisi pada satu masa; LIMIT_FVG kekal alert. Setup kekal OFF. Menunggu compile. |
| 2026-12-18 | 3.3 compile CLEAN. **Ujian AUTO tester lulus (mekanik):** XAUUSD.m Jan–Mac 2025, Setup B NY 09:30 → 61 signal, 36 order (semua ada SL, lot 0.03–0.07 ≈ risiko 1%), 25 ditolak Gatekeeper (kebanyakan berita USD 10:00 NY). Nota: skor RScore kira semua signal; order sebenar langkau hari berita + guna BE/partial/trail — jadi P/L tester ≠ skor saringan. SEMI belum diuji (perlu chart demo semasa sesi NY). |
| 2026-12-19 | Data Dukascopy siap: M1 2015–2024, ±354k bar setahun, spread tetap 35 points. **Pra-daftar pusingan D (dipersetujui pemilik, sebelum sebarang keputusan):** XAUUSD.duk, 2015.01.01–2022.12.31, 1 minute OHLC, mod ALERT_ONLY (saringan RScore). D1 ORB New York 08:30/15 min; D2 ORB New York 09:30/15 min; D3 ORB GMT 13:30/15 min; D4 Setup A RECLAIM (sweep 0.3, disp 0.7, tiada had SL, trend off). ORB: window 90, SL 1.0×ATR. **Lulus:** ≥300 trade, PF ≥1.2 dan ≥0.1R/trade selepas spread, pada mana-mana RR 1–3. Lulus → 2023–2024 sekali → XAUUSD.m IS→OOS → forward demo. Tiada yang lulus → keempat-empat ditutup; idea baru yang berbeza. Tiada variasi tambahan selepas keputusan dilihat. |
| 2026-12-19 | **Keputusan pusingan D (XAUUSD.duk 2015–2022, pra-daftar):** D1 ORB NY 08:30: 1973 tr, −0.29 hingga −0.32R/tr (PF 0.52–0.70). D2 ORB NY 09:30: 1968 tr, −0.18 hingga −0.23R. D3 ORB 13:30 GMT: 1975 tr, −0.20 hingga −0.27R. D4 Setup A: 1900 tr, −0.26 hingga −0.30R. **Semua gagal → keempat-empat ditutup.** Sebelum spread (bar data, RR2) pun hampir sifar: D1 −0.05R, D2 +0.05R, D3 +0.03R, D4 +0.03R (SE ±0.03R) → tiada edge, bukan sekadar kos. Pengajaran: SL ±1×ATR M5 ($1–2 pada 2015–2019) menjadikan spread $0.35 = 0.25R+ setiap trade; strategi seterusnya perlu SL yang jauh lebih besar berbanding spread. |
| 2026-12-19 | **Pemilik setuju beralih dari scalping M5 ke intraday M15/H1.** Setup C (trend pullback H1, SPEC §5C) ditulis; RScore kini ikut trade sehingga 48 jam (576 bar M5) untuk Setup C dan pecahkan RR2 ikut tahun. **Pra-daftar pusingan E (sebelum keputusan):** XAUUSD.duk 2015.01.01–2022.12.31, ALERT_ONLY. E1 trend H4 + pullback H1 EMA20; E2 trend D1 + EMA20; E3 trend H4 + EMA50; E4 trend D1 + EMA50. Lain-lain tetap: EMA trend 50, slope 3, lookback 5, swing 5, buffer 0.2, SL 0.5–3.0×ATR(H1). **Lulus:** ≥300 trade, PF ≥1.2 dan ≥0.1R/trade selepas spread pada mana-mana RR 1–3, **dan** RR2 positif dalam ≥5 daripada 8 tahun. Lulus → 2023–2024 sekali → XAUUSD.m IS→OOS → forward demo. Tiada yang lulus → Setup C ditutup. Tiada variasi tambahan selepas keputusan dilihat. |
| 2026-12-22 | **Keputusan pusingan E (Setup C, XAUUSD.duk 2015–2022, pra-daftar):** E1 H4/EMA20 1219 tr, terbaik −0.09R/tr (PF 0.87), RR2 positif 1/8 tahun; E2 D1/EMA20 1087 tr, −0.08R, 2/8; E3 H4/EMA50 797 tr, −0.07R, 3/8; E4 D1/EMA50 717 tr, −0.04R (PF 0.94), 3/8. Sebelum spread pun ≈0 (−0.00 hingga +0.04R). **Semua gagal → Setup C ditutup.** Jumlah setakat ini: 4 keluarga setup, ±25 tetapan, semuanya ≈0 sebelum kos. |
| 2026-12-22 | Pemilik pilih **A2: SMC order block retest** (bukan A trend-following). Setup D ditulis (SPEC §5D). **Pra-daftar pusingan F (sebelum keputusan):** XAUUSD.duk 2015.01.01–2022.12.31, ALERT_ONLY. F1 pivot 5, BOS+CHoCH; F2 pivot 20, BOS+CHoCH; F3 pivot 50, BOS+CHoCH; F4 pivot 20, CHoCH sahaja. Tetap: retest 48 bar H1, buffer 0.2, SL 0.5–3.0×ATR(H1). **Lulus:** ≥300 trade, PF ≥1.2 dan ≥0.1R/trade selepas spread pada mana-mana RR 1–3, dan RR2 positif ≥5/8 tahun. Lulus → 2023–2024 sekali → XAUUSD.m IS→OOS → forward demo. **Peraturan berhenti (dipersetujui):** jika tiada yang lulus, pencarian strategi mekanikal dihentikan; EA diteruskan sebagai alat disiplin untuk trade manual (pilihan B). Tiada variasi tambahan selepas keputusan dilihat. |
| 2026-12-22 | **Keputusan pusingan F (Setup D SMC OB, XAUUSD.duk 2015–2022, pra-daftar):** F1 pivot 5: 1247 tr, −0.14 hingga −0.16R/tr (PF 0.75–0.81), sebelum spread −0.05R, RR2 positif 0/8 tahun; F2 pivot 20: 233 tr, −0.07 hingga −0.21R, 1/8; F3 pivot 50: 36 tr; F4 CHoCH sahaja: 123 tr, −0.19 hingga −0.25R, 2/8. **Tiada yang lulus → Setup D ditutup. Peraturan berhenti dilaksanakan: pencarian strategi mekanikal Fasa 3 TAMAT.** Ringkasan: 5 keluarga setup (sweep, ORB, pullback, SMC OB, + variasi), ±30 tetapan, 10 tahun data — semuanya ≈0 atau negatif sebelum kos. Semua setup kekal OFF; mod default kekal ALERT_ONLY. EA diteruskan sebagai alat disiplin untuk trade manual (pilihan B). |
| 2026-12-22 | `claude/fasa3` (termasuk fasa2) di-merge ke main atas permintaan pemilik. **Fasa 4 dimulakan:** `scripts/journal_report.py` (laporan mingguan: keputusan, disiplin, pecahan sesi/jam/hari/arah/sumber, senarai trade; Markdown ke `MQL5/Files/GoldScalper/reports/`) + `test_journal_report.py` (17 PASS), `docs/fasa4-uji.md`, `docs/backtest-results.md`. Menunggu uji dengan jurnal sebenar. |
| 2026-12-22 | Pemilik minta semak **FvgGold-EA** (github.com/foeed/FvgGold-EA, MIT): FVG M15 + skor + OB + kill zone + EMA H1, SL $4.50 tetap, TP 1.5R, 0.01 lot. Tuntutan README (+$4,874 / 64 trade pada 0.01 lot) mustahil dengan kod itu (maks +$432 walau semua menang). Disalin tanpa ubah ke `Experts/GoldScalper/ThirdParty/` (tester sahaja). **Jangkaan direkod sebelum ujian** (`docs/fvggold-test.md`): G1 0.01 lot Jan–Jul 2026 ≈ +$40; G2 1.0 lot ≈ +$4–5k jika README guna 1 lot; G3 XAUUSD.duk 2015–2022 lulus hanya jika ≥300 trade dan PF ≥1.2. |
| 2026-12-22 | Ujian FvgGold-EA: pemilik jalankan di tester, EA kelihatan tidak berfungsi dengan betul ("macam rosak"); tiada angka direkod. Atas permintaan pemilik, salinan pihak ketiga dibuang dari repo. Kesimpulan kekal: tuntutan README tidak konsisten dengan kodnya; tidak digunakan. |
| 2026-12-22 | Pemilik minta EA baru (idea Claude, untung, peta visual, auto). Claude cadang Trend Rider (H4/D1) dengan bukti akademik; pemilik lebih suka scalping M1/M5. **Dipersetujui:** saring satu idea scalping dulu — Setup E mean reversion Asia (SPEC §5E); lulus → bina EA scalping penuh; gagal → Trend Rider. **Pra-daftar pusingan H (sebelum keputusan):** XAUUSD.duk 2015.01.01–2022.12.31, ALERT_ONLY, spread data 35 pts. H1 tetingkap 00:00–05:00 GMT, BB 20/2.0, SL 1.5×ATR, tiada penapis; H2 seperti H1 tetapi BB 2.5; H3 seperti H1 + penapis trend (1.0×ATR H1); H4 seperti H1 tetapi SL 2.5×ATR. Keluar masa 24 bar. **Lulus:** ≥300 trade, PF ≥1.2 dan ≥0.1R/trade selepas spread, positif ≥5/8 tahun, **dan** R bersih > 0 dengan kos +15 pts. Tiada variasi tambahan selepas keputusan dilihat. |
| 2026-12-16 | **Fasa 1 SIAP** (menurut pemilik): ujian demo, tiga keadaan panel, trade dari laci order dan kunci kekal lepas restart semua OK. Jurnal belum disemak oleh Claude. Seterusnya: logo, kemudian Fasa 2. |
| 2026-12-16 | Fasa 2 kod ditulis di `claude/fasa2`: `GoldMapper` (PDH/PDL, kotak Asia, kill zone, swing, berita), `NewsFilter` (kalendar MT5 live, `news.csv` dalam tester), Gatekeeper sekat 30 min sebelum/selepas berita USD impak tinggi, skrip `GS_NewsToCsv`, SelfTest 48 semakan. Menunggu compile & uji (`docs/fasa2-uji.md`). |
| 2026-12-16 | Fasa 2 compile CLEAN di laptop: 5 fail (EA, GoldMapper, 3 skrip), 0 error, 0 warning. |
| 2026-12-16 | **Fasa 2 SIAP** (pemilik: semua betul). **Mandat baru:** pemilik serah keputusan strategi kepada Claude — Claude cadang/ubah, kemudian lapor apa yang diubah. Pelan Fasa 3 dipersetujui; SPEC §5A dan §8 disemak semula (lihat tanda [baru]). |
