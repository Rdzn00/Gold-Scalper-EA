# Fasa 1 — Panduan uji (BM)

Akaun: **demo JustMarkets Standard $2,000**, simbol `XAUUSD.m`, chart **M5**.
⚠️ Jangan pasang EA ni pada akaun live. Fasa 1 = trade **manual** sahaja (butang BUY/SELL). EA tak buka trade sendiri.

---

## Langkah 1 — Tarik kod, deploy, compile

```bash
cd ~/Gold-Scalper-EA
git fetch origin
git checkout claude/fasa1        # (lepas merge: git checkout main && git pull)
./scripts/deploy.sh
./scripts/compile.sh
```

✅ Lulus bila semua baris tunjuk `0 errors, 0 warnings` dan akhir sekali `CLEAN ✓`.
❌ Kalau ada error, copy **semua** output dan paste kepada Claude.

Lepas compile, dalam MT5 tekan kanan **Navigator → Refresh**.

---

## Langkah 2 — Skrip `GS_SelfTest` (uji kiraan tanpa trade)

1. Navigator → Scripts → GoldScalper → seret **GS_SelfTest** ke chart.
2. Buka tab **Toolbox → Experts**.
3. Baris terakhir mesti: `==== GS_SelfTest: N PASS, 0 FAIL ====`

Apa yang diuji:
| Kes | Jangkaan |
|---|---|
| Baki 2000, risiko 1%, SL $5.00 | lot **0.04** (risiko $20) |
| SL $7.30 | lot **0.02** (bundar ke bawah, bukan 0.03) |
| Baki 100 | lot 0 → trade di-skip (risiko terlalu kecil) |
| Risiko 5% | dihadkan ke **2%** → lot 0.08 |
| Baki 10000, MaxLot 0.05 | lot **0.05** (had MaxLot) |
| DST Amerika 2026 | mula 8 Mac 07:00 UTC, tamat 1 Nov 06:00 UTC |
| Offset | Disember = +2, Julai = +3 |
| Kill zone | 09:30 server (Dis) = London; 14:00 = luar KZ; 15:45 server (Julai) = New York |

Kalau ada FAIL, paste baris FAIL tu kepada Claude.

---

## Langkah 3 — Pasang EA pada chart

1. Buka chart **XAUUSD.m M5**.
2. Butang **Algo Trading** di toolbar MT5 mesti **hijau** (perlu untuk butang BUY/SELL hantar order).
3. Seret **Experts → GoldScalper → GoldScalperEA** ke chart.
4. Tab **Common**: tanda "Allow Algo Trading".
5. Tab **Inputs**: biar default dulu. Semak `Mode = ALERT_ONLY`.
6. OK.

✅ Semak:
- Panel gelap (v2, lihat [`panel-v2/README.md`](panel-v2/README.md)) muncul di kiri atas: header → 3 stat → kad status (STANDBY / CLEARED TO TRADE / LOCKED) → ORDER (butang BUY/SELL) → SESSION → footer.
- Tab Experts: tiada error merah. Ada mesej init EA.
- Panel tunjuk lot pada butang (contoh `BUY 0.03`) dan di bawahnya jarak SL + risiko $ (contoh `SL 5.58 · $16.74`).
- Kalau bawah butang tulis `SL 0.51 too close`, SL swing terlalu dekat — bawah had minimum (yang lebih besar antara 0.5×ATR dan 3×spread). Butang tunjuk `-` dan kalau ditekan, EA batalkan + catat `SKIP` dalam jurnal. Kalau kau yakin dengan setup tu, tukar "Manual SL mode" ke ATR.
- Gatekeeper: di luar kill zone mesti tunjuk titik merah **Kill zone · Outside** dan kad kuning **STANDBY**. Itu betul.
  - London KZ = 09:00–12:00 masa server (Disember). New York KZ = 14:30–17:30 masa server.

---

## Langkah 4 — Trade manual (10+ trade sepanjang beberapa hari)

