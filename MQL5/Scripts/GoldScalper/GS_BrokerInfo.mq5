//+------------------------------------------------------------------+
//| GS_BrokerInfo.mq5                                                |
//| Phase 0 helper: dumps broker, account and symbol specs that the  |
//| Gold Scalper modules depend on (tick value, volume step, stops   |
//| level, server GMT offset, spread by hour, history depth).        |
//| Read-only: this script never sends any order.                    |
//| Output: Experts tab + MQL5/Files/GoldScalper/broker_info.txt     |
//+------------------------------------------------------------------+
#property copyright   "Gold Scalper EA"
#property version     "1.00"
#property description "Dump broker/symbol specs for Gold Scalper (read-only, no trading)."
#property strict
#property script_show_inputs

input group "Symbol"
input string InpSymbol      = "XAUUSD.vxc"; // Symbol to inspect
input group "Spread statistics"
input int    InpSpreadDays  = 20;           // Days of M5 history used for spread-by-hour
input group "Lot example"
input double InpRiskPercent = 1.0;          // Example risk % of balance
input double InpExampleSL   = 5.0;          // Example SL distance in PRICE units (e.g. 5.0 = $5 on gold)

string g_report = "";

//--- Append one line to the report and the Experts log.
void Out(const string line)
  {
   g_report += line + "\r\n";
   Print(line);
  }

//--- Format helpers.
string D(const double v, const int digits) { return DoubleToString(v, digits); }
string L(const long v)                     { return IntegerToString(v); }

//--- Decode the SYMBOL_FILLING_MODE bit flags.
string FillingToString(const long flags)
  {
   string s = "";
   if((flags & SYMBOL_FILLING_FOK) != 0) s += "FOK ";
   if((flags & SYMBOL_FILLING_IOC) != 0) s += "IOC ";
   if(s == "")                           s = "RETURN only ";
   return s + "(raw " + L(flags) + ")";
  }

