#!/usr/bin/env python3
"""
journal_report.py - weekly review of the Gold Scalper journal (SPEC Phase 4).

Reads MQL5/Files/GoldScalper/journal.csv (written by the EA) and prints a report:
  1. Result     trades, win rate, net money, R, profit factor, streaks, drawdown
  2. Discipline trades taken against a Gatekeeper warning, after a LOCK the same
                day, without SL, outside the EA, above the risk limit; skips, locks
  3. Breakdown  by session, hour (display time), weekday, direction, source
  4. Trade list
and saves the same report as Markdown next to the journal (reports/ folder).

A trade = all journal rows with the same position_id:
  OPEN gives source, direction, Gatekeeper state, risk money, balance, SL;
  PARTIAL + CLOSE rows give the money result. R = total money / risk money.
For trades opened outside the EA (no risk money in the journal) the risk is
estimated from lot x |price - SL| x money-per-lot-per-price-unit, learned from the
EA's own OPEN rows (fallback --contract, 100 = 1 lot moves 100 USD per 1.00).

Times in the journal are broker server time (GMT+offset, +1h in US DST, like the
EA). The report shows them in --display-offset (8 = Malaysia).

Standard library only.
"""
import argparse
import csv
import datetime as dt
import os
import statistics
import sys
from collections import OrderedDict, defaultdict

DEFAULT_JOURNAL = os.path.expanduser(
    "~/.mt5/drive_c/Program Files/MetaTrader 5/MQL5/Files/GoldScalper/journal.csv")
WEEKDAYS = ["Isnin", "Selasa", "Rabu", "Khamis", "Jumaat", "Sabtu", "Ahad"]


# ---------------------------------------------------------------- time helpers
def nth_sunday(year, month, n):
    first = dt.date(year, month, 1).weekday()          # Monday = 0
    return 1 + (6 - first) % 7 + 7 * (n - 1)


def is_us_dst(utc):
    y = utc.year
    start = dt.datetime(y, 3, nth_sunday(y, 3, 2), 7)
    end = dt.datetime(y, 11, nth_sunday(y, 11, 1), 6)
    return start <= utc < end


def server_to_display(t, broker_offset, auto_dst, display_offset):
    """Server time -> display time (same rule as Sessions.mqh)."""
    approx_utc = t - dt.timedelta(hours=broker_offset)
    off = broker_offset + (1 if auto_dst and is_us_dst(approx_utc) else 0)
    return t - dt.timedelta(hours=off) + dt.timedelta(hours=display_offset)


# ---------------------------------------------------------------- parsing
def fnum(s, default=0.0):
    try:
        return float(s)
    except (TypeError, ValueError):
        return default


def read_journal(path):
    rows = []
    with open(path, newline="", encoding="utf-8", errors="replace") as f:
        for r in csv.DictReader(f):
            try:
                r["_t"] = dt.datetime.strptime(r["time_server"].strip(), "%Y.%m.%d %H:%M:%S")
            except (KeyError, ValueError):
                continue
            rows.append(r)
    rows.sort(key=lambda r: r["_t"])
    return rows


def learn_contract(rows, fallback):
    """Money per 1.00 price move per 1 lot, from the EA's OPEN rows."""
    ks = []
    for r in rows:
        if r.get("event") != "OPEN":
            continue
        lot, price, sl, risk = fnum(r["lot"]), fnum(r["price"]), fnum(r["sl"]), fnum(r["risk_money"])
        dist = abs(price - sl)
        if lot > 0 and dist > 0 and risk > 0 and sl > 0:
            ks.append(risk / (lot * dist))
    return statistics.median(ks) if ks else fallback


def build_trades(rows, contract):
    trades = OrderedDict()
    for r in rows:
        ev = r.get("event", "")
        pid = r.get("position_id", "0")
        if ev == "OPEN":
            lot, price, sl = fnum(r["lot"]), fnum(r["price"]), fnum(r["sl"])
            risk = fnum(r["risk_money"])
            estimated = False
            if risk <= 0 and sl > 0 and lot > 0:
                risk = lot * abs(price - sl) * contract
                estimated = True
            trades[pid] = {
                "id": pid, "open": r["_t"], "close": None, "source": r.get("source", ""),
                "dir": r.get("direction", ""), "lot": lot, "price": price, "sl": sl,
                "risk": risk, "risk_est": estimated, "balance": fnum(r.get("balance")),
                "gk_ok": r.get("gatekeeper_ok", "1") == "1", "gk_failed": r.get("gatekeeper_failed", ""),
                "session": r.get("session", ""), "pl": 0.0, "closed": False, "note": r.get("note", ""),
                "exit": "",
            }
        elif ev in ("PARTIAL", "CLOSE"):
            t = trades.get(pid)
            if t is None:   # opened before the journal / period start: keep the money, no details
                t = trades[pid] = {
                    "id": pid, "open": None, "close": None, "source": "?", "dir": r.get("direction", ""),
                    "lot": 0.0, "price": 0.0, "sl": 0.0, "risk": fnum(r.get("risk_money")), "risk_est": False,
                    "balance": 0.0, "gk_ok": True, "gk_failed": "", "session": "", "pl": 0.0,
                    "closed": False, "note": "", "exit": "",
                }
            t["pl"] += fnum(r["pl_money"])
            if t["risk"] <= 0:
                t["risk"] = fnum(r.get("risk_money"))
            if ev == "CLOSE":
                t["closed"] = True
                t["close"] = r["_t"]
                t["exit"] = r.get("note", "")
    for t in trades.values():
        t["r"] = t["pl"] / t["risk"] if t["risk"] > 0 else None
        t["no_sl"] = t["open"] is not None and t["sl"] <= 0
    return list(trades.values())


