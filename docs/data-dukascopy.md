# Data Dukascopy 2015–2024 → MT5 (`XAUUSD.duk`)

Kenapa: sejarah broker cuma dari Jan 2025, dan kita dah uji ±15 tetapan atas data yang sama.
Idea baru perlu diuji atas data yang **tak pernah kita tengok**. Dukascopy beri M1 XAUUSD percuma.

## 1. Muat turun (laptop, sekali sahaja)
```bash
cd ~/Gold-Scalper-EA
python3 scripts/duka_fetch.py
```
- Default: 2015-01-01 hingga 2024-12-31, BrokerGMTOffset 2 + DST US (sama macam EA).
- Fail keluar terus ke `MQL5/Files/GoldScalper/duka/XAUUSD_duk_M1_<tahun>.csv`.
- **Boleh berhenti dan sambung**: fail mentah disimpan dalam `duka/cache/`. Jalankan arahan sama sekali lagi, ia sambung dari tempat terakhir.
- Muat turun selari (12 serentak). Dukascopy hadkan kadar (±3 s setiap fail), jadi 10 tahun ±6,200 fail ≈ 5 jam.
- **Disyorkan:** `python3 scripts/duka_fetch.py --fixed-spread 35` — BID sahaja, spread tetap 35 points (sedikit konservatif berbanding spread Dukascopy 31–36) → separuh fail, ±2.5 jam.
- Cuba dulu sebulan: `python3 scripts/duka_fetch.py --from 2024-01-01 --to 2024-01-31`

Lepas siap, cache boleh dipadam untuk jimat ruang: `rm -r ~/.mt5/drive_c/Program\ Files/MetaTrader\ 5/MQL5/Files/GoldScalper/duka/cache`

## 2. Import ke MT5
1. `./scripts/deploy.sh && ./scripts/compile.sh`
2. Buka chart **XAUUSD.m** (mana-mana timeframe).
3. Navigator → Scripts → GoldScalper → **GS_ImportDuka** → seret ke chart → OK.
4. Tunggu alert `XAUUSD.duk ready (... M1 bars)`. Tab Experts tunjuk bar setiap tahun (±350,000 setahun).

## 3. Guna dalam Strategy Tester
- Symbol: **XAUUSD.duk** (Market Watch → klik kanan → Symbols kalau tak nampak).
- Model: **1 minute OHLC**. Spread: Current (guna spread dalam data).
- Input EA sama macam biasa.
- Nota: penapis berita dalam tester guna `news.csv`, yang mungkin tak cover 2015–2024 → penapis berita tak aktif pada data ni. Untuk saringan setup (signal + skor RScore) ia tak memberi kesan.

## Peraturan penggunaan (supaya jujur)
- **2015–2022**: data pembangunan untuk idea baru.
- **2023–2024**: simpan sebagai ujian kedua — dijalankan **sekali** bagi setiap idea yang lulus 2015–2022.
- Idea yang lulus kedua-duanya baru diuji pada `XAUUSD.m` (IS → OOS sekali), kemudian forward demo.
