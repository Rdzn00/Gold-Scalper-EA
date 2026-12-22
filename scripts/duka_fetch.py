#!/usr/bin/env python3
"""
duka_fetch.py - download Dukascopy XAUUSD M1 candles and write MT5-ready CSVs.

Why: the broker's own history starts 2025-01-02 (18 months). Setups are researched
on years the project has never looked at (default 2015-2024), imported into MT5 as
a custom symbol with the script GS_ImportDuka.

Source: https://datafeed.dukascopy.com/datafeed/XAUUSD/YYYY/MM/DD/{BID,ASK}_candles_min_1.bi5
  - one LZMA file per UTC day and side, month is 0-based
  - 24-byte big-endian records: uint32 seconds-from-midnight, open, close, low, high
    (price x 1000), float32 volume
  - closed market periods are flat candles with volume 0 -> dropped

Output: one CSV per year of SERVER time, rows
  YYYY.MM.DD HH:MM,open,high,low,close,tick_volume,spread_points
Server time = UTC + offset (+1h while US DST is active), the same rule as the EA's
Sessions.mqh (BrokerGMTOffset + AutoDST).

Downloads run in parallel (--workers) and are cached (resumable): run it again
after an interruption, already downloaded days are skipped.
Standard library only.
"""
import argparse
import concurrent.futures
import calendar
import datetime as dt
import lzma
import os
import struct
import sys
import time
import urllib.error
import urllib.request

URL = "https://datafeed.dukascopy.com/datafeed/{sym}/{y:04d}/{m:02d}/{d:02d}/{side}_candles_min_1.bi5"
PRICE_SCALE = 1000.0
UA = "Mozilla/5.0 (X11; Linux x86_64) duka-fetch"


def nth_sunday(year, month, n):
    first_dow = calendar.weekday(year, month, 1)        # Monday = 0
    first_sun = 1 + (6 - first_dow) % 7
    return first_sun + 7 * (n - 1)


def is_us_dst(utc):
    """2nd Sunday of March 07:00 UTC until 1st Sunday of November 06:00 UTC."""
    y = utc.year
    start = dt.datetime(y, 3, nth_sunday(y, 3, 2), 7)
    end = dt.datetime(y, 11, nth_sunday(y, 11, 1), 6)
    return start <= utc < end


def to_server(utc, offset, auto_dst):
    return utc + dt.timedelta(hours=offset + (1 if auto_dst and is_us_dst(utc) else 0))


def fetch(url, path, pause, retries=10):
    """Download url to path (cached). Returns raw bytes (b'' = no data that day)."""
    if os.path.exists(path):
        with open(path, "rb") as f:
            return f.read()
    delay = 1.0
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=60) as r:
                data = r.read()
            break
        except urllib.error.HTTPError as e:
            if e.code == 404:
                data = b""
                break
            if e.code in (408, 425, 429, 500, 502, 503, 504) and attempt < retries - 1:
                time.sleep(delay)
                delay = min(delay * 2, 30)
                continue
            raise
        except (urllib.error.URLError, TimeoutError, ConnectionError, OSError):
            if attempt < retries - 1:
                time.sleep(delay)
                delay = min(delay * 2, 30)
                continue
            raise
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".part"
    with open(tmp, "wb") as f:
        f.write(data)
    os.replace(tmp, path)
    time.sleep(pause)
    return data


def parse(raw):
    """{seconds: (open, close, low, high, volume)} for candles with volume > 0."""
    if not raw:
        return {}
    data = lzma.decompress(raw)
    out = {}
    for i in range(0, len(data) - len(data) % 24, 24):
        sec, o, c, lo, hi, vol = struct.unpack(">5If", data[i:i + 24])
        if vol > 0:
            out[sec] = (o / PRICE_SCALE, c / PRICE_SCALE, lo / PRICE_SCALE, hi / PRICE_SCALE, vol)
    return out


