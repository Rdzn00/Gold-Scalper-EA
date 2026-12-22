# SPEC — Gold Scalper Toolkit (MT5, XAUUSD M5)

## 1. Tujuan
Bantu pemilik kembali trade emas dengan:
- strategi yang **diuji** dengan data broker sendiri,
- risiko yang dikira automatik,
- "Gatekeeper" yang halang trade emosi.

Sasaran pemilik: $25–50 sehari bila modal sepadan. EA tak menjanjikan ini — ia memberi alat untuk ukur dan kawal.

**Bukan matlamat:** martingale, grid, averaging down, "recovery" lot. Dilarang dalam kod.

## 2. Komponen
| Fail | Jenis | Fungsi |
|---|---|---|
| `Experts/GoldScalper/GoldScalperEA.mq5` | EA | Gabung semua modul |
| `Indicators/GoldScalper/GoldMapper.mq5` | Indicator | Auto mapping chart sahaja (tiada trade) |
| `Include/GoldScalper/Sessions.mqh` | Modul | Masa sesi & kill zone |
| `Include/GoldScalper/Levels.mqh` | Modul | PDH/PDL, Asia H/L, swing H/L, ATR |
| `Include/GoldScalper/SetupSweep.mqh` | Modul | Setup A: Sweep + Reclaim + Konfirmasi |
| `Include/GoldScalper/SetupORB.mqh` | Modul | Setup B: Opening Range Breakout (NY / London) |
| `Include/GoldScalper/SetupPullback.mqh` | Modul | Setup C: trend pullback H1 [baru] |
| `Include/GoldScalper/SetupOB.mqh` | Modul | Setup D: SMC order block retest H1 [baru] |
| `Include/GoldScalper/SetupAsiaMR.mqh` | Modul | Setup E: mean reversion Asia M5 [baru] |
| `Include/GoldScalper/Risk.mqh` | Modul | Kalkulator lot |
| `Include/GoldScalper/TradeManager.mqh` | Modul | BE, partial, trailing |
| `Include/GoldScalper/Gatekeeper.mqh` | Modul | Semua penapis & kunci harian |
| `Include/GoldScalper/NewsFilter.mqh` | Modul | Kalendar ekonomi MT5 + CSV fallback |
| `Include/GoldScalper/Panel.mqh` | Modul | Panel atas chart + butang BUY/SELL |
| `Include/GoldScalper/Journal.mqh` | Modul | Log CSV setiap trade |
| `scripts/compile.sh`, `scripts/deploy.sh` | Bash | Compile & salin ke MT5 |

## 3. Mod operasi (input `Mode`)
- `ALERT_ONLY` (default): setup dikesan → lukis atas chart + `SendNotification` ke phone + `Alert`. Tiada order.
- `SEMI`: macam ALERT_ONLY, tapi laci order buka sendiri dan tunjuk butang **TAKE SETUP** (lot, SL, R, minit berbaki). Pemilik klik → EA hantar **market order** dengan SL setup. **[baru]** Butang sah `SetupValidMin` (10) minit; satu klik = satu cubaan.
- `AUTO`: EA buka order sendiri. **[baru]** Hanya dalam Strategy Tester atau akaun **DEMO** (EA enggan mula di akaun lain).
- **[baru]** Peraturan order setup (SEMI & AUTO): Gatekeeper mesti OK (lebih ketat dari butang manual); SL = SL setup (wajib); TP = R setup dikira dari harga semasa; tolak jika harga dah bergerak > `SetupMaxSlipR` (0.3) × jarak SL dari harga signal, jika SL bawah had minimum, atau jika EA dah ada posisi terbuka (`SetupOnePosition`); had keras 2% dan MaxLot disemak semula semasa hantar. Signal LIMIT_FVG kekal alert sahaja.

Butang manual BUY/SELL di panel sentiasa ada: SL auto = swing terdekat (atau ATR × `ManualSL_ATR`), lot auto, TP = RR.
Butang manual **tidak disekat** oleh Gatekeeper, termasuk semasa kunci harian: jika ada penapis gagal, EA tunjuk **amaran** (senarai penapis yang gagal) sebelum order dihantar, dan pemilik boleh teruskan. Peraturan keras tetap terpakai: SL wajib, risiko ≤ 2%, `MaxLot`. Jurnal rekod setiap trade yang diambil walaupun ada amaran.

