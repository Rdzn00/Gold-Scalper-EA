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

### Yang belum ada (langkah seterusnya)
- 3.3: ORB, mod SEMI (butang AMBIL TRADE) dan AUTO (order sebenar dalam tester/demo).
- 3.4: `scripts/bt_report.py` + panduan backtest.
