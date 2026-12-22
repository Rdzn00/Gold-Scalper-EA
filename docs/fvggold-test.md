# Uji tuntutan FvgGold-EA (pihak ketiga)

Sumber: https://github.com/foeed/FvgGold-EA (MIT). Kod disalin **tanpa ubah** ke
`MQL5/Experts/GoldScalper/ThirdParty/FvgGold.mq5`; set dia ke `MQL5/Profiles/Tester/FvgGold.set`.
**Strategy Tester SAHAJA** — jangan pasang di chart demo/live.

## Tuntutan README dia
XAUUSD.m M15, 0.01 lot, baki $10,000, Jan–Jul 2026: **64 trade, win 45.3%, +$4,874 (+48.7%)**.

## Jangkaan aku (direkod SEBELUM ujian, 2026-12-22)
Dengan set dia: SL = $1.50 + $3.00 = **$4.50**, TP 1.5R = **$6.75**. Pada 0.01 lot ($1 setiap $1):
- 64 trade semua menang pun maksimum **+$432**. Dengan win 45% → lebih kurang **+$40** (±$100).
- Angka README hanya mungkin jika lot ±**1.0** (risiko $450 = 4.5% setiap trade).
- Data 2015–2022 (tak pernah dioptimum): jangka PF ±1.0 atau bawah (sama keluarga dengan Setup A + D yang gagal).

## Langkah
1. `cd ~/Gold-Scalper-EA && git pull && ./scripts/deploy.sh && ./scripts/compile.sh`
   (FvgGold.mq5 ikut di-compile. Kalau ia beri warning, itu kod dia — paste sahaja, tak perlu dibaiki.)
2. Strategy Tester → Expert: **GoldScalper\ThirdParty\FvgGold**.
3. Tetapan semua test: timeframe **M15**, deposit **10000 USD**, model **1 minute OHLC**, tidak visual.
4. Tab **Inputs** → klik kanan → **Load** → `FvgGold.set` (folder Profiles\Tester). Kemudian tukar hanya yang dalam jadual.

| Test | Simbol | Tempoh | FixedLot | Tujuan |
|---|---|---|---|---|
| **G1** | XAUUSD.m | 2026.01.01 – 2026.07.01 | 0.01 | Ulang tuntutan README tepat-tepat |
| **G2** | XAUUSD.m | 2026.01.01 – 2026.07.01 | **1.0** | Adakah +48.7% sebenarnya guna 1 lot? |
| **G3** | XAUUSD.duk | 2015.01.01 – 2022.12.31 | 0.01 | Data yang dia tak pernah guna |

5. Selepas setiap test: tab **Backtest** (laporan) → screenshot, atau salin 5 angka ni:
   **Total Net Profit, Profit Factor, Total Trades, Profit Trades (% of total), Balance Drawdown Maximal.**

## Nota teknikal
- EA ni guna `TimeGMT()` untuk kill zone. Dalam tester, `TimeGMT()` tak sama dengan GMT sebenar (lazimnya ikut masa server), jadi kill zone dia boleh tersasar 2–3 jam. Ini kelemahan EA dia sendiri — kita uji kod dia seperti yang diterbitkan.
- Order limit dia GTC dan tak pernah dipadam (`CloseAtEOD = false`); satu order lama boleh menyekat order baru (`MaxTrades = 1` kira order pending).
- `DailyLossLimit = $5`: pada 1 lot (G2) satu kerugian sahaja dah kunci hari tu.

## Cara nilai
- G1 ≈ +$40 dan G2 ≈ +$4,000–5,000 → README sebenarnya guna ±1 lot (risiko 4.5%/trade), bukan 0.01.
- G1 dan G2 kedua-duanya jauh dari README → tuntutan tak boleh diulang.
- G3: lulus hanya jika ≥300 trade **dan** PF ≥1.2 (peraturan sama macam setup kita).