def main():
    default_out = os.path.expanduser(
        "~/.mt5/drive_c/Program Files/MetaTrader 5/MQL5/Files/GoldScalper/duka")
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--from", dest="date_from", default="2015-01-01", help="first UTC day (YYYY-MM-DD)")
    ap.add_argument("--to", dest="date_to", default="2024-12-31", help="last UTC day (YYYY-MM-DD)")
    ap.add_argument("--symbol", default="XAUUSD")
    ap.add_argument("--offset", type=int, default=2, help="broker GMT offset outside DST (EA: BrokerGMTOffset)")
    ap.add_argument("--no-dst", action="store_true", help="no +1h during US DST (EA: AutoDST = false)")
    ap.add_argument("--point", type=float, default=0.01, help="broker point size, for spread in points")
    ap.add_argument("--fixed-spread", type=int, default=0,
                    help="use this spread (points) on every bar instead of Dukascopy ask-bid; 0 = real")
    ap.add_argument("--pause", type=float, default=0.2, help="seconds each worker waits after a download")
    ap.add_argument("--workers", type=int, default=12, help="parallel downloads (1-16)")
    ap.add_argument("--out", default=default_out, help="output folder (MQL5/Files/GoldScalper/duka)")
    ap.add_argument("--cache", default=None, help="raw .bi5 cache folder (default: <out>/cache)")
    args = ap.parse_args()

    d0 = dt.date.fromisoformat(args.date_from)
    d1 = dt.date.fromisoformat(args.date_to)
    cache = args.cache or os.path.join(args.out, "cache")
    os.makedirs(args.out, exist_ok=True)
    need_ask = args.fixed_spread <= 0

    days = (d1 - d0).days + 1
    sides = ("BID", "ASK") if need_ask else ("BID",)

    def job(day, side):
        url = URL.format(sym=args.symbol, y=day.year, m=day.month - 1, d=day.day, side=side)
        path = os.path.join(cache, args.symbol, f"{day:%Y}", f"{day:%m}", f"{day:%d}_{side}.bi5")
        return url, path

    #--- 1. Download everything missing, in parallel (Saturdays: market closed all UTC day).
    todo = []
    for i in range(days):
        day = d0 + dt.timedelta(days=i)
        if day.weekday() == 5:
            continue
        for side in sides:
            url, path = job(day, side)
            if not os.path.exists(path):
                todo.append((url, path))
    total = len(todo)
    print(f"{days} days, {total} file(s) to download ({args.workers} workers)")
    t_start = time.time()
    done = 0
    failed = 0
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, min(16, args.workers))) as ex:
        futs = [ex.submit(fetch, url, path, args.pause) for url, path in todo]
        for fut in concurrent.futures.as_completed(futs):
            done += 1
            try:
                fut.result()
            except Exception as e:   # keep going; a re-run retries the missing files
                failed += 1
                if failed <= 5:
                    print(f"\n  failed: {e}")
            if done % 25 == 0 or done == total:
                el = time.time() - t_start
                eta = el / done * (total - done)
                sys.stdout.write(f"\r{done}/{total} files  failed {failed}  elapsed {el/60:.1f} min  eta {eta/60:.1f} min   ")
                sys.stdout.flush()
    print()
    if failed:
        print(f"{failed} file(s) failed - run the same command again to fetch them, then the CSVs are written.")
        return

    #--- 2. Build the CSVs from the cache.
    rows_by_year = {}
    for i in range(days):
        day = d0 + dt.timedelta(days=i)
        if day.weekday() != 5:
            parts = {}
            for side in sides:
                url, path = job(day, side)
                parts[side] = parse(fetch(url, path, 0))
            bid = parts["BID"]
            ask = parts.get("ASK", {})
            base = dt.datetime(day.year, day.month, day.day)
            for sec in sorted(bid):
                o, c, lo, hi, vol = bid[sec]
                if need_ask:
                    a = ask.get(sec)
                    spread = round((a[1] - c) / args.point) if a else None
                    if spread is None or spread <= 0:
                        spread = None
                else:
                    spread = args.fixed_spread
                srv = to_server(base + dt.timedelta(seconds=sec), args.offset, not args.no_dst)
                rows_by_year.setdefault(srv.year, []).append(
                    (srv, o, hi, lo, c, max(1, int(round(vol * 1000))), spread))

    for year in sorted(rows_by_year):
        rows = rows_by_year[year]
        rows.sort(key=lambda r: r[0])
        # Bars without an ask candle take the last known spread (else 30 points).
        last = args.fixed_spread if args.fixed_spread > 0 else 30
        out = os.path.join(args.out, f"{args.symbol}_duk_M1_{year}.csv")
        prev = None
        kept = 0
        with open(out, "w", newline="") as f:
            for srv, o, hi, lo, c, vol, spread in rows:
                if srv == prev:
                    continue
                prev = srv
                if spread is None:
                    spread = last
                last = spread
                f.write(f"{srv:%Y.%m.%d %H:%M},{o:.3f},{hi:.3f},{lo:.3f},{c:.3f},{vol},{spread}\n")
                kept += 1
        print(f"{out}: {kept} M1 bars")
    print("Done. Next: run the MT5 script GS_ImportDuka (Navigator -> Scripts -> GoldScalper).")


if __name__ == "__main__":
    main()
