//+------------------------------------------------------------------+
//| GoldScalperEA.mq5                                                |
//| Gold Scalper Toolkit — XAUUSD M5                                 |
//|                                                                  |
//| Phase 1: panel, manual BUY/SELL with auto SL + lot, Gatekeeper,  |
//| trade manager (BE / partial / trailing) and CSV journal.         |
//| Setups (Sweep, ORB) arrive in Phase 3; until then the EA never   |
//| opens a trade on its own, in any mode.                           |
//|                                                                  |
//| Safety rules (CLAUDE.md): default mode ALERT_ONLY; risk hard cap |
//| 2% in code; every order has a SL; no martingale/grid/averaging.  |
//+------------------------------------------------------------------+
#property copyright   "Gold Scalper EA"
#property version     "1.00"
#property description "Gold Scalper Toolkit - Phase 1 (manual trading with discipline)."
#property strict

#include <Trade/Trade.mqh>
#include <GoldScalper/Common.mqh>
#include <GoldScalper/Sessions.mqh>
#include <GoldScalper/Levels.mqh>
#include <GoldScalper/Risk.mqh>
#include <GoldScalper/Journal.mqh>
#include <GoldScalper/Gatekeeper.mqh>
#include <GoldScalper/TradeManager.mqh>
#include <GoldScalper/Panel.mqh>

//--- Inputs -----------------------------------------------------------
input group "Mode"
input ENUM_GS_MODE      InpMode              = GS_MODE_ALERT_ONLY; // Mode (default ALERT_ONLY)
input long              InpMagic             = 20261216;           // Magic number

input group "Risk"
input double            InpRiskPercent       = 1.0;    // Risk per trade % of balance (hard cap 2%)
input double            InpMaxLot            = 0.10;   // Max lot per trade

input group "Sessions (times in GMT)"
input int               InpBrokerGMTOffset   = 2;       // Broker GMT offset outside DST (hours)
input bool              InpAutoDST           = true;    // Auto +1h while US DST is active
input string            InpAsiaStartGMT      = "00:00"; // Asia range start (GMT)
input string            InpAsiaEndGMT        = "06:00"; // Asia range end (GMT)
input string            InpLondonStartGMT    = "07:00"; // London kill zone start (GMT)
input string            InpLondonEndGMT      = "10:00"; // London kill zone end (GMT)
input string            InpNYStartGMT        = "12:30"; // New York kill zone start (GMT)
input string            InpNYEndGMT          = "15:30"; // New York kill zone end (GMT)

input group "Gatekeeper"
input int               InpMaxTradesPerDay   = 3;      // Max trades per day
input int               InpMaxConsecLosses   = 2;      // Max consecutive losses -> lock until tomorrow
input double            InpDailyLossPct      = 3.0;    // Daily loss limit (% of start-of-day balance)
input double            InpDailyTargetMoney  = 0.0;    // Daily target in money (0 = OFF)
input int               InpMaxSpreadPoints   = 35;     // Max spread (points)
input bool              InpOnlyKillZone      = true;   // Entries only inside kill zones

input group "Trade manager"
input bool              InpUseBE             = true;   // Move SL to breakeven
input double            InpBE_AtR            = 1.0;    // Breakeven at +R
input bool              InpUsePartial        = true;   // Partial close at TP1
input double            InpPartialPct        = 50.0;   // Partial close %
input double            InpTP1_R             = 1.0;    // TP1 at +R
input bool              InpUseTrail          = true;   // ATR trailing after TP1
input double            InpTrailATR          = 1.5;    // Trailing distance (x ATR)
input int               InpTrailStepPoints   = 50;     // Trailing: min SL move per modify (points)