1. Tekan **BUY** atau **SELL**.
2. Kotak pengesahan keluar: arah, lot, entry, SL, TP, risiko $.
   - Kalau Gatekeeper gagal, kotak tu tunjuk **amaran + senarai penapis gagal**. Kau masih boleh teruskan (keputusan #8), tapi jurnal akan rekod.
3. Tekan **Yes**.

✅ Semak setiap trade:
| Perkara | Cara semak |
|---|---|
| SL **sentiasa** ada | Tab Trade: lajur S/L tak kosong |
| Lot betul | Risiko $ ≈ 1% baki ($20). Kiraan: lot = 20 ÷ (jarak SL × 100). Contoh SL $6 → 20 ÷ 600 = 0.033 → **0.03** |
| TP = 2R | Jarak TP ≈ 2 × jarak SL |
| Jurnal | Fail `~/.mt5/drive_c/Program Files/MetaTrader 5/MQL5/Files/GoldScalper/journal.csv` ada baris `OPEN`, kemudian `CLOSE` dengan P/L dan R |

Lihat jurnal:
```bash
column -s, -t < ~/.mt5/drive_c/Program\ Files/MetaTrader\ 5/MQL5/Files/GoldScalper/journal.csv | less -S
```

Trade yang kau buka sendiri dari MT5 (bukan butang EA) juga direkod, dengan lajur `source = EXTERNAL`.

---

## Langkah 5 — Trade Manager (BE, partial, trailing) dalam Strategy Tester

Dalam tester visual, MT5 **tak hantar klik butang** ke EA. Jadi untuk uji, guna input khas tester:

1. View → Strategy Tester. Expert: GoldScalper\GoldScalperEA. XAUUSD.m, M5, tarikh contoh 2026.12.01–2026.12.15, **Every tick based on real ticks**, deposit 2000, **Visual mode** ✓.
2. Tab **Inputs** → kumpulan *Strategy Tester only (mechanics test, NOT a strategy)* → baris **"Tester: open test trades automatically (ignored live)"**: double-click `false` → pilih **true**. (MT5 tunjuk komen input, bukan nama `InpTestEntries`.) Biar "every N bars" = 6.
3. Start. EA cuba buka trade **TEST** setiap 6 bar (30 min), arah **bergilir BUY/SELL**, satu trade pada satu masa, dan **hanya bila Gatekeeper lulus** (dalam kill zone).
   - Ini **bukan strategi**. Untung/rugi di sini tiada makna. Tujuannya cuma uji mekanisme.
   - Input ni **diabaikan** di chart sebenar (hanya jalan dalam tester).
4. Tengok:
   - Harga capai **+1R** → SL pindah ke entry (BE), separuh lot ditutup (partial 50%).
   - Selepas itu SL ikut harga sejauh 1.5 × ATR (trailing). SL **tak pernah** bergerak ke belakang.
   - Selepas 2 rugi berturut / 3 trade sehari → panel **LOCKED**, tiada trade TEST lagi hari tu. Esoknya sambung.
5. Lepas habis: tab **Graph / Backtest / Journal** dalam tester. Jurnal CSV tester ada dalam folder agent tester (`Tester/Agent-*/MQL5/Files/GoldScalper/`), bukan folder biasa.

## Langkah 6 — Kunci Gatekeeper (paling penting)

Uji di **demo** dengan input kecil supaya cepat:

**A. Rugi berturut**
1. Tukar input `Max consecutive losses = 1`.
2. Buka trade kecil, tutup secara manual bila rugi.
3. ✅ Panel: kad merah **LOCKED** ("Loss streak limit hit · resumes …"), butang BUY/SELL pudar dan tak bertindak bila ditekan. Alert + notifikasi phone keluar. Jurnal ada baris `LOCK`.

**B. Had rugi harian**
1. Tukar `Daily loss limit % = 0.5` ($10).
2. Rugi lebih $10 hari ini → kunci.

**C. Kunci kekal selepas restart**
1. Bila terkunci, tutup MT5 sepenuhnya, buka semula.
2. ✅ Panel masih terkunci sampai 00:00 masa server esok.

Lepas uji, pulangkan input ke default (2 dan 3.0).

---

## Selesai Fasa 1 bila

- [ ] `compile.sh` → CLEAN ✓
- [ ] `GS_SelfTest` → 0 FAIL
- [ ] 10+ trade manual: lot tepat, SL sentiasa ada, jurnal lengkap
- [ ] Kunci rugi berturut & rugi harian berfungsi dan kekal selepas restart
- [ ] BE / partial / trailing nampak betul dalam tester visual

Bila semua ✓, beritahu Claude → kita tanda Fasa 1 siap dan mula Fasa 2.