## 4. Sesi (masa server, input boleh ubah)
- `BrokerGMTOffset` (int, default 2 — disahkan JustMarkets-Demo6, Disember).
- `AutoDST` (bool, default true): laras offset server secara automatik bila broker tukar waktu musim panas (dijangka +3). Jadual DST broker perlu disahkan semula dengan `GS_BrokerInfo` selepas tukaran pertama.
- Hari dagangan bermula **00:00 masa server** (reset kiraan Gatekeeper, PDH/PDL). Pasaran tutup 00:00–01:00 server.
- Range Asia: 00:00–06:00 GMT (input `AsiaStartGMT`, `AsiaEndGMT`).
- Kill zone London: 07:00–10:00 GMT. Kill zone NY: 12:30–15:30 GMT. Kill zone kekal dalam **GMT** (tak ikut DST London/NY); versi ikut DST diuji sebagai perbandingan dalam Fasa 3.
- Tiada entry di luar kill zone (kecuali butang manual — Gatekeeper tetap beri amaran).

## 5. Setup

### 5A. Sweep + Reclaim + Konfirmasi (setup utama)
> Peraturan disemak semula oleh Claude (2026-12-16) atas mandat pemilik: "kau bagi cadangan terbaik, ubah kalau perlu, bagitahu apa yang diubah". Perubahan ditanda **[baru]**.

Paras liquidity: Asia High/Low (aktif selepas range Asia tamat), PDH/PDL (toggle setiap satu). Semua dikira atas candle M5 yang **dah tutup** (tiada look-ahead).

Untuk sisi **BUY** (cermin untuk SELL):
1. **Sweep:** dalam kill zone, low candle tembus bawah paras ≥ `SweepMinATR × ATR(14,M5)` (0.3), dan salah satu daripada **3 candle sebelumnya** tutup **atas** paras (harga datang dari atas) **[baru]**.
2. **Reclaim:** dalam `ReclaimBars` (3) candle — candle sweep itu sendiri dikira **[baru]** — ada candle tutup semula atas paras.
3. **Konfirmasi dalam `ConfirmBars` (6) candle selepas reclaim [baru — had masa]:** ada candle bullish body ≥ `DispBodyATR × ATR` (**0.7** [baru: 1.0 terlalu jarang di M5]) **dan** close atas swing high (fractal `SwingLen` 3) terkini yang dah disahkan — selepas sweep jika ada, jika tiada guna yang terakhir sebelum sweep **[baru]**. Swing tu mesti atas paras. Uji semula paras dibenarkan; candle tutup **bawah hujung sweep** → batal **[baru]**.
4. **Entry** (`EntryMode`): **`MARKET_RECLAIM` (default [baru 2026-12-17])** — market pada close candle reclaim, **tanpa** langkah 3 (corak asas; IS 18 bulan: penuh 3+4 cuma 8–11 signal). Atau `LIMIT_FVG` — limit di `FVG_EntryLevel` (0.5) FVG terdekat dengan BOS, FVG ≥ `FvgMinATR × ATR` (0.1) **[baru]**; tiada FVG → batal. Atau `MARKET_BOS` — market pada close BOS **[baru, untuk perbandingan]**.
5. **SL:** hujung sweep − `SL_BufferATR × ATR` (0.2). Jarak > `MaxSL_ATR × ATR` (**4.0**) → skip **[baru: $8 tetap terlalu kecil bila emas $3,000–5,000; lot dah ikut risiko 1%]**. `MaxSL_Price` ($) pilihan, default OFF.
6. **TP:** `FIXED_RR` (`RR` 2.0, **default [baru]**) atau `OPPOSITE_LIQ` (paras bertentangan terdekat dengan RR ≥ `MinRR` 1.5).
7. Limit batal selepas `EntryExpiryBars` (6) **atau bila kill zone tamat**, mana dulu **[baru]**.
8. Satu setup per paras sehari (termasuk cubaan gagal). **Satu setup aktif pada satu masa [baru]**.

`TrendFilter` (H1 EMA50, candle H1 yang dah tutup): default OFF — wajib diuji ON vs OFF.
**Pengurusan trade** (BE/partial/trail) diuji ON vs OFF untuk setup **[baru]**.
**Alert:** dalam `ALERT_ONLY`, setup sentiasa dilukis; Alert + notifikasi phone **hanya bila Gatekeeper OK** **[baru]**. Setup A tak hantar order sehingga lulus §8.

### 5B. Opening Range Breakout (setup perbandingan)
1. Range = high/low dari `ORB_Start` selama `ORB_Minutes` (15). **[baru]** `ORB_Start` ikut **waktu tempatan** pasaran dengan DST: New York 09:30 (= 13:30 GMT musim panas, 14:30 GMT musim sejuk) atau London 08:00 (= 07:00 / 08:00 GMT). Dulu 13:30 GMT tetap — salah separuh tahun.
2. Entry bila candle M5 **tutup** di luar range dalam `ORB_WindowMin` (90 minit).
3. SL: sisi bertentangan range, atau `ATR × ORB_SL_ATR` jika lebih kecil. TP: `RR`.
4. Maksimum 1 trade ORB sehari. Default **OFF** sehingga lulus §8.