input group "Manual buttons"
input ENUM_GS_MANUAL_SL InpManualSLMode      = GS_MANUAL_SL_SWING; // Manual SL mode
input double            InpManualSL_ATR      = 1.5;    // ATR multiple for manual SL
input double            InpMinSL_ATR         = 0.5;    // Min SL distance (x ATR), 0 = off
input double            InpMinSL_Spread      = 3.0;    // Min SL distance (x spread), 0 = off
input int               InpSwingLen          = 3;      // Swing fractal length (bars each side)
input int               InpSwingLookback     = 100;    // Bars searched for a swing
input double            InpRR                = 2.0;    // TP = RR x SL distance
input bool              InpConfirmManual     = true;   // Confirm every manual order

input group "Panel & alerts"
input bool              InpShowPanel         = true;   // Show panel
input int               InpPanelX            = 10;     // Panel X (px)
input int               InpPanelY            = 25;     // Panel Y (px)
input bool              InpNotifyLock        = true;   // Alert + phone notification when Gatekeeper locks

input group "Strategy Tester only (mechanics test, NOT a strategy)"
input bool              InpTestEntries       = false;  // Tester: open test trades automatically (ignored live)
input int               InpTestEveryBars     = 6;      // Tester: try an entry every N bars (alternates BUY/SELL)

//--- Modules ----------------------------------------------------------
CTrade        g_trade;
CSessions     g_sessions;
CLevels       g_levels;
CRisk         g_risk;
CJournal      g_journal;
CGatekeeper   g_gate;
CTradeManager g_tm;
CPanel        g_panel;

