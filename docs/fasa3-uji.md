# Fasa 3 — Cara uji

## 3.1 Setup A (Sweep & Reclaim): pengesanan, lukisan, alert

**Apa yang baru:** EA kesan Setup A sendiri dan **lukis** atas chart. Dalam `ALERT_ONLY` ia **tak hantar order langsung** — cuma lukis, tulis jurnal (`SETUP`) dan bagi alert/notifikasi bila Gatekeeper OK. Peraturan penuh: `SPEC.md` §5A.

Rupa setup atas chart:

| Objek | Maksud |
|---|---|
| Anak panah emas ▲ / ▼ | Candle yang **menyapu** paras (hujung sapuan) |
| Garis titik emas | Paras yang disapu (Asia H/L atau PDH/PDL) |
| Kotak biru gelap | **FVG** — zon entry |
| Garis biru tebal | **Entry** (limit) |
| Garis merah / hijau | **SL / TP** |
| Label `A BUY · Asia L · 2.0R` | Setup, paras, RR |
| Label `WIN +2.0R` / `LOSS -1R` / `EXPIRED` | Kesudahan **anggaran dari data bar** (bantuan visual, bukan backtest) |

### Langkah
1. Deploy & compile:
   ```bash
   cd ~/Gold-Scalper-EA && git fetch origin claude/fasa3 && git checkout claude/fasa3 && git pull && ./scripts/deploy.sh && ./scripts/compile.sh
   ```
   Mesti CLEAN.
2. **Chart live:** pasang semula EA. Ia main semula bar sejak semalam, jadi setup semalam & hari ni terus kelihatan (tanpa alert). Setup baru → Alert + notifikasi phone (jika Gatekeeper OK).
3. **Semak mata dalam Strategy Tester (paling penting):**
   - Expert: GoldScalperEA · XAUUSD.m · **M5** · Model: **1 minute OHLC** · tempoh: 1 bulan (contoh 2026.11.01 – 2026.12.01) · **Visual mode** ON.
   - Inputs: `Mode = ALERT_ONLY`, `Tester: open test trades automatically = false`, Setup A default.
   - Tambah juga **GoldMapper** pada chart visual (supaya paras nampak).
   - Jalan, pause bila ada setup. Untuk **20–30 setup**, semak:
     1. Paras betul (Asia H/L, PDH/PDL)?
     2. Sapuan dalam kill zone, dan candle sebelumnya di sisi betul paras?
     3. Reclaim dalam 3 candle?
     4. Ada candle kuat + close lepas swing (BOS) dalam 6 candle?
     5. FVG wujud, entry di tengah FVG, SL bawah/atas hujung sapuan?
   - Tab **Journal** tester: setiap setup ada baris `GS Setup A BUY | Asia L ... swept | limit ... | SL ... | TP ...`, dan kesudahan `GS Setup A #n ...: WIN/LOSS/expired`.
4. Ambil screenshot setup yang **nampak salah** dan hantar — aku betulkan peraturan/kod.

### Pusingan akhir ORB (B1–B4)
Strategy Tester: GoldScalperEA, XAUUSD.m, M5, **2025.01.02 – 2026.06.30**, model **1 minute OHLC**, tidak visual.
Semua test: **Detect, draw and alert Setup A = false**, **Detect, draw and alert Setup B = true**. Input Setup B lain kekal default (window 90, SL 1.0, RR 2.0).

| Test | Range start clock | Range start (HH:MM in that clock) | Range length (minutes) |
|---|---|---|---|
| B1 | New York | 09:30 | 15 |
| B2 | New York | 09:30 | 30 |
| B3 | London | 08:00 | 15 |
| B4 | London | 08:00 | 30 |

Baris funnel mesti tunjuk tetapan betul, cth. `[start 09:30 New York, 15 min, ...]`. Selepas keempat-empat siap:
```bash
cd ~/.mt5/drive_c/Program\ Files/MetaTrader\ 5/Tester
for f in $(ls -t Agent-*/logs/*.log | head -2); do iconv -f UTF-16LE -t UTF-8 "$f"; done | grep "Setup B funnel\|Setup B diag" | tail -8
```

### Pusingan D — data Dukascopy (XAUUSD.duk)
Strategy Tester: GoldScalperEA, **XAUUSD.duk**, M5, **2015.01.01 – 2022.12.31**, model **1 minute OHLC**, deposit 2000, tidak visual. Mode = **ALERT_ONLY**. Tester: open test trades automatically = **false**.