# ---------------------------------------------------------------- stats
def outcome(t, be_money):
    if t["pl"] > be_money:
        return "win"
    if t["pl"] < -be_money:
        return "loss"
    return "be"


def summary(trades, be_money):
    s = {"n": len(trades), "win": 0, "loss": 0, "be": 0, "net": 0.0, "gross_win": 0.0, "gross_loss": 0.0,
         "r_sum": 0.0, "r_n": 0, "best": None, "worst": None, "max_losing": 0, "max_dd": 0.0}
    run = 0
    eq = peak = 0.0
    for t in sorted(trades, key=lambda x: x["close"] or x["open"] or dt.datetime.min):
        o = outcome(t, be_money)
        s[o] += 1
        s["net"] += t["pl"]
        if t["pl"] > 0:
            s["gross_win"] += t["pl"]
        else:
            s["gross_loss"] -= t["pl"]
        if t["r"] is not None:
            s["r_sum"] += t["r"]
            s["r_n"] += 1
        if s["best"] is None or t["pl"] > s["best"]["pl"]:
            s["best"] = t
        if s["worst"] is None or t["pl"] < s["worst"]["pl"]:
            s["worst"] = t
        run = run + 1 if o == "loss" else 0
        s["max_losing"] = max(s["max_losing"], run)
        eq += t["pl"]
        peak = max(peak, eq)
        s["max_dd"] = max(s["max_dd"], peak - eq)
    decided = s["win"] + s["loss"]
    s["winrate"] = 100.0 * s["win"] / decided if decided else 0.0
    s["pf"] = s["gross_win"] / s["gross_loss"] if s["gross_loss"] > 0 else None
    s["avg_r"] = s["r_sum"] / s["r_n"] if s["r_n"] else None
    return s


def money(v, ccy="$"):
    return f"{'-' if v < 0 else '+'}{ccy}{abs(v):,.2f}"


def rtxt(v):
    return "-" if v is None else f"{v:+.2f}R"


# ---------------------------------------------------------------- report
class Out:
    def __init__(self):
        self.lines = []

    def __call__(self, s=""):
        self.lines.append(s)

    def table(self, head, rows):
        self(" | ".join(head))
        self(" | ".join("---" for _ in head))
        for r in rows:
            self(" | ".join(str(c) for c in r))
        self()