//+------------------------------------------------------------------+
int OnInit()
  {
   string err;

   if(AccountInfoInteger(ACCOUNT_TRADE_MODE) == ACCOUNT_TRADE_MODE_REAL && InpMode == GS_MODE_AUTO)
     {
      Alert("GoldScalper: AUTO mode is not allowed on a REAL account (CLAUDE.md rule 4).");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(InpTestEntries && !MQLInfoInteger(MQL_TESTER))
      Print("GoldScalper: InpTestEntries works only in the Strategy Tester - ignored here.");
   if(_Period != PERIOD_M5)
      PrintFormat("GoldScalper: chart is %s; the toolkit is designed for M5.", EnumToString(_Period));

   if(!g_sessions.Init(InpBrokerGMTOffset, InpAutoDST, InpAsiaStartGMT, InpAsiaEndGMT,
                       InpLondonStartGMT, InpLondonEndGMT, InpNYStartGMT, InpNYEndGMT, err))
     {
      Alert("GoldScalper: " + err);
      return INIT_PARAMETERS_INCORRECT;
     }
   if(!g_risk.Init(_Symbol, InpRiskPercent, InpMaxLot, err))
     {
      Alert("GoldScalper: " + err);
      return INIT_PARAMETERS_INCORRECT;
     }
   if(!g_levels.Init(_Symbol, PERIOD_M5, 14, InpSwingLen))
     {
      Alert("GoldScalper: cannot create ATR indicator");
      return INIT_FAILED;
     }

   g_trade.SetExpertMagicNumber((ulong)InpMagic);
   g_trade.SetTypeFillingBySymbol(_Symbol);
   g_trade.SetDeviationInPoints(30);

   g_journal.Init("GoldScalper\\journal.csv", _Digits);
   g_gate.Init(_Symbol, GetPointer(g_sessions), InpMaxTradesPerDay, InpMaxConsecLosses,
               InpDailyLossPct, InpDailyTargetMoney, InpMaxSpreadPoints, InpOnlyKillZone);
   g_tm.Init(_Symbol, InpMagic, GetPointer(g_trade), GetPointer(g_levels),
             InpUseBE, InpBE_AtR, InpUsePartial, InpPartialPct, InpTP1_R, InpUseTrail, InpTrailATR,
             InpTrailStepPoints);
   g_panel.Init(0, InpPanelX, InpPanelY);

   // Drop per-position flags not touched for 30 days.
   GlobalVariablesDeleteAll(GsGvPrefix(), TimeCurrent() - 30 * 86400);

   EventSetTimer(1);
   RefreshAll();
   PrintFormat("GoldScalper started: mode %s, risk %.2f%% (cap %.1f%%), max lot %.2f, GMT offset now %+d",
               GsModeName(InpMode), g_risk.EffectiveRiskPct(), GS_HARD_MAX_RISK_PCT, InpMaxLot,
               g_sessions.OffsetHours(TimeCurrent()));
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
   g_panel.Destroy();
   g_levels.Deinit();
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   g_tm.OnTick();
   if(MQLInfoInteger(MQL_TESTER) && MQLInfoInteger(MQL_VISUAL_MODE))
      PollTesterButtons();
   if(InpTestEntries && MQLInfoInteger(MQL_TESTER))
      TesterAutoEntry();
  }

//+------------------------------------------------------------------+
//| Tester-only mechanics test: no strategy, direction alternates.  |
//| Exercises lot sizing, SL/TP, BE/partial/trail, journal and the   |
//| Gatekeeper (blocked entries are skipped, so locks can be seen).  |
//+------------------------------------------------------------------+
void TesterAutoEntry()
  {
   static datetime lastBar = 0;
   static int      bars    = 0;
   static bool     nextBuy = true;
   const datetime bar = iTime(_Symbol, _Period, 0);
   if(bar == lastBar)
      return;
   lastBar = bar;
   if(++bars < MathMax(1, InpTestEveryBars))
      return;
   bars = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(PositionGetTicket(i) > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == InpMagic)
         return;   // one test trade at a time
   g_gate.Refresh();
   if(!g_gate.CanEnter())
      return;   // respect the Gatekeeper so locks can be observed
   ManualTrade(nextBuy, "TEST");
   nextBuy = !nextBuy;
   RefreshAll();
  }

//+------------------------------------------------------------------+
//| Visual tester: button clicks are not delivered to OnChartEvent,  |
//| so poll the button state on each tick (tester only).             |
//+------------------------------------------------------------------+
void PollTesterButtons()
  {
   const bool buy  = g_panel.BuyPressed();
   const bool sell = g_panel.SellPressed();
   if(!buy && !sell)
      return;
   g_panel.ResetButtons();
   if(buy && sell)
      return;   // ambiguous: ignore both
   ManualTrade(buy);
   RefreshAll();
  }

//+------------------------------------------------------------------+
void OnTimer()
  {
   RefreshAll();
  }

//+------------------------------------------------------------------+
//| Minimum SL distance now: max(MinSL_ATR x ATR, MinSL_Spread x     |
//| spread). An SL closer than this is noise: the trade is refused.  |
//+------------------------------------------------------------------+
double MinSLDistanceNow(void)
  {
   const double spread = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
   return CRisk::MinSLDistance(g_levels.ATR(1), spread, InpMinSL_ATR, InpMinSL_Spread);
  }

//+------------------------------------------------------------------+
//| Manual SL: nearest swing beyond price, else ATR x ManualSL_ATR.  |
//+------------------------------------------------------------------+
bool ManualStop(const bool isBuy, const double entry, double &sl, string &how)
  {
   sl = 0.0;
   how = "";
   const double atr = g_levels.ATR(1);
   if(InpManualSLMode == GS_MANUAL_SL_SWING)
     {
      double swing = 0.0;
      const bool found = isBuy ? g_levels.NearestSwingLowBelow(entry, InpSwingLookback, swing)
                               : g_levels.NearestSwingHighAbove(entry, InpSwingLookback, swing);
      if(found)
        {
         sl = swing;
         how = "swing";
        }
     }
   if(sl <= 0.0)
     {
      if(atr <= 0.0)
         return false;
      sl = isBuy ? entry - InpManualSL_ATR * atr : entry + InpManualSL_ATR * atr;
      how = "ATRx" + DoubleToString(InpManualSL_ATR, 1);
     }
   sl = GsNormalizePrice(_Symbol, sl);

   // SL must be on the protective side and outside the stops level.
   const double minDist = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   if(isBuy && sl >= entry - minDist)
      return false;
   if(!isBuy && sl <= entry + minDist)
      return false;
   return true;
  }

//+------------------------------------------------------------------+
//| Build panel data and redraw.                                     |
//+------------------------------------------------------------------+
void RefreshAll()
  {
   g_gate.Refresh();

   if(InpNotifyLock && g_gate.TakeLockEvent())
     {
      const string msg = "GS | JANGAN MASUK: Gatekeeper kunci (" + g_gate.LockReason() + ") hingga " +
                         TimeToString(g_gate.LockUntil(), TIME_DATE | TIME_MINUTES);
      Alert(msg);
      if(TerminalInfoInteger(TERMINAL_NOTIFICATIONS_ENABLED))
         SendNotification(msg);
      GsJournalRow row;
      CJournal::Reset(row);
      row.event = "LOCK";
      row.gatekeeperOk = false;
      row.gatekeeperFailed = g_gate.LockReason();
      row.mode = GsModeName(InpMode);
      g_journal.Write(row);
     }

   if(!InpShowPanel)
      return;

   GsDayStats st;
   g_gate.GetStats(st);
   const double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   const string ccy = AccountInfoString(ACCOUNT_CURRENCY);

   GsPanelData d;
   d.mode       = GsModeName(InpMode);
   d.symbolLine = _Symbol + " | M5 | Baki " + GsMoney(balance) + " " + ccy;
   d.riskLine   = DoubleToString(g_risk.EffectiveRiskPct(), 1) + "% = " + GsMoney(balance * g_risk.EffectiveRiskPct() / 100.0) + " " + ccy;
   d.slLine     = InpManualSLMode == GS_MANUAL_SL_SWING ? "Swing (ATRx" + DoubleToString(InpManualSL_ATR, 1) + ")"
                                                         : "ATRx" + DoubleToString(InpManualSL_ATR, 1);
   d.tpLine     = "RR " + DoubleToString(InpRR, 1);
   d.tmLine     = g_tm.Describe();

   // Preview of what each manual button would send.
   const double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   const double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double slB = 0.0, slS = 0.0;
   string howB = "", howS = "";
   GsLotResult lrB, lrS;
   CRisk::ResetResult(lrB);
   CRisk::ResetResult(lrS);
   const double minSL = MinSLDistanceNow();
   const bool stB = ManualStop(true, ask, slB, howB);
   const bool stS = ManualStop(false, bid, slS, howS);
   const bool nearB = stB && (ask - slB) < minSL;
   const bool nearS = stS && (slS - bid) < minSL;
   const bool okB = stB && !nearB && g_risk.CalcLot(ask - slB, lrB);
   const bool okS = stS && !nearS && g_risk.CalcLot(slS - bid, lrS);
   d.buyLine  = okB ? DoubleToString(lrB.lot, 2) : "-";
   d.sellLine = okS ? DoubleToString(lrS.lot, 2) : "-";
   // "!" marks an SL that is too close (below the minimum distance).
   d.slInfo   = (stB ? DoubleToString(ask - slB, _Digits) + (nearB ? "!" : "") : "-") + " / " +
                (stS ? DoubleToString(slS - bid, _Digits) + (nearS ? "!" : "") : "-");

   d.tradesToday   = st.trades;
   d.maxTrades     = g_gate.MaxTrades();
   d.consecLosses  = st.consecLosses;
   d.maxConsec     = g_gate.MaxConsecLoss();
   d.plToday       = st.closedPL;
   const double lossLimitMoney = st.dayStartBalance * g_gate.DailyLossPct() / 100.0;
   d.dailyLossLine = GsMoney(st.closedPL < 0 ? -st.closedPL : 0.0) + " / " + GsMoney(lossLimitMoney);
   d.targetLine    = g_gate.DailyTarget() > 0.0 ? GsMoney(st.closedPL) + " / " + GsMoney(g_gate.DailyTarget()) : "OFF";

   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   static string days[7] = {"AHAD", "ISNIN", "SELASA", "RABU", "KHAMIS", "JUMAAT", "SABTU"};
   d.dayName = days[t.day_of_week];

   g_panel.Update(d, g_gate);
  }

//+------------------------------------------------------------------+
//| Send a market order. Refuses without SL or above the hard caps.  |
//+------------------------------------------------------------------+
bool SendMarket(const bool isBuy, const double lot, const double sl, const double tp,
                const string source, const bool gkOk, const string gkFailed, const string slHow)
  {
   const double entry = isBuy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   const double dist  = isBuy ? entry - sl : sl - entry;

   // Hard rules: SL mandatory and on the protective side; risk cap; MaxLot.
   string why = "";
   if(sl <= 0.0 || dist <= 0.0)
      why = "tiada SL yang sah";
   else
     {
      string capWhy = "";
      if(!g_risk.CheckHardCap(lot, dist, capWhy))
         why = capWhy;
     }
   if(why != "")
     {
      Alert("GoldScalper: order dibatalkan - " + why);
      GsJournalRow skip;
      CJournal::Reset(skip);
      skip.event = "SKIP";
      skip.source = source;
      skip.direction = isBuy ? "BUY" : "SELL";
      skip.lot = lot;
      skip.sl = sl;
      skip.tp = tp;
      skip.note = why;
      skip.mode = GsModeName(InpMode);
      g_journal.Write(skip);
      return false;
     }

   const double slN = GsNormalizePrice(_Symbol, sl);
   const double tpN = GsNormalizePrice(_Symbol, tp);
   const string comment = "GS " + source;
   const bool sent = isBuy ? g_trade.Buy(lot, _Symbol, 0.0, slN, tpN, comment)
                           : g_trade.Sell(lot, _Symbol, 0.0, slN, tpN, comment);
   const uint rc = g_trade.ResultRetcode();
   if(!sent || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED && rc != TRADE_RETCODE_DONE_PARTIAL))
     {
      Alert(StringFormat("GoldScalper: order gagal (%u %s)", rc, g_trade.ResultRetcodeDescription()));
      return false;
     }

   const long   posId  = (long)g_trade.ResultOrder();   // hedging: position id = opening order ticket
   const double filled = g_trade.ResultPrice() > 0.0 ? g_trade.ResultPrice() : entry;
   const double riskD  = MathAbs(filled - slN);
   const double riskM  = g_risk.LossMoney(lot, riskD);
   CTradeManager::RememberRisk(posId, riskD, riskM);

   GsJournalRow row;
   CJournal::Reset(row);
   row.event = "OPEN";
   row.positionId = posId;
   row.source = source;
   row.direction = isBuy ? "BUY" : "SELL";
   row.lot = lot;
   row.price = filled;
   row.sl = slN;
   row.tp = tpN;
   row.riskMoney = riskM;
   row.gatekeeperOk = gkOk;
   row.gatekeeperFailed = gkFailed;
   row.mode = GsModeName(InpMode);
   row.session = g_sessions.SessionName(TimeCurrent());
   row.note = "SL " + slHow;
   g_journal.Write(row);
   return true;
  }