### 5C. Trend pullback, intraday H1 [baru] (setup penyelidikan, default OFF)
Dipersetujui pemilik 2026-12-19 selepas scalping M5 (5A, 5B) gagal atas data 2015–2022: spread memakan ±0.25R setiap trade bila SL ±1×ATR M5. Tujuan: SL lebih besar ($5–15), trade lebih jarang, kurang masa depan skrin.
1. **Trend** (bar terakhir yang dah tutup pada H4 atau D1): close di atas EMA50 dan EMA50 lebih tinggi dari 3 bar lepas → naik (cermin untuk turun).
2. **Pullback:** salah satu dari 5 bar H1 terakhir menyentuh EMA H1 (20 atau 50): low ≤ EMA (trend naik).
3. **Pencetus:** bar H1 tutup melepasi high bar sebelumnya, di atas EMA, dan candle naik (close > open).
4. **Entry:** market pada close itu. **SL:** low terendah 5 bar H1 − 0.2×ATR(H1). Jarak SL mesti 0.5–3.0×ATR(H1), jika tidak, tiada trade. **TP:** RR.
5. Satu signal pada satu masa.

### 5D. SMC order block retest, intraday H1 [baru] (setup penyelidikan, default OFF)
Dipilih pemilik 2026-12-22 (pilihan A2) selepas membaca indikator *Smart Money Concepts*. Kod sendiri (bukan salinan; indikator asal berlesen CC BY-NC-SA). Bar H1 yang dah tutup sahaja.
1. **Swing:** bar `PivotLen` bar lepas ialah swing high jika high-nya melebihi semua high selepasnya; direkod bila leg bertukar turun (cermin untuk low).
2. **Pecah struktur:** close melintas atas swing high yang belum dipecah → naik; **CHoCH** jika trend struktur sebelum ini turun, jika tidak **BOS**.
3. **Order block:** antara bar swing dan bar pecah, bar dengan low terendah (naik); bar ≥ 2×ATR(200) diabaikan. Zon = high/low bar itu.
4. **Retest** (bar M5, sehingga 48 bar H1): buy limit di atas OB; SL = bawah OB − 0.2×ATR(H1). Batal bila tamat masa, pecah arah bertentangan, atau OB baru menggantikannya. Isi + kena SL dalam bar M5 yang sama = rugi.
5. Jarak SL 0.5–3.0×ATR(H1), jika tidak, tiada trade. Satu trade pada satu masa. TP: RR.
Nota: dalam SEMI/AUTO, signal dihantar selepas bar M5 yang menyentuh OB (market + semakan slip), bukan limit order sebenar.

### 5E. Mean reversion sesi Asia, scalping M5 [baru] (setup penyelidikan, default OFF)
Dipilih pemilik 2026-12-22: sebelum EA baru, saring satu idea scalping yang belum diuji. Bar M5 yang dah tutup sahaja.
1. **Tetingkap:** bar tutup dalam 00:00–05:00 GMT (08:00–13:00 MYT).
2. **Jalur:** SMA20 ± 2.0 × sisihan piawai 20 close terakhir.
3. **Signal:** close di atas jalur atas → SELL; di bawah jalur bawah → BUY (kembali ke purata).
4. **Penapis trend (pilihan):** langkau jika close H1 terakhir > 1.0×ATR(H1) dari EMA50 H1.
5. **Entry:** market pada close. **TP:** SMA20 (tetap pada masa signal). **SL:** 1.5×ATR(M5). **Keluar masa:** selepas 24 bar M5 (2 jam). Satu trade pada satu masa.
6. **Skor:** R sebenar setiap trade (TP = jarak ke purata), selepas spread data, dan sekali lagi dengan kos +15 points (spread Asia selalunya lebih lebar).

## 6. Risiko & pengurusan trade
- Lot = (Baki × `RiskPercent`/100) ÷ (jarak SL dalam tick × nilai tick), bundar **ke bawah** ikut volume step. Jika < lot minimum → skip & log "risiko terlalu kecil".
- `RiskPercent` default 1.0, had keras 2.0.
- TradeManager: breakeven bila +`BE_AtR` (1.0R) · partial close `PartialPct` (50%) di TP1 = `TP1_R` (1.0R) · trailing ATR × `TrailATR` (1.5) selepas TP1. Semua boleh OFF.

