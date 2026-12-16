# Fasa 2 — Cara uji (GoldMapper + NewsFilter)

Fasa 2 tambah "mata" pada chart dan penapis berita. **Tiada setup atau isyarat arah lagi** — itu Fasa 3.

| Bahagian | Fail | Fungsi |
|---|---|---|
| GoldMapper | `Indicators/GoldScalper/GoldMapper.mq5` | Lukis PDH/PDL, kotak Asia, kill zone, swing, berita USD. **Tak pernah trade.** |
| NewsFilter | `Include/GoldScalper/NewsFilter.mqh` | Live: kalendar ekonomi MT5. Tester: `news.csv`. |
| Gatekeeper | (dikemas kini) | Sekat **30 minit sebelum hingga 30 minit selepas** berita USD impak tinggi. |
| GS_NewsToCsv | `Scripts/GoldScalper/GS_NewsToCsv.mq5` | Jana `news.csv` daripada kalendar MT5 untuk backtest. |

## 1. Deploy & compile
```bash
cd ~/Gold-Scalper-EA && git pull && ./scripts/deploy.sh && ./scripts/compile.sh
```
Mesti **0 error, 0 warning** untuk semua fail (EA, GoldMapper, 3 skrip).

## 2. SelfTest
Navigator → Scripts → GoldScalper → **GS_SelfTest** → seret ke chart. Tab Experts mesti tunjuk **48 PASS, 0 FAIL** (13 semakan baru: masa GMT→server, tetingkap sesi, baris `news.csv`, tetingkap berita).

## 3. GoldMapper atas chart
1. Navigator → Indicators → GoldScalper → **GoldMapper** → seret ke chart XAUUSD.m M5.
2. Tab Inputs: masa sesi **sama macam EA** (default dah sama). OK.
3. Semak dengan mata kasar:

| Apa | Rupa | Cara semak |
|---|---|---|
| **PDH / PDL** | Garis putus-putus emas + label "PDH 4386.20" | Tukar ke chart D1: high/low candle **semalam** mesti sama |
| **Kotak Asia** | Kotak biru gelap 02:00–08:00 server (musim sejuk) + garis titik Asia H/L sampai hujung hari | High/low candle M5 dalam waktu tu |
| **Kill zone** | Latar hijau gelap (London 09:00–12:00) dan coklat gelap (NY 14:30–17:30), masa server Disember | Hover → tooltip tunjuk masa |
| **Swing** | Titik kelabu atas swing high / bawah swing low | Fractal 3 bar kiri-kanan |
| **Berita USD** | Garis merah titik + latar merah gelap 30 min sebelum/selepas | Hover → nama berita |

Masa server Disember = MYT − 6 jam (contoh: NY 14:30 server = 20:30 MYT).

## 4. Penapis berita (live / demo)
1. Pasang EA (atau restart dia). Tab Experts mesti tunjuk:
   `GoldScalper news: MT5 calendar, N high-impact USD event(s) loaded`
   Kalau tulis `no data` → MT5 tak dapat kalendar: Tools → Options → Server → pastikan **Enable news** ditanda, restart MT5.
2. Panel: sel **News** tunjuk masa berita seterusnya (MYT) atau `Clear`; footer kanan tunjuk `News 21:30 · Retail Sales` (kuning bila tinggal ≤ 2 jam).
3. Bila masuk 30 minit sebelum berita: sel News jadi merah (`to 22:00`), status **STANDBY** dengan sebab `USD news · blocked until 22:00`. Butang manual beri amaran (macam Fasa 1).
4. Hari yang tiada berita: tunggu jadual seterusnya (Isnin–Jumaat biasanya ada). Nak uji cepat: tukar input `Minutes before the news` jadi besar (contoh 600) → status patut terus jadi blackout, kemudian set balik 30.

## 5. Penapis berita dalam Strategy Tester
Tester **tiada** kalendar, jadi EA baca `MQL5/Files/GoldScalper/news.csv`.
1. Jana fail: Navigator → Scripts → GoldScalper → **GS_NewsToCsv** → seret ke chart. Inputs: `From` = 2022.01.01 (atau tarikh mula backtest), `To` = 0. OK.
   Alert: `N high-impact USD event(s) written to MQL5\Files\GoldScalper\news.csv`.
2. Semak fail (pilihan):
   ```bash
   head ~/.mt5/drive_c/Program\ Files/MetaTrader\ 5/MQL5/Files/GoldScalper/news.csv
   ```
   Format: `2026.12.18 13:30,USD,High,Retail Sales m/m` (masa **GMT**).
3. Strategy Tester: EA, tempoh yang ada berita (contoh minggu NFP), visual, input TEST entries = true.
   - Journal tester tunjuk `GoldScalper news: news.csv, N ... loaded`.
   - Trade TEST **tak** dibuka dalam 30 min sebelum/selepas berita.
4. Fail boleh dikemas kini bila-bila: jalankan skrip semula (dia tulis ganti).

## Fasa 2 siap bila
- [ ] Compile CLEAN, SelfTest 48/48
- [ ] GoldMapper: PDH/PDL dan kotak Asia sama dengan paras sebenar (mata kasar), kill zone di masa betul
- [ ] Demo: berita dimuat dari kalendar, Gatekeeper sekat 30 min sebelum/selepas
- [ ] Tester: `news.csv` dijana, Gatekeeper sekat trade TEST waktu berita