//+------------------------------------------------------------------+
//| Manual BUY / SELL button.                                        |
//+------------------------------------------------------------------+
void ManualTrade(const bool isBuy, const string source = "MANUAL")
  {
   g_gate.Refresh();
   const string dir = isBuy ? "BUY" : "SELL";
   const double entry = isBuy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);

   double sl = 0.0;
   string how = "";
   if(!ManualStop(isBuy, entry, sl, how))
     {
      Alert("GoldScalper: tak dapat kira SL (tiada swing / ATR). Order tidak dihantar.");
      return;
     }
   const double dist = MathAbs(entry - sl);
   const double tp   = isBuy ? entry + InpRR * dist : entry - InpRR * dist;
   const double minSL = MinSLDistanceNow();

   GsLotResult lr;
   CRisk::ResetResult(lr);
   if(dist < minSL)
      lr.reason = StringFormat("SL %s terlalu dekat (%s < had %s). Tiada struktur jelas; tukar SL mode ke ATR jika yakin.",
                               how, DoubleToString(dist, _Digits), DoubleToString(minSL, _Digits));
   if(lr.reason != "" || !g_risk.CalcLot(dist, lr))
     {
      Alert("GoldScalper: " + dir + " dibatalkan - " + lr.reason);
      GsJournalRow skip;
      CJournal::Reset(skip);
      skip.event = "SKIP";
      skip.source = source;
      skip.direction = dir;
      skip.price = entry;
      skip.sl = sl;
      skip.tp = tp;
      skip.note = lr.reason;
      skip.mode = GsModeName(InpMode);
      g_journal.Write(skip);
      return;
     }

   const bool   gkOk   = g_gate.CanEnter();
   const string failed = g_gate.FailedList();
   const string ccy    = AccountInfoString(ACCOUNT_CURRENCY);
   string msg = StringFormat("%s %s %.2f lot\nEntry ~%s\nSL %s (%s, jarak %s)\nTP %s (RR %.1f)\nRisiko %s %s (%.2f%%)",
                             dir, _Symbol, lr.lot,
                             DoubleToString(entry, _Digits), DoubleToString(sl, _Digits), how,
                             DoubleToString(dist, _Digits), DoubleToString(tp, _Digits), InpRR,
                             GsMoney(lr.riskMoney), ccy, lr.riskPct);
   if(!gkOk)
      msg = "AMARAN GATEKEEPER - JANGAN MASUK\n" + failed + "\n\n" + msg + "\n\nTeruskan juga?";

   // MessageBox does not run in the Strategy Tester: there the click itself is the
   // confirmation and the details go to the log (hard caps still apply in SendMarket).
   if(MQLInfoInteger(MQL_TESTER))
      Print("GoldScalper [tester] ", msg);
   else if(!gkOk || InpConfirmManual)
     {
      const int answer = MessageBox(msg, "Gold Scalper", MB_YESNO | (gkOk ? MB_ICONQUESTION : MB_ICONWARNING));
      if(answer != IDYES)
        {
         GsJournalRow skip;
         CJournal::Reset(skip);
         skip.event = "SKIP";
         skip.source = source;
         skip.direction = dir;
         skip.lot = lr.lot;
         skip.price = entry;
         skip.sl = sl;
         skip.tp = tp;
         skip.gatekeeperOk = gkOk;
         skip.gatekeeperFailed = failed;
         skip.note = "dibatalkan oleh pemilik";
         skip.mode = GsModeName(InpMode);
         g_journal.Write(skip);
         return;
        }
     }

   // Price may have moved while the dialog was open: re-price against the same SL.
   // Keep RR exact from the fresh price, and never send a lot larger than the risk now allows.
   const double entryNow = isBuy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   const double distNow  = isBuy ? entryNow - sl : sl - entryNow;
   GsLotResult lrNow;
   CRisk::ResetResult(lrNow);
   string moved = "";
   if(distNow <= 0.0)
      moved = "harga dah lepas SL";
   else if(distNow < MinSLDistanceNow())
      moved = StringFormat("harga bergerak, jarak SL %s kini bawah had minimum %s",
                           DoubleToString(distNow, _Digits), DoubleToString(MinSLDistanceNow(), _Digits));
   else if(!g_risk.CalcLot(distNow, lrNow) || lrNow.lot < lr.lot - 1e-9)
      moved = StringFormat("harga bergerak (jarak SL %s -> %s), lot %.2f tak lagi muat risiko",
                           DoubleToString(dist, _Digits), DoubleToString(distNow, _Digits), lr.lot);
   if(moved != "")
     {
      Alert("GoldScalper: " + dir + " dibatalkan - " + moved + ". Tekan semula.");
      GsJournalRow skip;
      CJournal::Reset(skip);
      skip.event = "SKIP";
      skip.source = source;
      skip.direction = dir;
      skip.lot = lr.lot;
      skip.price = entryNow;
      skip.sl = sl;
      skip.tp = tp;
      skip.gatekeeperOk = gkOk;
      skip.gatekeeperFailed = failed;
      skip.note = moved;
      skip.mode = GsModeName(InpMode);
      g_journal.Write(skip);
      return;
     }
   const double tpNow = isBuy ? entryNow + InpRR * distNow : entryNow - InpRR * distNow;
   SendMarket(isBuy, lr.lot, sl, tpNow, source, gkOk, failed, how);
  }

