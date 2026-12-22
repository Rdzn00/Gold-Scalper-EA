<div align="center">

<img src="docs/brand/logo-animated.svg" width="140" alt="Gold Scalper logo">

# Gold Scalper EA

**Toolkit MT5 untuk scalp XAUUSD M5 — dengan disiplin, bukan nasib.**

![Status](https://img.shields.io/badge/status-BETA-orange)
![Fasa](https://img.shields.io/badge/fasa-4%20Jurnal-yellow)
![Platform](https://img.shields.io/badge/platform-MetaTrader%205-blue)
![Simbol](https://img.shields.io/badge/simbol-XAUUSD.m%20M5-gold)
![Mod](https://img.shields.io/badge/mod%20default-ALERT__ONLY-green)
![License](https://img.shields.io/badge/license-MIT-lightgrey)

</div>

---

## 🧭 Baca ni dulu setiap kali buka repo

> **EA ni bukan mesin duit.** Ia alat untuk **ukur** strategi dengan data sebenar dan **kawal** diri dari trade emosi.
>
> Sasaran $25–50 sehari hanya masuk akal bila modal sepadan **dan** backtest buktikan ada edge.
> Kalau data kata strategi gagal — kita terima, kita tak paksa.

**5 sumpah projek ni:**

1. 🔔 Default `ALERT_ONLY`. AUTO kena **naik pangkat**, bukan diberi.
2. 🛑 Setiap order **mesti ada SL**. Tiada SL = tiada order.
3. 📉 Risiko maksimum **2%** per trade — dikunci dalam kod.
4. 🚫 Tiada martingale, grid, averaging down, recovery lot. Selamanya.
5. 📊 Setup baru kekal **OFF** sampai lulus backtest out-of-sample.

---

## 👀 Rupa EA nanti *(mockup)*

![Chart dengan setup Sweep dan panel EA](docs/mockups/01-chart-setup-sweep.png)
<sub>Setup A di chart: Sweep Asia Low → Reclaim → Displacement → BOS → FVG → entry. Panel EA di kiri: Trade Manager → Gatekeeper → Hari ini.</sub>

<table>
<tr>
<td width="50%"><img src="docs/mockups/02-panel-gatekeeper.png" alt="Panel Gatekeeper: BOLEH MASUK vs JANGAN MASUK"><br><sub>Gatekeeper: semua lulus ✅ vs kunci ⛔ (2 rugi berturut + berita) — butang manual beri amaran, tak disekat.</sub></td>
<td width="50%"><img src="docs/mockups/03-phone-alert.png" alt="Alert ke phone"><br><sub>Alert ke phone melalui app MT5 — hanya bila Gatekeeper benarkan.</sub></td>
</tr>
</table>

> Mockup ialah ilustrasi; nombor contoh sahaja. Sumber: [`docs/mockups/src/`](docs/mockups/src/) (jana semula: `node docs/mockups/src/render.js`).

---

## 📍 Kita kat mana sekarang?

```
[■■■■■■■■□□]  Fasa 0–3 ✅ siap → Fasa 4 — laporan jurnal mingguan (trade manual)
```

| Fasa | Apa | Status |
|---|---|---|
| **0** | Persediaan: repo, laptop, data broker, jawab soalan terbuka | ✅ Siap |
| **1** | Asas: Risk, Gatekeeper, TradeManager, Panel (butang BUY/SELL), Journal | ✅ Siap |
| **2** | Mata: indicator GoldMapper + NewsFilter | ✅ Siap |
| **3** | Setup + **backtest** (A sweep, B ORB, C pullback, D SMC OB), SEMI/AUTO, data Dukascopy | ✅ Siap — **tiada setup lulus**, semua OFF: [`docs/backtest-results.md`](docs/backtest-results.md) |
| **4** | Alert phone + laporan jurnal mingguan | 🟡 Skrip ditulis — uji: [`docs/fasa4-uji.md`](docs/fasa4-uji.md) |

Pelan terperinci & senarai semak: **[`docs/PLAN.md`](docs/PLAN.md)**

### ✅ Tugas aku seterusnya
- [x] Buat repo GitHub
- [x] Ikut panduan: **[`docs/fasa0-panduan.md`](docs/fasa0-panduan.md)** (clone → deploy → compile → GS_BrokerInfo) — CLEAN ✓
- [x] Login MT5 akaun **demo JustMarkets $2,000**, download sejarah XAUUSD.m
- [x] Notifikasi phone (MetaQuotes ID) diuji
- [x] Jawab 14 soalan terbuka ([`docs/PLAN.md` §0.3](docs/PLAN.md#03-soalan-terbuka--perlu-jawapan-pemilik)) → SPEC dikemas kini
- [ ] *(Pilihan)* Remote Control supaya Claude boleh compile sendiri
- [x] Fasa 1: compile CLEAN, SelfTest 35/35, tester (BE/partial/trail) OK
- [ ] Fasa 1: set Gatekeeper ke default (3 trade / 2 rugi / 3%), buat 10+ trade manual demo dalam kill zone
- [ ] Fasa 1: paste `journal.csv` untuk disemak
- [ ] Fasa 1: uji kunci kekal lepas restart MT5

---

## 🧠 Strategi ringkas

### Setup A — Sweep + Reclaim *(utama)*
Harga "sapu" liquidity (Asia High/Low atau PDH/PDL) dalam kill zone, lepas tu:

```
Sweep  →  Reclaim  →  Displacement  →  BOS  →  FVG  →  Limit entry di tengah FVG
```
SL bawah hujung sweep · TP ke liquidity bertentangan atau RR tetap.

### Setup B — NY Opening Range Breakout *(perbandingan)*
Range 15 minit dari 13:30 GMT → entry bila candle M5 tutup di luar range.

### Kill zone (GMT)
| Sesi | Masa |
|---|---|
| Range Asia | 00:00 – 06:00 |
| 🇬🇧 London | 07:00 – 10:00 |
| 🇺🇸 New York | 12:30 – 15:30 |

---

## 🛡️ Gatekeeper — penjaga pintu

Sebelum **apa-apa** entry (termasuk butang manual), Gatekeeper semak:

| Penapis | Default |
|---|---|
| Maks trade sehari | 3 |
| Rugi berturut → kunci hingga esok | 2 |
| Had rugi harian | 3% baki |
| Spread maksimum | 35 point |
| Berita USD impak tinggi | ±30 minit |
| Hanya dalam kill zone | ON |

Panel tunjuk **✅ BOLEH MASUK** atau **⛔ JANGAN MASUK**. Kunci kekal walaupun MT5 restart.

---

## 🎚️ Mod operasi

| Mod | Apa jadi | Bila guna |
|---|---|---|
| `ALERT_ONLY` | Lukis setup + notifikasi phone. **Tiada order.** | Default |
| `SEMI` | Panel sediakan entry/SL/TP/lot — kau klik "AMBIL TRADE" | Live, selepas lulus demo |
| `AUTO` | EA buka order sendiri | Tester & demo dulu |

### 🪜 Tangga ke AUTO
```
Tester lulus §8  →  Demo AUTO 4–8 minggu  →  Live SEMI  →  Live AUTO (lot minimum)
```
Turun pangkat serta-merta kalau drawdown live > drawdown backtest terburuk, atau jumpa bug.

---

## 📊 Kriteria LULUS backtest (out-of-sample)

| Ukuran | Syarat |
|---|---|
| Bilangan trade | ≥ 100 |
| Profit factor | ≥ 1.3 |
| Expectancy | > 0 selepas spread |
| Max drawdown | ≤ 20% |
| Buang 3 trade terbesar | Masih positif |

Data dibahagi **70% in-sample / 30% out-of-sample**. Optimasi hanya atas in-sample.

---

## 📁 Struktur repo

```
gold-scalper-ea/
├── README.md              ← kau tengah baca ni
├── SPEC.md                ← spesifikasi penuh strategi & peraturan
├── CLAUDE.md              ← arahan untuk Claude Code
├── docs/
│   ├── PLAN.md            ← pelan fasa + soalan terbuka
│   ├── fasa0-panduan.md   ← langkah persediaan laptop & MT5
│   ├── fasa1-uji.md       ← cara uji Fasa 1 (EA, panel, Gatekeeper)
│   ├── fasa2-uji.md       ← cara uji Fasa 2 (GoldMapper, berita, news.csv)
│   ├── fasa3-uji.md       ← cara uji Fasa 3 (setup, backtest)
│   ├── fasa4-uji.md       ← laporan jurnal mingguan
│   ├── data-dukascopy.md  ← data 2015–2024 untuk penyelidikan
│   ├── panel-v2/          ← panel v4 (kompak + laci order): spec, pasang font & uji
│   ├── brand/             ← logo D1: SVG, PNG, animasi (SVG + GIF)
│   ├── mockups/           ← gambar rupa EA + sumber HTML
│   └── backtest-results.md  ← ringkasan keputusan Fasa 3
├── scripts/
│   ├── compile.sh         ✅ compile semua + ringkasan log
│   ├── deploy.sh          ✅ salin ke folder MT5
│   ├── duka_fetch.py      ✅ muat turun data Dukascopy
│   ├── journal_report.py  ✅ laporan jurnal mingguan (Fasa 4)
│   └── test_journal_report.py  semakan sendiri laporan
├── tools/                 skrip Python (jurnal, news.csv)
└── MQL5/                  ← cermin folder MQL5 dalam MT5
    ├── Experts/GoldScalper/     GoldScalperEA.mq5
    ├── Indicators/GoldScalper/  GoldMapper.mq5
    ├── Include/GoldScalper/     Sessions, Levels, Risk, Gatekeeper, ...
    ├── Scripts/GoldScalper/     GS_BrokerInfo.mq5 (spesifikasi broker)
    └── Files/GoldScalper/       news.csv, jurnal CSV
```

---

## ⚙️ Cara guna (bila Fasa 1 siap)

Laptop Linux, MT5 melalui Wine:

```bash
git pull                 # ambil kod terbaru
./scripts/deploy.sh      # salin ke ~/.mt5/.../MQL5/
./scripts/compile.sh     # compile — mesti 0 error, 0 warning
```

Lepas tu dalam MT5: drag `GoldScalperEA` ke chart **XAUUSD.m M5** pada akaun **demo**.

---

## ⚠️ Penafian

Trading emas berisiko tinggi dan boleh hilang semua modal. Kod ni untuk pembelajaran dan ujian peribadi.
Keputusan backtest tak menjamin keputusan masa depan. Jangan trade duit yang kau tak mampu hilang.

<div align="center">

*Disiplin dulu. Duit ikut kemudian.* 🔥

</div>
