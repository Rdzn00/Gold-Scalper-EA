# Pusingan H — Setup E: mean reversion Asia (XAUUSD.duk)

Strategy Tester: GoldScalperEA, **XAUUSD.duk**, **M5**, **2015.01.01 – 2022.12.31**, model **1 minute OHLC**,
deposit 2000, tidak visual. Mode = **ALERT_ONLY**. Tester: open test trades automatically = **false**.
Semua test: Setup A, B, C, D = **false**, **Detect, draw and alert Setup E = true**. Input Setup E lain kekal default.

| Test | Bands: standard deviations | SL distance (x ATR M5) | Skip when H1 is far from its EMA50 |
|---|---|---|---|
| H1 | 2.0 | 1.5 | false |
| H2 | **2.5** | 1.5 | false |
| H3 | 2.0 | 1.5 | **true** |
| H4 | 2.0 | **2.5** | false |

Selepas keempat-empat siap:
```bash
cd ~/.mt5/drive_c/Program\ Files/MetaTrader\ 5/Tester
iconv -f UTF-16LE -t UTF-8 "$(ls -t Agent-*/logs/*.log | head -1)" | grep "Setup E funnel\|Setup E diag" | tail -8
```

**Lulus** (dipra-daftar dalam PLAN.md): ≥300 trade, PF ≥1.2 dan ≥0.1R/trade selepas spread,
positif ≥5/8 tahun, dan R bersih > 0 bila kos +15 points ("stressed").
