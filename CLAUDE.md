# Gold Scalper Toolkit — arahan projek untuk Claude Code

## Apa projek ni
Toolkit MT5 untuk scalp **XAUUSD M5**. Broker: **JustMarkets**, simbol `XAUUSD.m` (akaun demo).
Akaun ujian: **demo Standard USD, baki $2,000** (0.01 lot = $1 per $1 gerak harga). Spesifikasi: `docs/broker_info.txt`.
Matlamat: disiplin + strategi yang diuji, bukan "holy grail".
Spesifikasi penuh: `SPEC.md`. Baca SPEC.md dulu sebelum tulis kod.

Pemilik projek bercakap Bahasa Melayu. Terangkan dalam BM, kod & komen dalam English.

## Persekitaran
- Laptop **Linux**, MT5 jalan melalui **Wine** (dipasang guna skrip rasmi MetaQuotes).
- Folder data MT5 (default): `~/.mt5/drive_c/Program Files/MetaTrader 5/`
  - Kod: `MQL5/Experts/GoldScalper/`, `MQL5/Indicators/GoldScalper/`, `MQL5/Include/GoldScalper/`
  - Log jurnal: `MQL5/Files/GoldScalper/`
- Sahkan path sebenar dulu (`ls ~/.mt5/drive_c/Program\ Files/`) — jangan anggap.
- Repo projek ni simpan source; skrip `scripts/deploy.sh` salin ke folder MQL5.

## Compile
```bash
WINEPREFIX=~/.mt5 wine "$HOME/.mt5/drive_c/Program Files/MetaTrader 5/MetaEditor64.exe" \
  /compile:"MQL5\\Experts\\GoldScalper\\GoldScalperEA.mq5" /log
```
Baca fail `.log` yang terhasil untuk error/warning. **0 error, 0 warning** sebelum anggap siap.
Buat `scripts/compile.sh` yang compile semua fail dan cetak ringkasan log.

## Peraturan wajib (keselamatan duit)
1. Mod default EA = `ALERT_ONLY`. Jangan sesekali tukar default ke AUTO.
2. Had keras dalam kod (bukan input sahaja): risiko/trade maksimum 2%, lot maksimum ikut input `MaxLot`.
3. Setiap order MESTI ada SL. Tiada SL = tiada order.
4. Jangan sentuh akaun live semasa ujian. Ujian = Strategy Tester atau akaun demo/cent lot minimum.
5. Setup baru tak boleh dihidupkan default sebelum lulus kriteria backtest dalam SPEC.md §8.

## Gaya kod
- MQL5, `#property strict`, guna `CTrade` (`<Trade/Trade.mqh>`).
- Satu modul = satu `.mqh` dalam `Include/GoldScalper/`. EA utama nipis.
- Semua input ada `input group` dan nama yang jelas.
- Kira lot guna `SYMBOL_TRADE_TICK_VALUE` / `SYMBOL_TRADE_TICK_SIZE` / `SYMBOL_VOLUME_STEP` — supaya betul untuk akaun cent tanpa hardcode.
- Masa: semua sesi dalam **masa server broker**, dengan input `BrokerGMTOffset`.
- Jangan guna DLL.

## Cara kerja
- Ikut fasa dalam SPEC.md §9, satu fasa satu masa. Habis setiap fasa: compile bersih, terangkan cara uji dalam BM.
- Commit kecil dan kerap.
- Bila ragu tentang peraturan strategi, tanya pemilik — jangan reka peraturan sendiri.

## Peringatan untuk pemilik
- Soalan terbuka dalam `docs/PLAN.md` §0.3 belum dijawab (status direkod di situ).
  Di awal setiap sesi, selagi ada soalan belum dijawab, ingatkan pemilik secara ringkas.
  Sebelum mula Fasa 1, soalan tersebut WAJIB dijawab — jangan anggap cadangan sebagai keputusan.