## 7. Gatekeeper (penapis sebelum mana-mana entry)
| Penapis | Default |
|---|---|
| Maks trade sehari | 3 |
| Maks rugi berturut-turut → kunci hingga esok | 2 |
| Had rugi harian (% baki) | 3% |
| Sasaran harian dicapai → berhenti (pilihan) | OFF, input $ |
| Spread maksimum | 35 point (input) |
| Elak berita impak tinggi USD | 30 min sebelum, 30 min selepas |
| Hanya dalam kill zone | ON |
Status kunci disimpan dalam `GlobalVariable` supaya kekal walaupun MT5 restart.

Definisi:
- **Had rugi harian** dikira atas **baki awal hari** (00:00 server) berbanding baki semasa — P/L tertutup sahaja, floating tak dikira.
- **Rugi berturut-turut:** trade yang ditutup oleh SL breakeven **tidak** dikira rugi.
- **Maks trade sehari** termasuk trade manual. Partial close = 1 trade.
- Butang manual: amaran sahaja, tak disekat (lihat §3).
Panel tunjuk checklist ✓/✕ dan status "BOLEH MASUK / JANGAN MASUK".

### NewsFilter
- Live: `CalendarValueHistory` untuk negara US, `CALENDAR_IMPORTANCE_HIGH`.
- Strategy Tester: kalendar tak tersedia → baca `MQL5/Files/GoldScalper/news.csv` (`datetime_gmt,currency,impact,title`). Sediakan skrip kecil untuk jana CSV ni dan terangkan cara isi.

## 8. Backtest & kriteria lulus
- Strategy Tester, simbol broker sendiri, M5. Saringan tetapan: "1 minute OHLC" (laptop perlahan); run akhir: "Every tick based on real ticks" **[baru]**.
- Data broker: **Jan 2025 → sekarang** (bukan 2022 — itu yang broker ada).
- **In-sample** Jan 2025 – Jun 2026 · **Out-of-sample** Jul – Dis 2026. Optimasi HANYA atas in-sample, grid kecil (±8–12 kombinasi). OOS dijalankan **sekali** — tak ubah tetapan selepas lihat OOS.
- Setup **LULUS** jika di OOS: **≥ 50 trade** **[diubah dari 100: data 6 bulan]**, profit factor ≥ 1.3, expectancy > 0 selepas spread, max drawdown ≤ 20%, dan buang 3 trade terbesar → masih positif.
- **[baru]** Selepas lulus: **forward test 1 bulan di demo** (mod AUTO) sebelum sebarang perbincangan akaun sebenar.
- Setup gagal kekal OFF. Keputusan dalam BM: `docs/backtest-results.md` (dikira oleh `scripts/bt_report.py`).
- Bandingkan: Sweep TrendFilter OFF vs ON · LIMIT_FVG vs MARKET_BOS · pengurusan trade ON vs OFF · Sweep vs ORB · kill zone vs semua sesi.

### Data penyelidikan [baru]
Sejarah broker bermula 2025-01-02 sahaja. Untuk menguji idea baru secara jujur, data M1 Dukascopy **2015–2024** diimport sebagai custom symbol `XAUUSD.duk` (`scripts/duka_fetch.py` + skrip `GS_ImportDuka`), dalam masa server broker, dengan spread Dukascopy setiap minit. Spesifikasi kontrak disalin dari `XAUUSD.m`. Panduan: `docs/data-dukascopy.md`. Data ini untuk penyelidikan; keputusan akhir tetap disahkan pada `XAUUSD.m` (IS → OOS sekali).

## 9. Fasa binaan
1. **Fasa 1 — Asas:** scripts compile/deploy, Risk, Gatekeeper (tanpa berita), TradeManager, Panel dengan butang BUY/SELL manual, Journal. Uji di demo.
2. **Fasa 2 — Mata:** GoldMapper indicator (PDH/PDL, Asia box, swing, zon) + NewsFilter.
3. **Fasa 3 — Setup:** SetupSweep & SetupORB dalam mod ALERT_ONLY/SEMI/AUTO + backtest ikut §8.
4. **Fasa 4 — Automasi:** alert phone ditapis Gatekeeper, laporan jurnal mingguan (skrip Python baca CSV → ringkasan win rate, RR, % ikut peraturan, untung ikut sesi/jam). **[baru]** `scripts/journal_report.py`: juga kira trade yang langgar peraturan (amaran Gatekeeper, selepas LOCK, tanpa SL, risiko > rancangan, luar EA) dan hasilnya.

## 10. Rujukan visual
Mock-up skrin MT5 dan phone dibuat dalam Claude (canvas "Gold Scalper Toolkit mockup"). Panel EA ikut susun atur itu: Trade Manager → Gatekeeper → Hari ini.
