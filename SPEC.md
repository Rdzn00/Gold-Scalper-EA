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
| `Include/GoldScalper/SetupORB.mqh` | Modul | Setup B: NY Opening Range Breakout |
| `Include/GoldScalper/Risk.mqh` | Modul | Kalkulator lot |
| `Include/GoldScalper/TradeManager.mqh` | Modul | BE, partial, trailing |
| `Include/GoldScalper/Gatekeeper.mqh` | Modul | Semua penapis & kunci harian |
| `Include/GoldScalper/NewsFilter.mqh` | Modul | Kalendar ekonomi MT5 + CSV fallback |
| `Include/GoldScalper/Panel.mqh` | Modul | Panel atas chart + butang BUY/SELL |
| `Include/GoldScalper/Journal.mqh` | Modul | Log CSV setiap trade |
| `scripts/compile.sh`, `scripts/deploy.sh` | Bash | Compile & salin ke MT5 |

## 3. Mod operasi (input `Mode`)
- `ALERT_ONLY` (default): setup dikesan → lukis atas chart + `SendNotification` ke phone + `Alert`. Tiada order.
- `SEMI`: macam ALERT_ONLY, tapi panel tunjuk butang "AMBIL TRADE" dengan entry/SL/TP/lot siap. Pemilik klik → EA letak **limit order** di paras entry setup (sama macam AUTO).
- `AUTO`: EA buka order sendiri. Hanya untuk Strategy Tester dan demo sehingga pemilik putuskan lain.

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
Paras liquidity yang dipantau: Asia High/Low, PDH/PDL (toggle setiap satu).

Untuk sisi **BUY** (cermin untuk SELL):
1. **Sweep:** dalam kill zone, low candle M5 tembus bawah paras sekurang-kurangnya `SweepMinATR × ATR(14,M5)` (default 0.3; uji 0.3/0.6/1.0).
2. **Reclaim:** dalam `ReclaimBars` candle (default 3), ada candle M5 **tutup semula atas** paras tu.
3. **Displacement:** candle bullish dengan body ≥ `DispBodyATR × ATR` (default 1.0).
4. **BOS:** close atas swing high M5 terakhir (fractal `SwingLen` bar, default 3) yang terbentuk selepas sweep bermula.
5. **FVG:** gap antara high candle[i-2] dan low candle[i] dalam leg displacement. Jika tiada FVG → setup batal (input `RequireFVG`, default true). Jika lebih dari satu FVG → guna yang **paling dekat dengan BOS**.
6. **Entry:** limit order di `FVG_EntryLevel` (0.5 = tengah FVG). Batal jika tak kena dalam `EntryExpiryBars` (default 6).
7. **SL:** bawah hujung sweep − `SL_BufferATR × ATR` (default 0.2). Jika jarak SL > `MaxSL_Price` (dalam **harga**, contoh 8.0 = $8) → skip.
8. **TP:** pilih `TP_Mode`: `OPPOSITE_LIQ` (sisi bertentangan range Asia) atau `FIXED_RR` (`RR` default 2.0). Jika OPPOSITE_LIQ beri RR < `MinRR` (1.5) → skip. Untuk sweep PDH/PDL: sasaran = paras liquidity bertentangan **terdekat** yang beri RR ≥ `MinRR`.
9. Satu setup per paras per hari — termasuk jika limit order luput, paras tu tak boleh setup semula hari yang sama.

`TrendFilter` (H1 EMA50 sama arah): **input, default OFF.** Wajib diuji ON vs OFF — ada backtest awam yang tunjuk penapis trend merosakkan setup sweep.

### 5B. NY Opening Range Breakout (setup perbandingan)
1. Range = high/low dari `ORB_Start` (13:30 GMT) selama `ORB_Minutes` (15).
2. Entry bila candle M5 **tutup** di luar range dalam `ORB_WindowMin` (90 minit).
3. SL: sisi bertentangan range, atau `ATR × ORB_SL_ATR` jika lebih kecil. TP: `RR`.
4. Maksimum 1 trade ORB sehari. Default **OFF** sehingga lulus §8.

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
- Strategy Tester: "Every tick based on real ticks", simbol broker sendiri, M5.
- Data: seberapa banyak yang broker beri (sasaran 2022→sekarang).
- Bahagi **70% in-sample / 30% out-of-sample**. Optimasi HANYA atas in-sample.
- Setup **LULUS** jika di out-of-sample: ≥100 trade, profit factor ≥1.3, expectancy > 0 selepas spread, max drawdown ≤20%, dan tak bergantung pada 3 trade terbesar (buang 3 terbesar → masih positif).
- Setup gagal kekal OFF. Laporkan keputusan dalam BM dalam `docs/backtest-results.md`.
- Bandingkan: Sweep (TrendFilter OFF vs ON), Sweep vs ORB, kill zone vs semua sesi.

## 9. Fasa binaan
1. **Fasa 1 — Asas:** scripts compile/deploy, Risk, Gatekeeper (tanpa berita), TradeManager, Panel dengan butang BUY/SELL manual, Journal. Uji di demo.
2. **Fasa 2 — Mata:** GoldMapper indicator (PDH/PDL, Asia box, swing, zon) + NewsFilter.
3. **Fasa 3 — Setup:** SetupSweep & SetupORB dalam mod ALERT_ONLY/SEMI/AUTO + backtest ikut §8.
4. **Fasa 4 — Automasi:** alert phone ditapis Gatekeeper, laporan jurnal mingguan (skrip Python baca CSV → ringkasan win rate, RR, % ikut peraturan, untung ikut sesi/jam).

## 10. Rujukan visual
Mock-up skrin MT5 dan phone dibuat dalam Claude (canvas "Gold Scalper Toolkit mockup"). Panel EA ikut susun atur itu: Trade Manager → Gatekeeper → Hari ini.
