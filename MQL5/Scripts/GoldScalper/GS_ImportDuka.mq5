//+------------------------------------------------------------------+
//| GS_ImportDuka.mq5 — import Dukascopy M1 history as a custom      |
//| symbol for research backtests (Gold Scalper Toolkit, Phase 3).   |
//|                                                                  |
//| 1. On the laptop: python3 scripts/duka_fetch.py                  |
//|    (writes MQL5/Files/GoldScalper/duka/XAUUSD_duk_M1_<year>.csv) |
//| 2. Run this script on an XAUUSD.m chart: it creates the custom   |
//|    symbol (contract specs copied from the chart symbol) and      |
//|    loads every year file it finds.                               |
//| 3. Strategy Tester: symbol = the custom symbol, model 1 minute   |
//|    OHLC. The bars carry Dukascopy's spread (or a fixed one).     |
//|                                                                  |
//| Rows: YYYY.MM.DD HH:MM,open,high,low,close,tick_volume,spread    |
//| in broker server time (duka_fetch.py converts from UTC).         |
//+------------------------------------------------------------------+
#property copyright "Gold Scalper Toolkit"
#property version   "1.00"
#property strict
#property script_show_inputs

input string InpCustomName = "XAUUSD.duk";                    // Custom symbol name
input string InpFilePrefix = "GoldScalper\\duka\\XAUUSD_duk_M1_"; // CSV prefix in MQL5\Files (+ year + .csv)
input int    InpYearFrom   = 2010;                            // First year to look for
input int    InpYearTo     = 2025;                            // Last year to look for
input bool   InpReplace    = true;                            // Delete the symbol's old bars first

//+------------------------------------------------------------------+
bool EnsureSymbol(const string name, const string origin)
  {
   bool custom = false;
   if(SymbolExist(name, custom))
     {
      if(!custom)
        {
         Print("GS_ImportDuka: ", name, " is a broker symbol, choose another name");
         return false;
        }
      return true;
     }
   if(!CustomSymbolCreate(name, "GoldScalper", origin))
     {
      PrintFormat("GS_ImportDuka: CustomSymbolCreate(%s from %s) failed, error %d", name, origin, GetLastError());
      return false;
     }
   CustomSymbolSetString(name, SYMBOL_DESCRIPTION, "XAUUSD Dukascopy M1 (research only)");
   CustomSymbolSetInteger(name, SYMBOL_SPREAD_FLOAT, 1);
   return true;
  }

//+------------------------------------------------------------------+
//| One CSV file -> CustomRatesUpdate in chunks. Returns bars loaded.|
//+------------------------------------------------------------------+
long ImportFile(const string name, const string file)
  {
   const int h = FileOpen(file, FILE_READ | FILE_TXT | FILE_ANSI | FILE_SHARE_READ);
   if(h == INVALID_HANDLE)
      return -1;
   MqlRates buf[];
   const int chunk = 50000;
   ArrayResize(buf, chunk);
   int n = 0;
   long total = 0;
   long bad = 0;
   string parts[];
   while(!FileIsEnding(h) && !IsStopped())
     {
      const string line = FileReadString(h);
      if(StringLen(line) < 20)
         continue;
      if(StringSplit(line, ',', parts) != 7)
        {
         bad++;
         continue;
        }
      MqlRates r;
      r.time        = StringToTime(parts[0]);
      r.open        = StringToDouble(parts[1]);
      r.high        = StringToDouble(parts[2]);
      r.low         = StringToDouble(parts[3]);
      r.close       = StringToDouble(parts[4]);
      r.tick_volume = StringToInteger(parts[5]);
      r.spread      = (int)StringToInteger(parts[6]);
      r.real_volume = 0;
      if(r.time <= 0 || r.low <= 0.0 || r.high < r.low)
        {
         bad++;
         continue;
        }
      buf[n++] = r;
      if(n == chunk)
        {
         if(CustomRatesUpdate(name, buf) < 0)
            PrintFormat("GS_ImportDuka: CustomRatesUpdate failed in %s, error %d", file, GetLastError());
         total += n;
         n = 0;
        }
     }
   FileClose(h);
   if(n > 0)
     {
      ArrayResize(buf, n);
      if(CustomRatesUpdate(name, buf) < 0)
         PrintFormat("GS_ImportDuka: CustomRatesUpdate failed in %s, error %d", file, GetLastError());
      total += n;
     }
   PrintFormat("GS_ImportDuka: %s -> %I64d bars%s", file, total, bad > 0 ? StringFormat(" (%I64d bad rows skipped)", bad) : "");
   return total;
  }

//+------------------------------------------------------------------+
void OnStart()
  {
   const string origin = _Symbol;
   if(!EnsureSymbol(InpCustomName, origin))
      return;
   if(InpReplace)
      CustomRatesDelete(InpCustomName, 0, LONG_MAX);

   long grand = 0;
   int files = 0;
   for(int y = InpYearFrom; y <= InpYearTo && !IsStopped(); y++)
     {
      const string file = InpFilePrefix + IntegerToString(y) + ".csv";
      if(!FileIsExist(file))
         continue;
      const long n = ImportFile(InpCustomName, file);
      if(n > 0)
        {
         grand += n;
         files++;
        }
     }
   if(files == 0)
     {
      Print("GS_ImportDuka: no CSV found as MQL5\\Files\\", InpFilePrefix, "<year>.csv - run scripts/duka_fetch.py first");
      return;
     }
   SymbolSelect(InpCustomName, true);
   const datetime d0 = (datetime)SeriesInfoInteger(InpCustomName, PERIOD_M1, SERIES_FIRSTDATE);
   const datetime d1 = (datetime)SeriesInfoInteger(InpCustomName, PERIOD_M1, SERIES_LASTBAR_DATE);
   const string span = d0 > 0 ? TimeToString(d0) + " .. " + TimeToString(d1) : "";
   PrintFormat("GS_ImportDuka: DONE - %s: %I64d M1 bars from %d file(s), contract specs from %s. %s",
               InpCustomName, grand, files, origin, span);
   Alert(StringFormat("GS_ImportDuka: %s ready (%I64d M1 bars). Choose it in the Strategy Tester.", InpCustomName, grand));
  }
//+------------------------------------------------------------------+