| Test | Setup A | Setup B | Range start clock | Range start | Range length |
|---|---|---|---|---|---|
| D1 | false | true | New York | **08:30** | 15 |
| D2 | false | true | New York | 09:30 | 15 |
| D3 | false | true | **GMT** | **13:30** | 15 |
| D4 | **true** | false | – | – | – |

D4 (Setup A): Sweep min depth 0.3, Displacement 0.7, Max SL (x ATR) 0, Max SL ($) 0, Only with the H1 EMA50 trend = false, entry MARKET_RECLAIM.

Selepas keempat-empat siap:
```bash
cd ~/.mt5/drive_c/Program\ Files/MetaTrader\ 5/Tester
for f in $(ls -t Agent-*/logs/*.log | head -2); do iconv -f UTF-16LE -t UTF-8 "$f"; done | grep "funnel\|diag" | tail -8
```

### Pusingan E — Setup C trend pullback (XAUUSD.duk)
Tetapan tester sama macam pusingan D: **XAUUSD.duk**, M5, **2015.01.01 – 2022.12.31**, 1 minute OHLC, deposit 2000, Mode = **ALERT_ONLY**, test trades = false.
Semua test: Setup A = **false**, Setup B = **false**, **Detect, draw and alert Setup C = true**. Input Setup C lain kekal default.

| Test | Trend timeframe | Pullback: H1 EMA |
|---|---|---|
| E1 | H4 | 20 |
| E2 | D1 | 20 |
| E3 | H4 | 50 |
| E4 | D1 | 50 |

Selepas keempat-empat siap:
```bash
cd ~/.mt5/drive_c/Program\ Files/MetaTrader\ 5/Tester
iconv -f UTF-16LE -t UTF-8 "$(ls -t Agent-*/logs/*.log | head -1)" | grep "Setup C funnel\|Setup C diag" | tail -8
```

### Pusingan F — Setup D SMC order block (XAUUSD.duk)
Tetapan tester sama: **XAUUSD.duk**, M5, **2015.01.01 – 2022.12.31**, 1 minute OHLC, deposit 2000, Mode = **ALERT_ONLY**, test trades = false.
Semua test: Setup A, B, C = **false**, **Detect, draw and alert Setup D = true**. Input Setup D lain kekal default.

| Test | Swing leg length (H1 bars) | Trade only CHoCH breaks |
|---|---|---|
| F1 | 5 | false |
| F2 | 20 | false |
| F3 | 50 | false |
| F4 | 20 | **true** |

Selepas keempat-empat siap:
```bash
cd ~/.mt5/drive_c/Program\ Files/MetaTrader\ 5/Tester
iconv -f UTF-16LE -t UTF-8 "$(ls -t Agent-*/logs/*.log | head -1)" | grep "Setup D funnel\|Setup D diag" | tail -8
```

### 3.3 — SEMI dan AUTO (uji mekanik, BUKAN strategi)
Tiada setup yang lulus, jadi ini hanya menguji yang **paip order** berfungsi. Setup B (ORB) dipakai kerana ia beri signal hampir setiap hari.

**A. AUTO dalam tester** (tidak visual, 1 minute OHLC, XAUUSD.m, 2025.01.02 – 2025.03.31):
- Mode = **AUTO**, Detect Setup A = false, Detect Setup B = true (New York 09:30, 15 min).
- Jangkaan: tab Journal ada `GS Setup B BUY|SELL ...` dan order `GS SETUP_B` dibuka dengan SL dan TP. Tab Results ada deal. Tiada order tanpa SL.
- `journal.csv` (MQL5/Files/GoldScalper, folder tester) ada baris OPEN `SETUP_B`, atau SKIP dengan sebab (Gatekeeper, posisi dah ada, harga dah bergerak).

**B. AUTO di akaun live = mesti DITOLAK:** pada akaun demo, ia jalan. (Jangan uji di akaun real; EA tetap enggan mula kerana semakan DEMO.)

**C. SEMI di chart demo** (bila ada masa, semasa sesi NY):
- Mode = **SEMI**, Setup B = true. Bila signal keluar (±09:45–11:00 waktu New York = 22:45–00:00 MYT musim sejuk), laci order buka sendiri dan butang emas **TAKE SETUP B · BUY/SELL lot** muncul.
- Klik → dialog pengesahan → Yes → order dengan SL setup. Butang hilang lepas klik, atau lepas 10 minit.
- Semasa LOCKED, butang tak berfungsi.

### Yang belum ada (langkah seterusnya)
- 3.4: `scripts/bt_report.py` + panduan backtest.
