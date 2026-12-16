//+------------------------------------------------------------------+
//| Common.mqh — shared enums, hard limits and helpers               |
//| Gold Scalper Toolkit                                             |
//+------------------------------------------------------------------+
#ifndef GS_COMMON_MQH
#define GS_COMMON_MQH

//--- Hard safety limits. These are code constants, NOT inputs.
#define GS_HARD_MAX_RISK_PCT   2.0      // max risk per trade, % of balance
#define GS_OBJ_PREFIX          "GS_"    // chart object prefix

//--- Operating mode. Default must stay ALERT_ONLY (CLAUDE.md rule 1).
enum ENUM_GS_MODE
  {
   GS_MODE_ALERT_ONLY = 0, // ALERT_ONLY (no orders from setups)
   GS_MODE_SEMI       = 1, // SEMI (owner clicks to take setup)
   GS_MODE_AUTO       = 2  // AUTO (tester / demo only)
  };

//--- How the manual buttons pick the stop loss.
enum ENUM_GS_MANUAL_SL
  {
   GS_MANUAL_SL_SWING = 0, // Nearest swing (ATR fallback)
   GS_MANUAL_SL_ATR   = 1  // ATR x ManualSL_ATR
  };

//--- Gatekeeper check states.
enum ENUM_GS_CHECK
  {
   GS_CHECK_OK   = 0,
   GS_CHECK_FAIL = 1,
   GS_CHECK_WARN = 2    // informational, does not block
  };

string GsModeName(const ENUM_GS_MODE mode)
  {
   switch(mode)
     {
      case GS_MODE_SEMI: return "SEMI";
      case GS_MODE_AUTO: return "AUTO";
      default:           return "ALERT_ONLY";
     }
  }

//--- Terminal global-variable key, scoped to the trading account.
//    Global variables survive terminal restarts (SPEC §7).
string GsGvKey(const string what, const long id = 0)
  {
   string key = "GS_" + IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN)) + "_" + what;
   if(id != 0)
      key += "_" + IntegerToString(id);
   return key;
  }

string GsGvPrefix()
  {
   return "GS_" + IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN)) + "_";
  }

bool GsGvFlag(const string what, const long id)
  {
   const string key = GsGvKey(what, id);
   return GlobalVariableCheck(key) && GlobalVariableGet(key) != 0.0;
  }

void GsGvSetFlag(const string what, const long id)
  {
   GlobalVariableSet(GsGvKey(what, id), 1.0);
  }

//--- Round a price to the symbol tick size.
double GsNormalizePrice(const string symbol, const double price)
  {
   const double tick = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
   const int digits  = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   if(tick <= 0.0)
      return NormalizeDouble(price, digits);
   return NormalizeDouble(MathRound(price / tick) * tick, digits);
  }

//--- Number of decimals implied by a volume step (0.01 -> 2).
int GsStepDigits(const double step)
  {
   int d = 0;
   double s = step;
   while(d < 8 && MathAbs(s - MathRound(s)) > 1e-9)
     {
      s *= 10.0;
      d++;
     }
   return d;
  }

//--- Format money with thousands separators: 2000.5 -> "2,000.50".
string GsMoney(const double v)
  {
   string s = DoubleToString(MathAbs(v), 2);
   const int dot = StringFind(s, ".");
   string intPart = StringSubstr(s, 0, dot);
   const string frac = StringSubstr(s, dot);
   string out = "";
   const int n = StringLen(intPart);
   for(int i = 0; i < n; i++)
     {
      out += StringSubstr(intPart, i, 1);
      const int left = n - i - 1;
      if(left > 0 && left % 3 == 0)
         out += ",";
     }
   return (v < 0 ? "-" : "") + out + frac;
  }

#endif // GS_COMMON_MQH
