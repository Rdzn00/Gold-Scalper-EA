# Fasa 0 — Panduan langkah demi langkah (untuk pemilik)

Anggaran masa: 30–45 minit. Ikut urutan. Kalau tersangkut, salin mesej error dan bagi pada Claude.

---

## Langkah 1 — Clone repo di laptop

```bash
cd ~
git clone https://github.com/Rdzn00/Gold-Scalper-EA.git
cd Gold-Scalper-EA
```

Kalau dah clone sebelum ni: `git pull`.

## Langkah 2 — Sahkan folder MT5

```bash
ls ~/.mt5/drive_c/Program\ Files/
```

Patut nampak folder `MetaTrader 5`. Kalau nama/tempat lain, catat path sebenar dan guna `MT5_DIR` dalam langkah seterusnya, contoh:

```bash
export MT5_DIR="$HOME/.mt5/drive_c/Program Files/NamaLain MT5"
```

## Langkah 3 — Deploy & compile skrip broker info

```bash
./scripts/deploy.sh --dry-run   # tengok dulu apa yang akan disalin
./scripts/deploy.sh             # salin betul-betul
./scripts/compile.sh            # compile — mesti "CLEAN ✓"
```

- `deploy.sh` hanya sentuh folder `GoldScalper` dalam MQL5. Fail lain dalam MT5 tak terusik.
- `compile.sh` gagal (exit 1) kalau ada walaupun 1 warning. Kalau tak CLEAN, salin output dan bagi Claude.

## Langkah 4 — Jalankan `GS_BrokerInfo` di MT5 (akaun DEMO)

1. Buka MT5, login **akaun demo JustMarkets** (jangan akaun live).
2. Market Watch → pastikan `XAUUSD.m` ada (klik kanan → Show All jika tiada).
3. Buka chart **XAUUSD.m M5**, scroll ke kiri sikit supaya sejarah dimuat turun.
4. Navigator → Scripts → GoldScalper → **GS_BrokerInfo** → drag ke chart → OK.
5. Keputusan keluar di tab **Experts** dan disimpan ke:
   `~/.mt5/drive_c/Program Files/MetaTrader 5/MQL5/Files/GoldScalper/broker_info.txt`

Skrip ni **baca sahaja** — ia tak buka sebarang order.

> Buat sekali masa pasaran buka (Isnin–Jumaat). Hujung minggu, spread & tick value mungkin kosong.

## Langkah 5 — Simpan keputusan ke repo

```bash
cp ~/.mt5/drive_c/Program\ Files/MetaTrader\ 5/MQL5/Files/GoldScalper/broker_info.txt docs/broker_info.txt
git add docs/broker_info.txt
git commit -m "Add broker info from demo account"
git push
```

Fail ni tiada password atau nombor akaun — hanya spesifikasi simbol & server. Semak sekali lalu sebelum push kalau risau.

Claude akan baca fail ni untuk sahkan: digits, nilai "point" (soalan #5), GMT offset (soalan #1), lot minimum, dan spread ikut sesi.

## Langkah 6 — Download sejarah untuk backtest (boleh buat sambil lalu)

1. Tools → Options → Charts → **Max bars in chart** = Unlimited.
2. Buka chart XAUUSD.m M5, tekan `Home` berulang kali sampai tak bergerak lagi (muat turun sejarah lama).
3. Strategy Tester nanti akan muat turun tick sebenar sendiri bila dijalankan pertama kali.

## Langkah 7 — Notifikasi phone

1. Phone: pasang app MetaTrader 5 → Settings → Messages → salin **MetaQuotes ID**.
2. Laptop MT5: Tools → Options → Notifications → tanda "Enable Push Notifications" → masukkan ID → **Test**.
3. Kalau phone dapat mesej ujian — siap.

## Langkah 8 (pilihan) — Remote Control untuk Claude

App desktop Claude → Settings → Claude Code → Remote Control → kongsi folder `Gold-Scalper-EA`.
Lepas ni Claude boleh jalankan `deploy.sh` + `compile.sh` sendiri dan baca log.

---

## Senarai semak

- [ ] Repo di-clone di laptop
- [ ] Path MT5 disahkan
- [ ] `compile.sh` → CLEAN ✓
- [ ] `docs/broker_info.txt` di-push
- [ ] Sejarah M5 dimuat turun
- [ ] Notifikasi phone berjaya diuji
- [ ] Soalan terbuka `docs/PLAN.md` §0.3 dijawab
