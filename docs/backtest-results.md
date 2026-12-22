# Keputusan backtest Fasa 3 (ringkasan)

Butiran setiap pusingan: [`PLAN.md`](PLAN.md) (log keputusan). Semua pusingan **dipra-daftar** sebelum keputusan dilihat.
Skor = RScore (bar data, SL dulu jika bar sentuh SL dan sasaran), **selepas spread**, RR 1–3.

## Peraturan lulus
- Data broker `XAUUSD.m` (IS Jan 2025–Jun 2026): ≥150 trade, PF ≥1.2, ≥0.1R/trade.
- Data Dukascopy `XAUUSD.duk` 2015–2022: ≥300 trade, PF ≥1.2, ≥0.1R/trade (+ pusingan E/F: RR2 positif ≥5/8 tahun).
- Lulus → 2023–2024 sekali → XAUUSD.m IS → OOS sekali → forward demo.

## Keputusan

| Pusingan | Setup | Data | Trade | Terbaik selepas spread | Sebelum spread | Keputusan |
|---|---|---|---|---|---|---|
| T1–T9 | A: Sweep + reclaim (SMC asas), pelbagai penapis | XAUUSD.m IS | 8–274 | +0.10R, PF 1.15 | ≈0 | ❌ |
| T7, B1–B4 | B: ORB NY / London | XAUUSD.m IS | 341–375 | +0.10R, PF 1.15 (13:30 GMT); NY sebenar +0.02R | ≈0 | ❌ |
| D1–D3 | B: ORB NY 08:30 / 09:30 / 13:30 GMT | XAUUSD.duk | ~1,970 | −0.18R | −0.05 hingga +0.05R | ❌ |
| D4 | A: Sweep + reclaim | XAUUSD.duk | 1,900 | −0.26R | +0.03R | ❌ |
| E1–E4 | C: Trend pullback H1 (H4/D1, EMA20/50) | XAUUSD.duk | 717–1,219 | −0.04R, PF 0.94 | 0.00 hingga +0.04R | ❌ |
| F1–F4 | D: SMC order block retest H1 | XAUUSD.duk | 36–1,247 | −0.07R | −0.05R (F1) | ❌ |

## Kesimpulan
- **Tiada setup yang lulus.** Semuanya ≈0 atau negatif **walaupun sebelum kos** → corak itu sendiri tiada edge, bukan sekadar masalah spread.
- Scalping M5 dengan SL ±1×ATR M5: spread (±$0.35) = ±0.25R setiap trade → mustahil menang tanpa edge yang besar.
- Peraturan berhenti dilaksanakan (2026-12-22): pencarian strategi mekanikal dihentikan. Semua setup kekal **OFF**, mod default **ALERT_ONLY**.
- Alat yang kekal berguna: Gatekeeper, penapis berita, kiraan lot, SL wajib, panel, jurnal + laporan mingguan (Fasa 4), SEMI/AUTO (tester/demo), data 2015–2024 + RScore untuk menguji idea baru dengan jujur.