//+------------------------------------------------------------------+
void OnStart()
  {
   const string sym = InpSymbol;
   if(!SymbolSelect(sym, true))
     {
      Print("GS_BrokerInfo: symbol not found in Market Watch: ", sym);
      return;
     }

   Out("==================== GOLD SCALPER — BROKER INFO ====================");
   Out("Generated (server time): " + TimeToString(TimeTradeServer(), TIME_DATE | TIME_SECONDS));
   Out("Terminal build:          " + L(TerminalInfoInteger(TERMINAL_BUILD)));

   //--- Account
   Out("");
   Out("---- ACCOUNT ----");
   const ENUM_ACCOUNT_TRADE_MODE accMode = (ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE);
   const double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   Out("Company:        " + AccountInfoString(ACCOUNT_COMPANY));
   Out("Server:         " + AccountInfoString(ACCOUNT_SERVER));
   Out("Trade mode:     " + EnumToString(accMode));
   Out("Currency:       " + AccountInfoString(ACCOUNT_CURRENCY));
   Out("Balance:        " + D(balance, 2));
   Out("Leverage:       1:" + L(AccountInfoInteger(ACCOUNT_LEVERAGE)));
   if(accMode == ACCOUNT_TRADE_MODE_REAL)
      Out("!! NOTE: this is a REAL account. Phase 1 testing must use a DEMO account.");

   //--- Server time vs GMT
   Out("");
   Out("---- SERVER TIME ----");
   const datetime serverNow = TimeTradeServer();
   const datetime gmtNow    = TimeGMT();
   const long     diffSec   = (long)serverNow - (long)gmtNow;
   const double   offsetH   = MathRound((double)diffSec / 1800.0) / 2.0; // nearest half hour
   Out("Server time:    " + TimeToString(serverNow, TIME_DATE | TIME_SECONDS));
   Out("GMT time:       " + TimeToString(gmtNow, TIME_DATE | TIME_SECONDS));
   Out("GMT offset now: " + D(offsetH, 1) + " h   <-- BrokerGMTOffset candidate");
   Out("(Depends on the laptop clock being correct. Many brokers switch +2/+3 with US/EU DST.)");

   //--- Symbol specification
   Out("");
   Out("---- SYMBOL " + sym + " ----");
   const long   digits    = SymbolInfoInteger(sym, SYMBOL_DIGITS);
   const double point     = SymbolInfoDouble(sym, SYMBOL_POINT);
   const double tickSize  = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   const double tickValue = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);
   const double tvProfit  = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE_PROFIT);
   const double tvLoss    = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE_LOSS);
   const double contract  = SymbolInfoDouble(sym, SYMBOL_TRADE_CONTRACT_SIZE);
   const double volMin    = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
   const double volMax    = SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX);
   const double volStep   = SymbolInfoDouble(sym, SYMBOL_VOLUME_STEP);
   const double volLimit  = SymbolInfoDouble(sym, SYMBOL_VOLUME_LIMIT);
   const long   stopsLvl  = SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL);
   const long   freezeLvl = SymbolInfoInteger(sym, SYMBOL_TRADE_FREEZE_LEVEL);
   const long   spreadNow = SymbolInfoInteger(sym, SYMBOL_SPREAD);
   const bool   spreadFlt = (bool)SymbolInfoInteger(sym, SYMBOL_SPREAD_FLOAT);

   Out("Description:    " + SymbolInfoString(sym, SYMBOL_DESCRIPTION));
   Out("Profit ccy:     " + SymbolInfoString(sym, SYMBOL_CURRENCY_PROFIT));
   Out("Margin ccy:     " + SymbolInfoString(sym, SYMBOL_CURRENCY_MARGIN));
   Out("Calc mode:      " + EnumToString((ENUM_SYMBOL_CALC_MODE)SymbolInfoInteger(sym, SYMBOL_TRADE_CALC_MODE)));
   Out("Trade mode:     " + EnumToString((ENUM_SYMBOL_TRADE_MODE)SymbolInfoInteger(sym, SYMBOL_TRADE_MODE)));
   Out("Execution:      " + EnumToString((ENUM_SYMBOL_TRADE_EXECUTION)SymbolInfoInteger(sym, SYMBOL_TRADE_EXEMODE)));
   Out("Filling:        " + FillingToString(SymbolInfoInteger(sym, SYMBOL_FILLING_MODE)));
   Out("Digits:         " + L(digits));
   Out("Point:          " + D(point, 8));
   Out("Contract size:  " + D(contract, 2));
   Out("Tick size:      " + D(tickSize, 8));
   Out("Tick value:     " + D(tickValue, 6) + "  (profit " + D(tvProfit, 6) + " / loss " + D(tvLoss, 6) + ")");
   Out("Volume min:     " + D(volMin, 2));
   Out("Volume max:     " + D(volMax, 2));
   Out("Volume step:    " + D(volStep, 2));
   Out("Volume limit:   " + D(volLimit, 2) + "  (0 = no limit)");
   Out("Stops level:    " + L(stopsLvl) + " points = " + D((double)stopsLvl * point, (int)digits) + " price");
   Out("Freeze level:   " + L(freezeLvl) + " points");
   Out("Spread now:     " + L(spreadNow) + " points = " + D((double)spreadNow * point, (int)digits) + " price" + (spreadFlt ? " (floating)" : " (fixed)"));
   Out("Swap long/short:" + D(SymbolInfoDouble(sym, SYMBOL_SWAP_LONG), 2) + " / " + D(SymbolInfoDouble(sym, SYMBOL_SWAP_SHORT), 2));

   //--- Derived values used by Risk.mqh
   Out("");
   Out("---- DERIVED (for Risk.mqh) ----");
   if(tickSize <= 0.0 || tickValue <= 0.0 || volStep <= 0.0)
     {
      Out("Cannot derive: tick size/value or volume step is zero (market closed or symbol not synced?).");
     }
   else
     {
      const double perPricePerLot = tickValue / tickSize;          // account ccy per 1.0 price move per 1 lot
      Out("Money per 1.0 price move, 1 lot:    " + D(perPricePerLot, 4) + " " + AccountInfoString(ACCOUNT_CURRENCY));
      Out("Money per 1.0 price move, min lot:  " + D(perPricePerLot * volMin, 4));
      Out("35 points of spread in price:       " + D(35.0 * point, (int)digits));

      const double riskMoney = balance * InpRiskPercent / 100.0;
      const double lossPerLot = InpExampleSL / tickSize * tickValue;
      double lot = 0.0;
      if(lossPerLot > 0.0)
         lot = MathFloor(riskMoney / lossPerLot / volStep) * volStep;
      Out("Example: risk " + D(InpRiskPercent, 2) + "% = " + D(riskMoney, 2) +
          ", SL " + D(InpExampleSL, 2) + " price -> lot " + D(lot, 2) +
          (lot < volMin ? "  (BELOW min lot -> trade would be skipped)" : ""));
     }

   //--- History depth
   Out("");
   Out("---- HISTORY (M5) ----");
   const long firstTerm = SeriesInfoInteger(sym, PERIOD_M5, SERIES_TERMINAL_FIRSTDATE);
   const long firstSrv  = SeriesInfoInteger(sym, PERIOD_M5, SERIES_SERVER_FIRSTDATE);
   Out("Bars in terminal:        " + L(Bars(sym, PERIOD_M5)));
   Out("First date in terminal:  " + (firstTerm > 0 ? TimeToString((datetime)firstTerm, TIME_DATE) : "unknown"));
   Out("First date on server:    " + (firstSrv > 0 ? TimeToString((datetime)firstSrv, TIME_DATE) : "unknown"));

   //--- Spread by server hour from M5 bar data
   Out("");
   Out("---- SPREAD BY SERVER HOUR (last " + L(InpSpreadDays) + " days, points) ----");
   MqlRates rates[];
   const int want   = MathMax(1, InpSpreadDays) * 288;
   const int copied = CopyRates(sym, PERIOD_M5, 0, want, rates);
   if(copied <= 0)
     {
      Out("No M5 data copied (error " + L(GetLastError()) + "). Open an M5 chart of the symbol and run again.");
     }
   else
     {
      double sum[24];
      long   cnt[24];
      long   mx[24];
      ArrayInitialize(sum, 0.0);
      ArrayInitialize(cnt, 0);
      ArrayInitialize(mx, 0);
      for(int i = 0; i < copied; i++)
        {
         MqlDateTime t;
         TimeToStruct(rates[i].time, t);
         const int h = t.hour;
         sum[h] += (double)rates[i].spread;
         cnt[h]++;
         if(rates[i].spread > mx[h]) mx[h] = rates[i].spread;
        }
      Out("Hour  Avg    Max    Bars");
      for(int h = 0; h < 24; h++)
        {
         if(cnt[h] == 0) continue;
         Out(StringFormat("%02d    %-6.1f %-6d %d", h, sum[h] / (double)cnt[h], (int)mx[h], (int)cnt[h]));
        }
      Out("(Bar spread is the minimum spread seen in each bar; real spikes can be higher.)");
     }

   //--- Save report
   const string path = "GoldScalper\\broker_info.txt";
   const int fh = FileOpen(path, FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(fh == INVALID_HANDLE)
     {
      Print("GS_BrokerInfo: cannot write ", path, " (error ", GetLastError(), ")");
      return;
     }
   FileWriteString(fh, g_report);
   FileClose(fh);
   Print("GS_BrokerInfo: report saved to MQL5\\Files\\", path);
  }
//+------------------------------------------------------------------+