def group_rows(trades, keyfn, order=None, be_money=0.0):
    g = defaultdict(list)
    for t in trades:
        g[keyfn(t)].append(t)
    keys = order if order else sorted(g)
    rows = []
    for k in keys:
        if k not in g:
            continue
        s = summary(g[k], be_money)
        rows.append([k, s["n"], f"{s['winrate']:.0f}%", money(s["net"]), rtxt(s["avg_r"])])
    return rows


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--journal", default=DEFAULT_JOURNAL, help="path of journal.csv")
    ap.add_argument("--days", type=int, default=7, help="last N days (default 7, by display time)")
    ap.add_argument("--from", dest="date_from", help="first day YYYY-MM-DD (display time), overrides --days")
    ap.add_argument("--to", dest="date_to", help="last day YYYY-MM-DD (display time)")
    ap.add_argument("--all", action="store_true", help="whole journal")
    ap.add_argument("--broker-offset", type=int, default=2, help="broker GMT offset outside DST (EA BrokerGMTOffset)")
    ap.add_argument("--no-dst", action="store_true", help="broker has no +1h in US DST (EA AutoDST = false)")
    ap.add_argument("--display-offset", type=int, default=8, help="show times in this GMT offset (8 = MYT)")
    ap.add_argument("--max-risk-pct", type=float, default=1.0, help="your planned risk per trade (%%); above = flagged")
    ap.add_argument("--be-money", type=float, default=0.50, help="|P/L| up to this counts as breakeven")
    ap.add_argument("--contract", type=float, default=100.0,
                    help="money per 1.00 price move per lot, when it cannot be learned from the journal")
    ap.add_argument("--out", help="Markdown file to write (default: <journal folder>/reports/report_<to>.md)")
    ap.add_argument("--no-save", action="store_true", help="print only")
    a = ap.parse_args()

    if not os.path.exists(a.journal):
        sys.exit(f"Journal not found: {a.journal}\n(The EA writes it after the first trade, skip or lock.)")
    rows = read_journal(a.journal)
    if not rows:
        sys.exit("The journal has no rows yet.")

    disp = lambda t: server_to_display(t, a.broker_offset, not a.no_dst, a.display_offset)
    for r in rows:
        r["_d"] = disp(r["_t"])

    last_day = max(r["_d"] for r in rows).date()
    d1 = dt.date.fromisoformat(a.date_to) if a.date_to else (last_day if a.all else dt.date.today())
    if a.all:
        d0 = min(r["_d"] for r in rows).date()
    elif a.date_from:
        d0 = dt.date.fromisoformat(a.date_from)
    else:
        d0 = d1 - dt.timedelta(days=a.days - 1)
    in_period = lambda d: d is not None and d0 <= d.date() <= d1

    contract = learn_contract(rows, a.contract)
    all_trades = build_trades(rows, contract)
    for t in all_trades:
        t["open_d"] = disp(t["open"]) if t["open"] else None
        t["close_d"] = disp(t["close"]) if t["close"] else None
    # A trade belongs to the period of its close (open if still open).
    trades = [t for t in all_trades if in_period(t["close_d"] if t["closed"] else t["open_d"])]
    closed = [t for t in trades if t["closed"]]
    still_open = [t for t in trades if not t["closed"]]
    prow = [r for r in rows if in_period(r["_d"])]

    o = Out()
    o(f"# Laporan jurnal Gold Scalper: {d0:%d/%m/%Y} - {d1:%d/%m/%Y}")
    o()
    o(f"Waktu dipapar dalam GMT{a.display_offset:+d}. Fail: `{a.journal}`")
    o()

    # 1. Result
    s = summary(closed, a.be_money)
    o("## 1. Keputusan")
    o()
    if not closed:
        o("Tiada trade ditutup dalam tempoh ini.")
        o()
    else:
        o.table(["Perkara", "Nilai"], [
            ["Trade ditutup", f"{s['n']} (menang {s['win']}, kalah {s['loss']}, BE {s['be']})"],
            ["Win rate (tanpa BE)", f"{s['winrate']:.0f}%"],
            ["Untung / rugi bersih", money(s["net"])],
            ["Jumlah R / purata R", f"{s['r_sum']:+.2f}R / {rtxt(s['avg_r'])}"],
            ["Profit factor", "-" if s["pf"] is None else f"{s['pf']:.2f}"],
            ["Trade terbaik", f"{money(s['best']['pl'])} ({rtxt(s['best']['r'])})"],
            ["Trade terburuk", f"{money(s['worst']['pl'])} ({rtxt(s['worst']['r'])})"],
            ["Kalah berturut-turut (maks)", s["max_losing"]],
            ["Drawdown maks (dalam tempoh)", money(-s["max_dd"])],
        ])
    if still_open:
        o(f"Masih terbuka: {len(still_open)} trade (tak dikira di atas).")
        o()

    # 2. Discipline
    o("## 2. Disiplin")
    o()
    opened = [t for t in trades if t["open"] is not None]
    # Gatekeeper days are broker server days: compare in server time.
    lock_time = {}
    for r in rows:
        if r.get("event") == "LOCK":
            lock_time.setdefault(r["_t"].date(), r["_t"])
    gk_warn = [t for t in opened if not t["gk_ok"]]
    after_lock = [t for t in opened if t["open"].date() in lock_time and t["open"] >= lock_time[t["open"].date()]]
    no_sl = [t for t in opened if t["no_sl"]]
    external = [t for t in opened if t["source"] == "EXTERNAL"]
    over_risk = [t for t in opened if t["balance"] > 0 and t["risk"] > 0
                 and 100.0 * t["risk"] / t["balance"] > a.max_risk_pct + 0.05]
    breaks = {id(t) for t in gk_warn + after_lock + no_sl + over_risk}
    clean = [t for t in opened if id(t) not in breaks]
    pct = 100.0 * len(clean) / len(opened) if opened else 100.0
    skips = [r for r in prow if r.get("event") == "SKIP"]
    locks = [r for r in prow if r.get("event") == "LOCK"]

    def res(ts):
        cl = [t for t in ts if t["closed"]]
        if not cl:
            return "-"
        ss = summary(cl, a.be_money)
        return f"{money(ss['net'])}, {rtxt(ss['avg_r'])}"

    o(f"**Ikut peraturan: {len(clean)}/{len(opened)} trade ({pct:.0f}%)**")
    o()
    o.table(["Perkara", "Bil.", "Hasil (bersih, purata R)"], [
        ["Masuk walaupun Gatekeeper beri amaran", len(gk_warn), res(gk_warn)],
        ["Masuk selepas Gatekeeper LOCK hari yang sama", len(after_lock), res(after_lock)],
        ["Trade tanpa SL", len(no_sl), res(no_sl)],
        [f"Risiko melebihi {a.max_risk_pct:.1f}% baki", len(over_risk), res(over_risk)],
        ["Trade di luar EA (EXTERNAL)", len(external), res(external)],
        ["Trade ikut peraturan", len(clean), res(clean)],
        ["Order dibatalkan / ditolak (SKIP)", len(skips), "-"],
        ["Gatekeeper LOCK", len(locks), "-"],
    ])
    if gk_warn:
        why = defaultdict(int)
        for t in gk_warn:
            for part in (t["gk_failed"] or "?").split(";"):
                why[part.strip() or "?"] += 1
        o("Amaran Gatekeeper yang diabaikan: " + ", ".join(f"{k} ({v})" for k, v in sorted(why.items(), key=lambda x: -x[1])))
        o()
    if skips:
        why = defaultdict(int)
        for r in skips:
            why[(r.get("note") or "?")[:60]] += 1
        o("Sebab SKIP teratas: " + "; ".join(f"{k} ({v})" for k, v in sorted(why.items(), key=lambda x: -x[1])[:5]))
        o()
    if any(t["risk_est"] for t in opened):
        o(f"Nota: risiko trade luar EA dianggar dari SL ({contract:g} setiap 1.00 setiap lot).")
        o()

    # 3. Breakdown
    if closed:
        o("## 3. Pecahan (trade ditutup)")
        o()
        o("### Ikut sesi")
        o()
        o.table(["Sesi", "Trade", "Win", "Bersih", "Purata R"], group_rows(closed, lambda t: t["session"] or "?", be_money=a.be_money))
        o(f"### Ikut jam buka (GMT{a.display_offset:+d})")
        o()
        o.table(["Jam", "Trade", "Win", "Bersih", "Purata R"],
                group_rows([t for t in closed if t["open_d"]], lambda t: f"{t['open_d'].hour:02d}:00", be_money=a.be_money))
        o("### Ikut hari")
        o()
        o.table(["Hari", "Trade", "Win", "Bersih", "Purata R"],
                group_rows([t for t in closed if t["open_d"]], lambda t: WEEKDAYS[t["open_d"].weekday()],
                           order=WEEKDAYS, be_money=a.be_money))
        o("### Ikut arah dan sumber")
        o()
        o.table(["Arah", "Trade", "Win", "Bersih", "Purata R"], group_rows(closed, lambda t: t["dir"] or "?", be_money=a.be_money))
        o.table(["Sumber", "Trade", "Win", "Bersih", "Purata R"], group_rows(closed, lambda t: t["source"] or "?", be_money=a.be_money))

    # 4. Trade list
    o("## 4. Senarai trade")
    o()
    lst = []
    for t in sorted(trades, key=lambda x: x["open_d"] or x["close_d"] or dt.datetime.min):
        flags = []
        if not t["gk_ok"]:
            flags.append("amaran GK")
        if t in after_lock:
            flags.append("selepas LOCK")
        if t["no_sl"]:
            flags.append("TANPA SL")
        if t in over_risk:
            flags.append("risiko tinggi")
        lst.append([
            t["open_d"].strftime("%d/%m %H:%M") if t["open_d"] else "?",
            t["source"], t["dir"], f"{t['lot']:.2f}" if t["lot"] else "-",
            money(t["pl"]) if t["closed"] else "terbuka", rtxt(t["r"]) if t["closed"] else "-",
            (t["exit"] or "").replace("DEAL_REASON_", ""), ", ".join(flags) or "OK",
        ])
    if lst:
        o.table(["Buka", "Sumber", "Arah", "Lot", "Hasil", "R", "Tutup oleh", "Disiplin"], lst)
    else:
        o("Tiada trade.")
        o()

    text = "\n".join(o.lines)
    print(text)
    if not a.no_save:
        out = a.out or os.path.join(os.path.dirname(os.path.abspath(a.journal)), "reports", f"report_{d1:%Y-%m-%d}.md")
        os.makedirs(os.path.dirname(out), exist_ok=True)
        with open(out, "w", encoding="utf-8") as f:
            f.write(text + "\n")
        print(f"\nDisimpan: {out}")


if __name__ == "__main__":
    main()
