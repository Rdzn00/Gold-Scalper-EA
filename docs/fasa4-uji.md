# Fasa 4 — Laporan jurnal mingguan

Fasa 3 tamat tanpa setup yang lulus, jadi EA kini **alat disiplin untuk trade manual**.
Laporan ni tunjuk apa yang sebenarnya berlaku dalam trade kau — angka, bukan perasaan.

## Apa yang laporan tunjuk
1. **Keputusan:** bilangan trade, win rate, untung/rugi bersih, R, profit factor, kalah berturut-turut, drawdown.
2. **Disiplin:** % trade ikut peraturan, dan berapa trade (serta hasilnya) yang:
   - masuk walaupun Gatekeeper beri amaran,
   - masuk selepas Gatekeeper LOCK hari yang sama,
   - tiada SL,
   - risiko lebih dari rancangan (default 1%),
   - dibuka di luar EA (terus dari MT5).
   Juga bilangan SKIP (order dibatalkan) dan LOCK.
3. **Pecahan:** ikut sesi, jam buka (waktu MYT), hari, arah (BUY/SELL), sumber.
4. **Senarai trade** dengan tanda disiplin setiap satu.

## Cara guna (laptop)
```bash
cd ~/Gold-Scalper-EA && git pull
python3 scripts/journal_report.py              # 7 hari terakhir
python3 scripts/journal_report.py --all        # seluruh jurnal
python3 scripts/journal_report.py --from 2026-12-01 --to 2026-12-31
python3 scripts/journal_report.py --max-risk-pct 0.5   # kalau rancangan kau 0.5% setiap trade
```
Laporan dicetak di terminal **dan** disimpan sebagai Markdown:
`MQL5/Files/GoldScalper/reports/report_<tarikh>.md` (dalam folder MT5).

Semak skrip berfungsi (jurnal contoh, tiada MT5 diperlukan):
```bash
python3 scripts/test_journal_report.py     # mesti 17 PASS, 0 FAIL
```

## Uji dengan data sebenar
1. Pastikan EA (mod ALERT_ONLY) jalan di chart XAUUSD.m akaun **demo**.
2. Buat beberapa trade manual guna butang BUY/SELL dalam laci order (lot minimum).
   Untuk uji tanda disiplin, buat satu trade terus dari MT5 (luar EA) — ia akan ditanda `EXTERNAL`.
3. Selepas trade ditutup: `python3 scripts/journal_report.py`
4. Paste output — aku semak angka dengan `journal.csv`.

## Rutin mingguan (cadangan)
Setiap **Ahad**: jalankan laporan, baca bahagian **Disiplin** dulu. Satu soalan sahaja:
*"Trade yang langgar peraturan — untung atau rugi?"* Kalau rugi, itulah tempat duit kau bocor.

*(Pilihan)* Automatik setiap Ahad 10:00 pagi (laptop mesti hidup):
```bash
crontab -e
# tambah baris ni:
0 10 * * 0  cd ~/Gold-Scalper-EA && python3 scripts/journal_report.py > /dev/null
```
