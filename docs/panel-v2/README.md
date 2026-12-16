# Panel v3 (lebar) — pasang font & cara uji

> **Kemas kini:** panel v2 (360 × 880) terlalu kecil untuk skrin laptop. Sekarang EA guna **panel v3**: 760 × 460, dua lajur, teks lebih besar. Mock-up: artboard "EA panel v3" dalam canvas *Gold Scalper Toolkit mockup*. Spesifikasi warna, keadaan dan logik masih ikut [`PANEL_V2.md`](PANEL_V2.md).

Spesifikasi asal: [`PANEL_V2.md`](PANEL_V2.md). Kod: `MQL5/Include/GoldScalper/Panel.mqh` (CCanvas, satu `OBJ_BITMAP_LABEL`).
Logik Gatekeeper, Risk dan TradeManager tak berubah: panel hanya papar data.

## 1. Pasang font dalam Wine

Panel guna 3 font. Kalau font tiada, panel guna fallback (Tahoma / Courier New): masih berfungsi, cuma kurang kemas.

| Guna untuk | Font | Fallback |
|---|---|---|
| Teks | Inter | Tahoma |
| Nombor | JetBrains Mono | Courier New |
| Tajuk status | Space Grotesk | Tahoma |

1. Buka **fonts.google.com** dalam browser. Cari setiap font (**Inter**, **JetBrains Mono**, **Space Grotesk**) → **Get font** → **Download all**. Tiga fail `.zip` masuk ke `~/Downloads`.
2. Salin fail TTF **statik** ke folder font Wine (MT5):
   ```bash
   mkdir -p ~/fonts-panel && cd ~/fonts-panel
   for z in ~/Downloads/Inter*.zip ~/Downloads/JetBrains_Mono*.zip ~/Downloads/Space_Grotesk*.zip; do
     unzip -o -q "$z" -d "$(basename "$z" .zip)"
   done
   find . -path '*static*' -name '*.ttf' -exec cp {} ~/.mt5/drive_c/windows/Fonts/ \;
   ls ~/.mt5/drive_c/windows/Fonts/ | grep -Ei 'inter|jetbrains|grotesk'
   ```
   Arahan `ls` patut senaraikan fail seperti `Inter_18pt-Regular.ttf`, `JetBrainsMono-Regular.ttf` dan `SpaceGrotesk-Bold.ttf`.
3. **Tutup MT5 sepenuhnya, kemudian buka semula.** Wine hanya baca font baru masa program mula.
4. Pasang EA pada chart, kemudian buka tab **Experts**. Patut ada baris:
   ```
   GoldScalper panel fonts (ui / numbers / headings): Inter / JetBrains Mono / Space Grotesk
   ```
   Kalau baris tu tunjuk `Tahoma` atau `Courier New`, font tu belum dikesan. Ulang langkah 2 dan 3.

## 2. Uji ketiga-tiga keadaan (DebugForceState)

Input **"Debug: force panel state (display only)"** cuma ubah paparan panel. Logik trade kekal ikut keadaan sebenar. Bila input ni aktif, header panel tunjuk tag kuning `DEBUG`.

| Set ke | Apa patut nampak |
|---|---|
| `STANDBY` | Kad kuning "STANDBY", sebab "Outside kill zone · NY opens 20:30" (masa MYT). Butang BUY/SELL pudar (55%) dengan nota "Manual entry not advised · alert only". Kalau ditekan, kotak amaran Gatekeeper keluar dulu. |
| `CLEARED` | Kad hijau "CLEARED TO TRADE", sebab "All conditions met · awaiting setup". Butang terang penuh dan tiada nota. |
| `LOCKED` | Kad merah "LOCKED", sebab "Loss streak limit hit · resumes 08:00" (MYT). Butang sangat pudar (25%) dengan nota "Trading locked for this session". **Klik tak buat apa-apa.** |

Untuk setiap keadaan:
1. Klik kanan chart → **Expert list** → GoldScalperEA → **Properties** → tab **Inputs**. Set "Debug: force panel state" kepada keadaan tu, tekan OK.
2. Tunggu ±2 saat. EA simpan screenshot chart sendiri dan log Experts tulis:
   `panel screenshot saved to MQL5\Files\GoldScalper\panel-v2-<keadaan>.png`
3. Salin fail-fail tu ke repo dan push, atau hantar terus kepada Claude:
   ```bash
   cp ~/.mt5/drive_c/Program\ Files/MetaTrader\ 5/MQL5/Files/GoldScalper/panel-v2-*.png ~/Gold-Scalper-EA/docs/panel-v2/
   ```
4. **Set balik ke `NONE` lepas siap uji.**

Semak juga:
- **Butang risiko `0.5% | 1% | 2%`:** klik setiap satu. Pilihan bertukar warna emas, lot dan nilai Risk ($) berubah serta-merta, dan log tulis "risk per trade set to …". Had keras 2% kekal. Pilihan ni hilang bila EA di-restart (balik ke input "Risk per trade %").
- **Saiz panel:** 760 × 460 px × skala DPI × input "Panel zoom" (default 1.0). Panel ni muat dalam chart laptop pada saiz penuh. Kalau chart lebih pendek, panel mengecil sampai paling kecil 75% (input "Shrink panel to fit a short chart").
- **Penjuru kanan:** set "Panel corner" = Right. Butang masih kena tepat bila diklik.

## 3. Beza dengan spesifikasi (sebab)
- **Klik dibaca daripada `CHARTEVENT_OBJECT_CLICK` panel itu sendiri, bukan `CHARTEVENT_CLICK`.** MT5 boleh hantar kedua-dua event untuk satu klik atas objek. Kalau baca kedua-duanya, satu klik boleh hantar dua order, jadi hanya satu event dibaca. Koordinat dan hit-test sama macam spesifikasi.
- **Saiz 760 × 460, bukan 360 × 880:** pemilik pilih design v3 (lebar) sebab v2 terlalu kecil di laptop.
- **"USD news" dan footer "News" tunjuk `Phase 2`:** penapis berita belum ada (Fasa 2). Paparan ni sengaja tak berwarna merah supaya tak disalah anggap sebagai halangan.
- **Masa header ialah masa server** (spesifikasi tulis "server HH:MM"). Masa-masa lain dipapar dalam MYT (input "Panel times shown in this GMT offset" = 8).
- **LOCKED: klik BUY/SELL diabaikan.** Ni lebih ketat daripada keputusan Fasa 0 #8 (dulu butang cuma beri amaran masa terkunci). Perubahan ni ikut PANEL_V2 §5.
