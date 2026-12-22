#!/usr/bin/env python3
"""Self-check for journal_report.py on a small made-up journal (run: python3 scripts/test_journal_report.py)."""
import os
import subprocess
import sys
import tempfile

HEAD = ("time_server,event,position_id,symbol,source,direction,lot,price,sl,tp,risk_money,pl_money,r_multiple,"
        "gatekeeper_ok,gatekeeper_failed,mode,session,balance,note\n")
ROWS = [
    # 1: manual BUY, Gatekeeper OK, partial + close = +30 on 20 risk (+1.5R)
    "2026.12.14 16:05:00,OPEN,1,XAUUSD.m,MANUAL,BUY,0.04,4300.00,4295.00,4310.00,20.00,0.00,0.00,1,,ALERT_ONLY,London,2000.00,SL swing",
    "2026.12.14 16:30:00,PARTIAL,1,XAUUSD.m,EA,BUY,0.02,4305.00,0.00,0.00,20.00,10.00,0.50,1,,ALERT_ONLY,London,2010.00,DEAL_REASON_EXPERT",
    "2026.12.14 17:10:00,CLOSE,1,XAUUSD.m,EA,BUY,0.02,4310.00,0.00,0.00,20.00,20.00,1.00,1,,ALERT_ONLY,London,2030.00,DEAL_REASON_TP",
    # 2: manual SELL against a Gatekeeper warning, loses 20 (-1R)
    "2026.12.15 22:40:00,OPEN,2,XAUUSD.m,MANUAL,SELL,0.04,4320.00,4325.00,4310.00,20.00,0.00,0.00,0,Berita USD;Spread,ALERT_ONLY,New York,2030.00,SL swing",
    "2026.12.15 22:55:00,CLOSE,2,XAUUSD.m,EA,SELL,0.04,4325.00,0.00,0.00,20.00,-20.00,-1.00,1,,ALERT_ONLY,New York,2010.00,DEAL_REASON_SL",
    # lock, then 3: external trade without SL after the lock, risk unknown, loses 15
    "2026.12.15 23:00:00,LOCK,0,XAUUSD.m,,,0.00,0.00,0.00,0.00,0.00,0.00,0.00,0,Max losses,ALERT_ONLY,New York,2010.00,locked",
    "2026.12.15 23:20:00,OPEN,3,XAUUSD.m,EXTERNAL,BUY,0.05,4326.00,0.00,0.00,0.00,0.00,0.00,0,Locked,ALERT_ONLY,New York,2010.00,trade luar EA TANPA SL",
    "2026.12.15 23:50:00,CLOSE,3,XAUUSD.m,EXTERNAL,BUY,0.05,4323.00,0.00,0.00,0.00,-15.00,0.00,1,,ALERT_ONLY,New York,1995.00,DEAL_REASON_CLIENT",
    # 4: setup trade at 2% risk (above a 1% plan), breakeven
    "2026.12.16 10:00:00,SKIP,0,XAUUSD.m,MANUAL,BUY,0.00,4330.00,4329.50,0.00,0.00,0.00,0.00,1,,ALERT_ONLY,Asia,1995.00,SL terlalu dekat",
    "2026.12.16 16:20:00,OPEN,4,XAUUSD.m,SETUP_B,BUY,0.08,4330.00,4325.00,4340.00,40.00,0.00,0.00,1,,SEMI,London,1995.00,SL setup ORB H",
    "2026.12.16 18:00:00,CLOSE,4,XAUUSD.m,EA,BUY,0.08,4330.10,0.00,0.00,40.00,0.20,0.01,1,,SEMI,London,1995.20,DEAL_REASON_SL (BE aktif)",
    # 5: external BUY with SL, risk learned from the EA rows (100 per 1.00 per lot): 0.02 x 5 x 100 = 10 -> +15 = +1.50R
    "2026.12.17 15:00:00,OPEN,5,XAUUSD.m,EXTERNAL,BUY,0.02,4340.00,4335.00,0.00,0.00,0.00,0.00,1,,SEMI,London,1995.20,trade luar EA",
    "2026.12.17 16:00:00,CLOSE,5,XAUUSD.m,EXTERNAL,BUY,0.02,4347.50,0.00,0.00,0.00,15.00,0.00,1,,SEMI,London,2010.20,DEAL_REASON_CLIENT",
]


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    with tempfile.TemporaryDirectory() as d:
        j = os.path.join(d, "journal.csv")
        with open(j, "w") as f:
            f.write(HEAD + "\n".join(ROWS) + "\n")
        out = subprocess.run([sys.executable, os.path.join(here, "journal_report.py"), "--journal", j, "--all",
                              "--out", os.path.join(d, "r.md")], capture_output=True, text=True)
        text = out.stdout
        checks = [
            ("exit 0", out.returncode == 0),
            ("5 closed (2 win, 2 loss, 1 BE)", "5 (menang 2, kalah 2, BE 1)" in text),
            ("net +10.20", "+$10.20" in text),
            ("win rate 50%", "Win rate (tanpa BE) | 50%" in text),
            ("trade 1 = +1.50R", "| +$30.00 | +1.50R | TP | OK" in text),
            ("external risk learned -> +1.50R", "EXTERNAL | BUY | 0.02 | +$15.00 | +1.50R" in text),
            ("no-SL trade has no R", "| -$15.00 | - | CLIENT |" in text),
            ("rules kept 2/5", "2/5 trade (40%)" in text),
            ("Gatekeeper warning counted", "Masuk walaupun Gatekeeper beri amaran | 2 |" in text),
            ("after LOCK counted", "Masuk selepas Gatekeeper LOCK hari yang sama | 1 |" in text),
            ("no SL counted", "Trade tanpa SL | 1 |" in text),
            ("over risk counted", "Risiko melebihi 1.0% baki | 1 |" in text),
            ("skip counted", "(SKIP) | 1 |" in text),
            ("lock counted", "Gatekeeper LOCK | 1 |" in text),
            ("MYT time 22:05 (server 16:05, GMT+2 winter)", "14/12 22:05" in text),
            ("estimate note shown", "dianggar dari SL (100 setiap 1.00" in text),
            ("report saved", os.path.exists(os.path.join(d, "r.md"))),
        ]
    bad = [n for n, ok in checks if not ok]
    for n, ok in checks:
        print(("PASS " if ok else "FAIL ") + n)
    if bad:
        print("\n--- report ---\n" + text + out.stderr)
        sys.exit(1)
    print(f"\n{len(checks)} PASS, 0 FAIL")


if __name__ == "__main__":
    main()