//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id != CHARTEVENT_OBJECT_CLICK)
      return;
   if(MQLInfoInteger(MQL_TESTER))
      return;   // tester uses PollTesterButtons (avoids a double order)
   if(g_panel.IsBuyClick(sparam))
     {
      g_panel.ResetButtons();
      ManualTrade(true);
      RefreshAll();
     }
   else if(g_panel.IsSellClick(sparam))
     {
      g_panel.ResetButtons();
      ManualTrade(false);
      RefreshAll();
     }
  }

//+------------------------------------------------------------------+
//| Journal partial / full closes and trades opened outside the EA.  |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &request, const MqlTradeResult &result)
  {
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD || trans.deal == 0)
      return;
   if(!HistoryDealSelect(trans.deal))
      return;
   if(HistoryDealGetString(trans.deal, DEAL_SYMBOL) != _Symbol)
      return;
   const ENUM_DEAL_TYPE type = (ENUM_DEAL_TYPE)HistoryDealGetInteger(trans.deal, DEAL_TYPE);
   if(type != DEAL_TYPE_BUY && type != DEAL_TYPE_SELL)
      return;

   const ENUM_DEAL_ENTRY entry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(trans.deal, DEAL_ENTRY);
   const long magic = HistoryDealGetInteger(trans.deal, DEAL_MAGIC);
   const long posId = HistoryDealGetInteger(trans.deal, DEAL_POSITION_ID);

   GsJournalRow row;
   CJournal::Reset(row);
   row.positionId = posId;
   row.lot = HistoryDealGetDouble(trans.deal, DEAL_VOLUME);
   row.price = HistoryDealGetDouble(trans.deal, DEAL_PRICE);
   row.mode = GsModeName(InpMode);
   row.session = g_sessions.SessionName(TimeCurrent());
   row.source = (magic == InpMagic) ? "EA" : "EXTERNAL";

   if(entry == DEAL_ENTRY_IN)
     {
      if(magic == InpMagic)
         return;   // already journaled by SendMarket with full details
      row.event = "OPEN";
      row.direction = type == DEAL_TYPE_BUY ? "BUY" : "SELL";
      row.sl = HistoryDealGetDouble(trans.deal, DEAL_SL);
      row.tp = HistoryDealGetDouble(trans.deal, DEAL_TP);
      row.gatekeeperOk = g_gate.CanEnter();
      row.gatekeeperFailed = g_gate.FailedList();
      row.note = row.sl > 0.0 ? "trade luar EA" : "trade luar EA TANPA SL";
      g_journal.Write(row);
      return;
     }

   if(entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_OUT_BY || entry == DEAL_ENTRY_INOUT)
     {
      const double pl = HistoryDealGetDouble(trans.deal, DEAL_PROFIT) + HistoryDealGetDouble(trans.deal, DEAL_SWAP) +
                        HistoryDealGetDouble(trans.deal, DEAL_COMMISSION) + HistoryDealGetDouble(trans.deal, DEAL_FEE);
      const bool stillOpen = PositionSelectByTicket((ulong)posId);
      // The closing deal of a BUY position is a SELL deal.
      row.direction = type == DEAL_TYPE_SELL ? "BUY" : "SELL";
      row.event = stillOpen ? "PARTIAL" : "CLOSE";
      row.pl = pl;
      row.riskMoney = CTradeManager::RiskMoney(posId);
      row.rMultiple = row.riskMoney > 0.0 ? pl / row.riskMoney : 0.0;
      const ENUM_DEAL_REASON reason = (ENUM_DEAL_REASON)HistoryDealGetInteger(trans.deal, DEAL_REASON);
      row.note = EnumToString(reason);
      if(!stillOpen && GsGvFlag("BE", posId))
         row.note += " (BE aktif)";
      g_journal.Write(row);
     }
  }
//+------------------------------------------------------------------+
