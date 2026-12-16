# PANEL_V2 — Redesign panel EA (Gold Scalper)

Mock-up rujukan: canvas "Gold Scalper Toolkit mockup", artboard **EA panel v2 — Standby / Cleared to trade / Locked**.
Gantikan panel sedia ada (`Panel.mqh`) sepenuhnya. Logik Gatekeeper, Risk dan TradeManager **tidak berubah** — ini kerja paparan sahaja.

## 1. Teknik
- Lukis guna **`CCanvas`** (`<Canvas/Canvas.mqh>`), satu `OBJ_BITMAP_LABEL`, bukan berpuluh `OBJ_LABEL`/`OBJ_BUTTON`. Sebab: bucu bulat, anti-alias, font kemas.
- Saiz asas **360 × 880 px**, darab skala DPI: `scale = TerminalInfoInteger(TERMINAL_SCREEN_DPI) / 96.0`.
- Kedudukan: penjuru kiri atas chart, offset 10 px. Input `PanelCorner` (kiri/kanan).
- Lukis semula: `OnTimer` setiap 500 ms **hanya jika data berubah** (simpan hash ringkas state terakhir) + serta-merta selepas klik.
- Klik: `OnChartEvent(CHARTEVENT_CLICK)` → tukar koordinat ke koordinat panel → hit-test senarai rect butang.
- Buang objek & canvas dalam `OnDeinit`.

## 2. Font
- Utama: **Inter**; nombor: **JetBrains Mono**; tajuk status: **Space Grotesk**.
- MT5 jalan dalam Wine → pasang TTF ke `~/.mt5/drive_c/windows/Fonts/` (terangkan langkah kepada pemilik dalam BM).
- Fallback jika font tiada: `Tahoma` (teks) dan `Courier New` (nombor). Semak dengan `TextSetFont` + `TextGetSize`.

## 3. Warna (hex)
| Token | Nilai |
|---|---|
| Latar panel | `#0B0F15`, border `#222A36` |
| Kad | `#131922`, border `#1F2733` |
| Teks utama / sekunder / label | `#E6E8EC` / `#C9CED6` / `#8B93A1` |
| Emas (brand, risiko aktif) | `#E0B44C` |
| BUY | `#2563EB` · SELL `#D97706` |
| OK / amaran / gagal | `#34D399` / `#FBBF24` / `#F87171` |
| Bar kosong | `#2A3240` |

## 4. Susun atur (atas → bawah, padding 14, jarak 10)
1. **Header** — "GOLD SCALPER" (emas, 16 px bold) · baris kecil `SYMBOL · TF · server HH:MM` · pil mod di kanan (`ALERT ONLY` / `SEMI` / `AUTO`).
2. **3 stat** — Balance · Today P/L (hijau/merah) · Risk ($).
3. **Kad status** (paling menonjol) — tajuk 22 px, sebab 12 px, skor `n/6` di kanan; grid 2×3 Gatekeeper, setiap sel: titik warna + label + nilai.
4. **Kad ORDER** — segmented risiko `0.5% | 1% | 2%` (klik tukar `RiskPercent` runtime, had keras 2% kekal) · baris `SL Swing · ATR×1.5` / `TP RR 2.0` · butang **BUY lot** dan **SELL lot** 68 px tinggi dengan `SL x.xx · $risiko` · nota bawah bila bukan CLEARED · 3 cip: `BE 1.0R`, `Partial @1R`, `Trail 1.5 ATR`.
5. **Kad SESSION · {HARI}** — Trades (bar 3 segmen), Loss streak (bar 2 segmen), Daily loss limit (bar progres + `$x / $y`), Daily target.
6. **Footer** (melekat di bawah) — kiri: kill zone seterusnya / tempoh; kanan: berita seterusnya.

## 5. Tiga keadaan
| Keadaan | Bila | Warna | Tajuk / sebab contoh | Butang |
|---|---|---|---|---|
| `STANDBY` | Mana-mana syarat Gatekeeper gagal, tapi bukan had kunci | Kuning `#FBBF24`, latar `#2A2210`, border `#6B5320` | "STANDBY" · "Outside kill zone · NY opens 20:30" | Opacity 55%, nota "Manual entry not advised · alert only" (klik masih boleh, tunjuk amaran dulu) |
| `CLEARED TO TRADE` | 6/6 lulus | Hijau `#34D399`, latar `#0E2A20`, border `#1F6B4C` | "All conditions met · awaiting setup" | Penuh |
| `LOCKED` | Loss streak ≥ had **atau** had rugi harian dicapai | Merah `#F87171`, latar `#2A1215`, border `#7F1D1D` | "Loss streak limit hit · resumes 08:00" | Opacity 25%, **klik diabaikan**, nota "Trading locked for this session" |

Sebab (reason) dijana daripada syarat **pertama** yang gagal, ikut keutamaan: Locked → Kill zone → USD news → Spread → Trades.

## 6. Teks (Inggeris, ikut mock-up tepat)
Balance · Today P/L · Risk · Kill zone (`NY active` / `London active` / `Outside`) · Spread (`26 / 35 pt`) · USD news (`Clear until HH:MM` / `Blackout HH:MM`) · Trades · Loss streak · Daily loss · ORDER · SESSION · Daily target · Daily loss limit · Next session HH:MM · News HH:MM · {nama}.
Masa dipaparkan dalam **waktu tempatan pemilik (MYT)** — input `DisplayGMTOffset = 8`.

## 7. Selesai bila
- Compile 0 error 0 warning.
- Tiga keadaan boleh dipaksa untuk ujian melalui input `DebugForceState` (`NONE/STANDBY/CLEARED/LOCKED`).
- Screenshot ketiga-tiga keadaan disimpan ke `docs/panel-v2/` dan dibandingkan dengan mock-up.
- Terangkan kepada pemilik dalam BM cara pasang font dan uji.
