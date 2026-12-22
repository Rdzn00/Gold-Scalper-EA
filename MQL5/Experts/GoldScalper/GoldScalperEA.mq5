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
#property icon       "\\Images\\GoldScalper\\GoldScalper.ico"
// The tester has no economic calendar: news comes from this file (SPEC §7).
#property tester_file "GoldScalper\\news.csv"

#include <Trade/Trade.mqh>
#include <GoldScalper/Common.mqh>
#include <GoldScalper/Sessions.mqh>
#include <GoldScalper/Levels.mqh>
#include <GoldScalper/Risk.mqh>
#include <GoldScalper/Journal.mqh>
#include <GoldScalper/Gatekeeper.mqh>
#include <GoldScalper/TradeManager.mqh>
#include <GoldScalper/Panel.mqh>
#include <GoldScalper/SetupSweep.mqh>
#include <GoldScalper/SetupORB.mqh>
#include <GoldScalper/SetupPullback.mqh>
#include <GoldScalper/SetupOB.mqh>
#include <GoldScalper/SetupAsiaMR.mqh>
#include <GoldScalper/SetupDraw.mqh>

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

input group "News filter (USD, high impact)"
input bool              InpUseNews           = true;   // Block entries around high-impact USD news
input int               InpNewsBeforeMin     = 30;     // Minutes before the news
input int               InpNewsAfterMin      = 30;     // Minutes after the news

input group "Trade manager"
input bool              InpUseBE             = true;   // Move SL to breakeven
input double            InpBE_AtR            = 1.0;    // Breakeven at +R
input bool              InpUsePartial        = true;   // Partial close at TP1
input double            InpPartialPct        = 50.0;   // Partial close %
input double            InpTP1_R             = 1.0;    // TP1 at +R
input bool              InpUseTrail          = true;   // ATR trailing after TP1
input double            InpTrailATR          = 1.5;    // Trailing distance (x ATR)
input int               InpTrailStepPoints   = 50;     // Trailing: min SL move per modify (points)

input group "Setup A: Sweep & Reclaim (alerts only - no orders until it passes the backtest)"
input bool              InpSweepOn           = true;   // Detect, draw and alert Setup A
input bool              InpSweepNotify       = true;   // Phone notification + alert (only when the Gatekeeper is OK)
input bool              InpSweepAsia         = true;   // Levels: Asia high / low
input bool              InpSweepPDHL         = true;   // Levels: PDH / PDL
input bool              InpSweepKZOnly       = true;   // Only inside kill zones (false = all sessions, for comparison)
input double            InpSweepMinATR       = 0.3;    // Sweep: min depth beyond the level (x ATR)
input int               InpReclaimBars       = 3;      // Reclaim: close back within N bars (sweep bar counts)
input int               InpConfirmBars       = 6;      // Confirm: displacement + BOS within N bars after reclaim
input double            InpDispBodyATR       = 0.7;    // Displacement: min body (x ATR)
input ENUM_GS_SWEEP_ENTRY InpSweepEntry      = GS_ENTRY_MARKET_RECLAIM; // Entry type
input double            InpFvgMinATR         = 0.1;    // FVG: min size (x ATR)
input double            InpFvgEntryLevel     = 0.5;    // FVG entry level (0 = near edge, 0.5 = middle)
input int               InpEntryExpiryBars   = 6;      // Limit valid for N bars (and only inside the kill zone)
input double            InpSLBufferATR       = 0.2;    // SL buffer beyond the sweep extreme (x ATR)
input double            InpMaxSLATR          = 4.0;    // Max SL distance (x ATR), else skip; 0 = off
input double            InpMaxSLPrice        = 0.0;    // Max SL distance in price ($); 0 = off
input ENUM_GS_TP_MODE   InpTPMode            = GS_TP_FIXED_RR; // Take profit mode
input double            InpSweepRR           = 2.0;    // TP for fixed RR
input double            InpMinRR             = 1.5;    // Min RR for opposite-liquidity TP
input bool              InpTrendFilter       = false;  // Only with the H1 EMA50 trend (test ON vs OFF)

input group "Setup B: Opening Range Breakout (comparison, default OFF)"
input bool              InpOrbOn             = false;  // Detect, draw and alert Setup B
input ENUM_GS_ORB_CLOCK InpOrbClock          = GS_ORB_NEWYORK; // Range start clock (DST handled)
input string            InpOrbStart          = "09:30"; // Range start (HH:MM in that clock)
input int               InpOrbMinutes        = 15;     // Range length (minutes)
input int               InpOrbWindowMin      = 90;     // Breakout window after the range (minutes)
input double            InpOrbSLATR          = 1.0;    // SL: range side, or this x ATR if closer
input double            InpOrbRR             = 2.0;    // TP (RR)

input group "Setup C: Trend pullback, intraday H1 (research, default OFF)"
input bool              InpPbOn              = false;  // Detect, draw and alert Setup C
input ENUM_GS_PB_TREND  InpPbTrendTF         = GS_PB_TREND_H4; // Trend timeframe (EMA close + slope)
input int               InpPbTrendEMA        = 50;     // Trend EMA period
input int               InpPbSlopeBars       = 3;      // Trend EMA slope: compare with N trend bars ago
input int               InpPbEMA             = 20;     // Pullback: H1 EMA the price must touch
input int               InpPbLookback        = 5;      // Pullback: touch within the last N H1 bars
input int               InpPbSwingBars       = 5;      // SL: extreme of the last N H1 bars
input double            InpPbSLBufferATR     = 0.2;    // SL buffer (x ATR H1)
input double            InpPbMinSLATR        = 0.5;    // Min SL distance (x ATR H1), else skip
input double            InpPbMaxSLATR        = 3.0;    // Max SL distance (x ATR H1), else skip; 0 = off
input double            InpPbRR              = 2.0;    // TP (RR)

input group "Setup D: SMC order block retest, intraday H1 (research, default OFF)"
input bool              InpObOn              = false;  // Detect, draw and alert Setup D
input int               InpObPivotLen        = 20;     // Swing leg length (H1 bars)
input bool              InpObChochOnly       = false;  // Trade only CHoCH breaks (else BOS + CHoCH)
input int               InpObRetestBars      = 48;     // OB waits this many H1 bars for a retest
input double            InpObSLBufferATR     = 0.2;    // SL beyond the OB (x ATR H1)
input double            InpObMinSLATR        = 0.5;    // Min SL distance (x ATR H1), else skip
input double            InpObMaxSLATR        = 3.0;    // Max SL distance (x ATR H1), else skip; 0 = off
input double            InpObRR              = 2.0;    // TP (RR)

input group "Setup E: Asia mean reversion, scalping M5 (research, default OFF)"
input bool              InpMrOn              = false;  // Detect, draw and alert Setup E
input string            InpMrStartGMT        = "00:00"; // Window start (GMT)
input string            InpMrEndGMT          = "05:00"; // Window end (GMT)
input int               InpMrBBPeriod        = 20;     // Bands: SMA period (M5 closes)
input double            InpMrBBDev           = 2.0;    // Bands: standard deviations
input double            InpMrSLATR           = 1.5;    // SL distance (x ATR M5)
input int               InpMrMaxBars         = 24;     // Time exit after N M5 bars
input bool              InpMrTrendFilter     = false;  // Skip when H1 is far from its EMA50
input double            InpMrTrendMaxATR     = 1.0;    // Trend filter: max distance (x ATR H1)
input int               InpMrStressPts       = 15;     // Research: extra cost for the stressed score (points)

input group "Setup trading (SEMI button / AUTO orders)"
input int               InpSetupValidMin     = 10;     // SEMI: TAKE SETUP button valid for N minutes
input double            InpSetupMaxSlipR     = 0.3;    // Refuse if price moved more than this x SL distance from the signal
input bool              InpSetupOnePosition  = true;   // Setup orders only when no EA position is open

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
input ENUM_GS_PANEL_CORNER InpPanelCorner    = GS_CORNER_LEFT; // Panel corner (top)
input int               InpPanelOffset       = 10;     // Panel offset from the corner (px)
input double            InpPanelZoom         = 1.0;    // Panel zoom (1.0 = mock-up size x DPI scale)
input bool              InpPanelFit          = true;   // Shrink panel to fit a short chart (not below 75%)
input bool              InpPanelOrderOpen    = false;  // Order panel open at start (else open it with the arrow tab)
input int               InpDisplayGMTOffset  = 8;      // Panel times shown in this GMT offset (8 = MYT)
input ENUM_GS_FORCE_STATE InpDebugForceState = GS_FORCE_NONE; // Debug: force panel state (display only)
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
CNewsFilter   g_news;
CGatekeeper   g_gate;
CTradeManager g_tm;
CPanel        g_panel;
CSetupSweep   g_sweep;
CSetupORB     g_orb;
CSetupPullback g_pb;
CSetupOB      g_ob;
CSetupAsiaMR  g_mr;
bool          g_panelOn = true;   // panel drawn (off in non-visual tests)
GsSweepSignal g_semi;             // SEMI: pending setup signal for the TAKE SETUP button
string        g_semiTag   = "";
datetime      g_semiUntil = 0;
bool          g_semiLive  = false;
int           g_setupOrders = 0;  // SEMI / AUTO setup orders sent (tester summary)
int           g_setupSkips  = 0;  // setup signals not taken

//+------------------------------------------------------------------+
int OnInit()
  {
   string err;

   // AUTO only in the Strategy Tester or on a DEMO account (not real, not contest).
   if(InpMode == GS_MODE_AUTO && !MQLInfoInteger(MQL_TESTER) &&
      AccountInfoInteger(ACCOUNT_TRADE_MODE) != ACCOUNT_TRADE_MODE_DEMO)
     {
      Alert("GoldScalper: AUTO mode runs only in the Strategy Tester or on a DEMO account (CLAUDE.md rule 4).");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(InpMode != GS_MODE_ALERT_ONLY && !InpSweepOn && !InpOrbOn && !InpPbOn && !InpObOn && !InpMrOn)
      Print("GoldScalper: mode ", GsModeName(InpMode), " but no setup is ON - setup orders will never happen.");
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
   g_news.Init(GetPointer(g_sessions), InpUseNews, "USD", InpNewsBeforeMin, InpNewsAfterMin, "GoldScalper\\news.csv");
   g_gate.SetNews(GetPointer(g_news));
   g_news.Refresh(TimeCurrent());
   if(InpUseNews)
      PrintFormat("GoldScalper news: %s, %d high-impact USD event(s) loaded%s",
                  g_news.Source() == GS_NEWS_CALENDAR ? "MT5 calendar" : (g_news.Source() == GS_NEWS_CSV ? "news.csv" : "no data"),
                  g_news.Count(), g_news.LastError() != "" ? " - " + g_news.LastError() : "");
   g_tm.Init(_Symbol, InpMagic, GetPointer(g_trade), GetPointer(g_levels),
             InpUseBE, InpBE_AtR, InpUsePartial, InpPartialPct, InpTP1_R, InpUseTrail, InpTrailATR,
             InpTrailStepPoints);
   g_panel.Init(0, InpPanelCorner, InpPanelOffset, InpPanelZoom, InpPanelFit, InpPanelOrderOpen);
   Print("GoldScalper panel fonts (ui / numbers / headings): ", g_panel.FontsInfo());
   if(InpDebugForceState != GS_FORCE_NONE)
      Print("GoldScalper: DebugForceState = ", EnumToString(InpDebugForceState), " (display only, not for trading)");

   if(InpSweepOn)
     {
      GsSweepParams sp;
      sp.useAsia         = InpSweepAsia;
      sp.usePDHL         = InpSweepPDHL;
      sp.killZoneOnly    = InpSweepKZOnly;
      sp.sweepMinATR     = InpSweepMinATR;
      sp.reclaimBars     = InpReclaimBars;
      sp.confirmBars     = InpConfirmBars;
      sp.dispBodyATR     = InpDispBodyATR;
      sp.swingLen        = InpSwingLen;
      sp.entryMode       = InpSweepEntry;
      sp.fvgMinATR       = InpFvgMinATR;
      sp.fvgEntryLevel   = InpFvgEntryLevel;
      sp.entryExpiryBars = InpEntryExpiryBars;
      sp.slBufferATR     = InpSLBufferATR;
      sp.maxSLPrice      = InpMaxSLPrice;
      sp.maxSLATR        = InpMaxSLATR;
      sp.tpMode          = InpTPMode;
      sp.rr              = InpSweepRR;
      sp.minRR           = InpMinRR;
      sp.trendFilter     = InpTrendFilter;
      if(!g_sweep.Init(_Symbol, GetPointer(g_sessions), sp))
        {
         Alert("GoldScalper: cannot start Setup A (indicator handles)");
         return INIT_FAILED;
        }
     }
   if(InpOrbOn)
     {
      GsOrbParams op;
      op.clock     = InpOrbClock;
      op.startMin  = CSessions::ParseHHMM(InpOrbStart);
      op.minutes   = InpOrbMinutes;
      op.windowMin = InpOrbWindowMin;
      op.slATR     = InpOrbSLATR;
      op.rr        = InpOrbRR;
      if(op.startMin < 0 || !g_orb.Init(_Symbol, GetPointer(g_sessions), op))
        {
         Alert("GoldScalper: cannot start Setup B (check ORB start time HH:MM)");
         return INIT_FAILED;
        }
     }
   if(InpPbOn)
     {
      GsPbParams pp;
      pp.trendTF     = InpPbTrendTF;
      pp.trendEMA    = InpPbTrendEMA;
      pp.slopeBars   = InpPbSlopeBars;
      pp.pbEMA       = InpPbEMA;
      pp.pbLookback  = InpPbLookback;
      pp.swingBars   = InpPbSwingBars;
      pp.slBufferATR = InpPbSLBufferATR;
      pp.minSLATR    = InpPbMinSLATR;
      pp.maxSLATR    = InpPbMaxSLATR;
      pp.rr          = InpPbRR;
      if(!g_pb.Init(_Symbol, GetPointer(g_sessions), pp))
        {
         Alert("GoldScalper: cannot start Setup C (indicators)");
         return INIT_FAILED;
        }
     }
   if(InpObOn)
     {
      GsObParams obp;
      obp.pivotLen    = InpObPivotLen;
      obp.chochOnly   = InpObChochOnly;
      obp.retestBars  = InpObRetestBars;
      obp.slBufferATR = InpObSLBufferATR;
      obp.minSLATR    = InpObMinSLATR;
      obp.maxSLATR    = InpObMaxSLATR;
      obp.rr          = InpObRR;
      if(!g_ob.Init(_Symbol, obp))
        {
         Alert("GoldScalper: cannot start Setup D (indicators)");
         return INIT_FAILED;
        }
     }
   if(InpMrOn)
     {
      GsMrParams mp;
      mp.winStart    = CSessions::ParseHHMM(InpMrStartGMT);
      mp.winEnd      = CSessions::ParseHHMM(InpMrEndGMT);
      mp.bbPeriod    = InpMrBBPeriod;
      mp.bbDev       = InpMrBBDev;
      mp.slATR       = InpMrSLATR;
      mp.maxBars     = InpMrMaxBars;
      mp.trendFilter = InpMrTrendFilter;
      mp.trendMaxATR = InpMrTrendMaxATR;
      mp.stressPts   = InpMrStressPts;
      if(mp.winStart < 0 || mp.winEnd < 0 || !g_mr.Init(_Symbol, GetPointer(g_sessions), mp))
        {
         Alert("GoldScalper: cannot start Setup E (check window HH:MM)");
         return INIT_FAILED;
        }
     }
   if(InpSweepOn || InpOrbOn || InpPbOn || InpObOn || InpMrOn)
      SweepWarmup();

   // Drop per-position flags not touched for 30 days.
   GlobalVariablesDeleteAll(GsGvPrefix(), TimeCurrent() - 30 * 86400);

   // In the Strategy Tester the timer runs on simulated time: every 0.5 s
   // over months of history is millions of panel redraws. Non-visual tests
   // have no panel at all; visual tests refresh once a simulated minute.
   g_panelOn = InpShowPanel && (!MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_VISUAL_MODE));
   if(!MQLInfoInteger(MQL_TESTER))
      EventSetMillisecondTimer(500);
   else
      EventSetTimer(60);
   RefreshAll(true);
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
   if(InpSweepOn && MQLInfoInteger(MQL_TESTER))
     {
      Print("GS Setup A funnel: ", g_sweep.Funnel());
      Print("GS Setup A diag: ", g_sweep.Diagnostics());
     }
   if(InpOrbOn && MQLInfoInteger(MQL_TESTER))
     {
      Print("GS Setup B funnel: ", g_orb.Funnel());
      Print("GS Setup B diag: ", g_orb.Diagnostics());
     }
   if(InpPbOn && MQLInfoInteger(MQL_TESTER))
     {
      Print("GS Setup C funnel: ", g_pb.Funnel());
      Print("GS Setup C diag: ", g_pb.Diagnostics());
     }
   if(InpObOn && MQLInfoInteger(MQL_TESTER))
     {
      Print("GS Setup D funnel: ", g_ob.Funnel());
      Print("GS Setup D diag: ", g_ob.Diagnostics());
     }
   if(InpMrOn && MQLInfoInteger(MQL_TESTER))
     {
      Print("GS Setup E funnel: ", g_mr.Funnel());
      Print("GS Setup E diag: ", g_mr.Diagnostics());
     }
   if(InpMode != GS_MODE_ALERT_ONLY && MQLInfoInteger(MQL_TESTER))
      PrintFormat("GS SETUP orders: mode %s, sent %d, not taken %d (reasons in the lines 'GS SETUP_... not taken')",
                  GsModeName(InpMode), g_setupOrders, g_setupSkips);
   g_sweep.Deinit();
   g_orb.Deinit();
   g_pb.Deinit();
   g_ob.Deinit();
   g_mr.Deinit();
   GssDeleteAll();
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   g_tm.OnTick();
   if(InpSweepOn || InpOrbOn || InpPbOn || InpObOn || InpMrOn)
     {
      static datetime lastM5 = 0;
      const datetime m5 = iTime(_Symbol, PERIOD_M5, 0);
      if(m5 != 0 && m5 != lastM5)
        {
         if(lastM5 != 0)
           {
            const datetime closed = iTime(_Symbol, PERIOD_M5, 1);
            if(InpSweepOn)
               g_sweep.OnBar(closed);
            if(InpOrbOn)
               g_orb.OnBar(closed);
            if(InpPbOn)
               g_pb.OnBar(closed);
            if(InpObOn)
               g_ob.OnBar(closed);
            if(InpMrOn)
               g_mr.OnBar(closed);
           }
         lastM5 = m5;
         SweepEvents(true);
        }
     }
   if(InpTestEntries && MQLInfoInteger(MQL_TESTER))
      TesterAutoEntry();
  }

//+------------------------------------------------------------------+
//| Setup A: replay the closed M5 bars since yesterday's start so   |
//| today's setups are on the chart after a restart (no alerts).    |
//+------------------------------------------------------------------+
void SweepWarmup()
  {
   const datetime now = TimeCurrent();
   const datetime from = g_sessions.DayStart(now) - 86400;
   datetime t[];
   const int n = CopyTime(_Symbol, PERIOD_M5, from, now, t);
   for(int i = 0; i < n - 1; i++)   // the last bar is still forming
     {
      if(InpSweepOn)
         g_sweep.OnBar(t[i]);
      if(InpOrbOn)
         g_orb.OnBar(t[i]);
      if(InpPbOn)
         g_pb.OnBar(t[i]);
      if(InpObOn)
         g_ob.OnBar(t[i]);
      if(InpMrOn)
         g_mr.OnBar(t[i]);
      SweepEvents(false);
     }
  }

//+------------------------------------------------------------------+
//| Setup A events: draw, journal, alert (Gatekeeper filtered).      |
//| ALERT_ONLY: no order is ever sent from here.                     |
//+------------------------------------------------------------------+
void SweepEvents(const bool live)
  {
   GsSweepSignal sig;
   if(g_sweep.TakeNewSignal(sig))
      SetupSignal(sig, "A", live);
   if(g_sweep.TakeNewOutcome(sig))
      SetupOutcome(sig, "A", live);
   if(g_orb.TakeNewSignal(sig))
      SetupSignal(sig, "B", live);
   if(g_orb.TakeNewOutcome(sig))
      SetupOutcome(sig, "B", live);
   if(g_pb.TakeNewSignal(sig))
      SetupSignal(sig, "C", live);
   if(g_pb.TakeNewOutcome(sig))
      SetupOutcome(sig, "C", live);
   if(g_ob.TakeNewSignal(sig))
      SetupSignal(sig, "D", live);
   if(g_ob.TakeNewOutcome(sig))
      SetupOutcome(sig, "D", live);
   if(g_mr.TakeNewSignal(sig))
      SetupSignal(sig, "E", live);
   if(g_mr.TakeNewOutcome(sig))
      SetupOutcome(sig, "E", live);
  }

//+------------------------------------------------------------------+
void SetupSignal(const GsSweepSignal &sig, const string tag, const bool live)
  {
   GssDrawSignal(sig);
   if(!live)
      return;
   const string side = sig.isBuy ? "BUY" : "SELL";
   const string how  = sig.entryMode == GS_ENTRY_LIMIT_FVG ? "limit" : "market";
   const string what = sig.levelName + " " + DoubleToString(sig.level, _Digits) +
                       (tag == "B" ? " breakout" : (tag == "C" ? " pullback" : (tag == "D" ? " retest" : (tag == "E" ? " band fade" : " swept"))));
   const string msg  = StringFormat("GS Setup %s %s | %s | %s %s | SL %s | TP %s (%.1fR)", tag, side, what, how,
                                    DoubleToString(sig.entry, _Digits), DoubleToString(sig.sl, _Digits),
                                    DoubleToString(sig.tp, _Digits), GssR(sig));
   g_gate.Refresh();
   const bool ok = g_gate.CanEnter();
   GsJournalRow row;
   CJournal::Reset(row);
   row.event = "SETUP";
   row.source = "SETUP_" + tag;
   row.direction = side;
   row.price = sig.entry;
   row.sl = sig.sl;
   row.tp = sig.tp;
   row.gatekeeperOk = ok;
   row.gatekeeperFailed = ok ? "" : g_gate.FailedList();
   row.mode = GsModeName(InpMode);
   row.note = sig.levelName + " " + how;
   g_journal.Write(row);
   if(ok && InpSweepNotify)
     {
      Alert(msg);
      if(!MQLInfoInteger(MQL_TESTER) && TerminalInfoInteger(TERMINAL_NOTIFICATIONS_ENABLED))
         SendNotification(msg);
     }
   else
      Print(msg, ok ? "" : " | Gatekeeper: " + g_gate.FailedList() + " - no alert");

   //--- SEMI / AUTO: only when the Gatekeeper is OK, market-entry signals only.
   if(InpMode == GS_MODE_ALERT_ONLY)
      return;
   if(!ok)
     {
      SetupSkip(sig, tag, sig.entry, 0.0, "Gatekeeper: " + g_gate.FailedList());
      return;
     }
   if(sig.entryMode == GS_ENTRY_LIMIT_FVG)
     {
      Print("GoldScalper: LIMIT_FVG signals are alert-only (no SEMI / AUTO orders).");
      return;
     }
   if(InpMode == GS_MODE_AUTO)
     {
      SetupTrade(sig, tag, true);
      RefreshAll(true);
     }
   else
     {
      g_semi      = sig;
      g_semiTag   = tag;
      g_semiUntil = TimeCurrent() + (datetime)((InpSetupValidMin > 1 ? InpSetupValidMin : 1) * 60);
      g_semiLive  = true;
      g_panel.Open();
      RefreshAll(true);
     }
  }

//+------------------------------------------------------------------+
void SetupSkip(const GsSweepSignal &sig, const string tag, const double price, const double lot, const string why)
  {
   g_setupSkips++;
   Print("GS SETUP_", tag, " #", sig.id, " not taken - ", why);
   GsJournalRow skip;
   CJournal::Reset(skip);
   skip.event = "SKIP";
   skip.source = "SETUP_" + tag;
   skip.direction = sig.isBuy ? "BUY" : "SELL";
   skip.lot = lot;
   skip.price = price;
   skip.sl = sig.sl;
   skip.tp = sig.tp;
   skip.note = why;
   skip.mode = GsModeName(InpMode);
   g_journal.Write(skip);
  }

bool HasEaPosition(void)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(PositionGetTicket(i) > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == InpMagic)
         return true;
   return false;
  }

//+------------------------------------------------------------------+
//| SEMI (button) / AUTO: market order for a setup signal.           |
//| SL = the setup's SL (mandatory); TP keeps the setup's R multiple |
//| from the fresh price. Gatekeeper, slip, min SL, risk cap and     |
//| MaxLot are all checked; SendMarket re-checks the hard caps.      |
//+------------------------------------------------------------------+
bool SetupTrade(const GsSweepSignal &sig, const string tag, const bool isAuto)
  {
   if(InpMode == GS_MODE_ALERT_ONLY)
      return false;   // never from ALERT_ONLY
   if(isAuto && InpMode != GS_MODE_AUTO)
      return false;
   g_gate.Refresh();
   const bool isBuy = sig.isBuy;
   const double entry = isBuy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(!g_gate.CanEnter())
     {
      SetupSkip(sig, tag, entry, 0.0, "Gatekeeper: " + g_gate.FailedList());
      return false;
     }
   if(InpSetupOnePosition && HasEaPosition())
     {
      SetupSkip(sig, tag, entry, 0.0, "an EA position is already open");
      return false;
     }
   if(sig.sl <= 0.0)
     {
      SetupSkip(sig, tag, entry, 0.0, "no SL");
      return false;
     }
   const double sigDist = MathAbs(sig.entry - sig.sl);
   const double dist    = isBuy ? entry - sig.sl : sig.sl - entry;
   if(sigDist <= 0.0 || dist <= 0.0)
     {
      SetupSkip(sig, tag, entry, 0.0, "price is beyond the SL");
      return false;
     }
   if(MathAbs(entry - sig.entry) > InpSetupMaxSlipR * sigDist)
     {
      SetupSkip(sig, tag, entry, 0.0, StringFormat("price moved %s from the signal (max %.1f x SL)",
                DoubleToString(MathAbs(entry - sig.entry), _Digits), InpSetupMaxSlipR));
      return false;
     }
   if(dist < MinSLDistanceNow())
     {
      SetupSkip(sig, tag, entry, 0.0, "SL too close (min SL distance)");
      return false;
     }
   GsLotResult lr;
   CRisk::ResetResult(lr);
   if(!g_risk.CalcLot(dist, lr))
     {
      SetupSkip(sig, tag, entry, 0.0, lr.reason);
      return false;
     }
   const double rr = GssR(sig) > 0.0 ? GssR(sig) : InpRR;
   const double tp = isBuy ? entry + rr * dist : entry - rr * dist;

   if(!isAuto && !MQLInfoInteger(MQL_TESTER) && InpConfirmManual)
     {
      const string msg = StringFormat("SETUP %s %s %s %.2f lot\nEntry ~%s\nSL %s (setup)\nTP %s (%.1fR)\nRisiko %s %s (%.2f%%)",
                                      tag, isBuy ? "BUY" : "SELL", _Symbol, lr.lot, DoubleToString(entry, _Digits),
                                      DoubleToString(sig.sl, _Digits), DoubleToString(tp, _Digits), rr,
                                      GsMoney(lr.riskMoney), AccountInfoString(ACCOUNT_CURRENCY), lr.riskPct);
      if(MessageBox(msg, "Gold Scalper", MB_YESNO | MB_ICONQUESTION) != IDYES)
        {
         SetupSkip(sig, tag, entry, lr.lot, "dibatalkan oleh pemilik");
         return false;
        }
     }
   const bool sent = SendMarket(isBuy, lr.lot, sig.sl, tp, "SETUP_" + tag, true, "", "setup " + sig.levelName);
   if(sent)
     {
      g_setupOrders++;
      PrintFormat("GS SETUP_%s #%d ORDER %s %.2f lot at ~%s | SL %s | TP %s (%.1fR)", tag, sig.id, isBuy ? "BUY" : "SELL",
                  lr.lot, DoubleToString(entry, _Digits), DoubleToString(sig.sl, _Digits), DoubleToString(tp, _Digits), rr);
     }
   return sent;
  }

//+------------------------------------------------------------------+
void SetupOutcome(const GsSweepSignal &sig, const string tag, const bool live)
  {
   GssDrawOutcome(sig);
   if(g_semiLive && g_semiTag == tag && g_semi.id == sig.id)
      g_semiLive = false;   // the setup already hit its SL / TP on bar data
   if(!live)
      return;
   string out = "expired";
   if(sig.outcome == GS_OUT_WIN)
      out = StringFormat("WIN +%.1fR (bar data)", GssR(sig));
   else if(sig.outcome == GS_OUT_LOSS)
      out = "LOSS -1R (bar data)";
   Print("GS Setup ", tag, " #", sig.id, " ", sig.isBuy ? "BUY " : "SELL ", sig.levelName, ": ", out);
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
   RefreshAll(false);
  }

//+------------------------------------------------------------------+
void OnTimer()
  {
   RefreshAll(false);
   PanelDebugScreenshot();
  }

//+------------------------------------------------------------------+
//| DebugForceState: save one chart screenshot of the forced state   |
//| to MQL5/Files/GoldScalper/panel-v2-<state>.png (PANEL_V2 §7).    |
//+------------------------------------------------------------------+
void PanelDebugScreenshot()
  {
   static int ticks = 0;
   if(InpDebugForceState == GS_FORCE_NONE || !InpShowPanel || MQLInfoInteger(MQL_TESTER) || ticks > 4)
      return;
   if(++ticks != 4)   // ~2 s after start, once the panel is drawn
      return;
   string st = "standby";
   if(InpDebugForceState == GS_FORCE_CLEARED)
      st = "cleared";
   else if(InpDebugForceState == GS_FORCE_LOCKED)
      st = "locked";
   const string file = "GoldScalper\\panel-v2-" + st + ".png";
   const int w = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   const int h = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS, 0);
   if(ChartScreenShot(0, file, w, h, ALIGN_LEFT))
      Print("GoldScalper: panel screenshot saved to MQL5\\Files\\", file);
   else
      Print("GoldScalper: panel screenshot failed (", GetLastError(), ")");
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
//| Panel helpers (display only).                                    |
//+------------------------------------------------------------------+
string PanelDot()   { return " " + ShortToString(0xB7) + " "; }
string PanelTimes() { return ShortToString(0xD7); }

string PanelMoney(const double v)
  {
   const string ccy = AccountInfoString(ACCOUNT_CURRENCY);
   const string m = GsMoney(MathAbs(v));
   const string sign = v < 0.0 ? "-" : "";
   return ccy == "USD" ? sign + "$" + m : sign + m + " " + ccy;
  }

//+------------------------------------------------------------------+
//| Footer news text: "News now · NFP", "News 21:30 · Retail Sales"  |
//| (yellow within 2 hours), "No USD news ahead", "News: no data".    |
//+------------------------------------------------------------------+
string PanelNewsLine(const datetime now, const bool black, const GsNewsEvent &cur, const bool hasNext,
                     const GsNewsEvent &next, bool &warn)
  {
   warn = false;
   if(!InpUseNews)
      return "News filter off";
   if(!g_news.HasData())
      return "News: no data";
   const string dot = PanelDot();
   if(black)
     {
      warn = true;
      return "News now" + dot + PanelShort(cur.title, 18);
     }
   if(!hasNext)
      return "No USD news ahead";
   warn = next.time - now <= 2 * 3600;
   string when = PanelHHMM(PanelDisplayTime(next.time));
   if(next.time - now >= 24 * 3600)
     {
      static string wd[7] = {"Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"};
      MqlDateTime t;
      TimeToStruct(PanelDisplayTime(next.time), t);
      when = wd[t.day_of_week] + " " + when;
     }
   return "News " + when + dot + PanelShort(next.title, 16);
  }

// Cut a title to n characters with an ellipsis.
string PanelShort(const string s, const int n)
  {
   return StringLen(s) <= n ? s : StringSubstr(s, 0, n - 1) + ShortToString(0x2026);
  }

// Whole money units for the compact card: 2030.54 -> "$2,031".
string PanelMoneyShort(const double v)
  {
   const string full = PanelMoney(MathRound(v));
   const int dot = StringFind(full, ".");
   return dot >= 0 ? StringSubstr(full, 0, dot) + StringSubstr(full, dot + 3) : full;
  }

// Server time -> owner's display time (InpDisplayGMTOffset, MYT = +8).
datetime PanelDisplayTime(const datetime server)
  {
   return g_sessions.ToGMT(server) + (datetime)(InpDisplayGMTOffset * 3600);
  }

string PanelHHMM(const datetime t) { return TimeToString(t, TIME_MINUTES); }

//+------------------------------------------------------------------+
//| Kill zone at server time `server`: the active one (and when it   |
//| closes) or the next one (and when it opens), in display time.    |
//+------------------------------------------------------------------+
struct PanelKz
  {
   bool              active;
   string            name;      // "London" / "NY" / ""
   datetime          at;        // display time: close if active, else open (0 = none)
   int               minutes;   // minutes from `server` until `at` (open only)
  };

void PanelKillZone(const datetime server, PanelKz &kz)
  {
   kz.active  = false;
   kz.name    = "";
   kz.at      = 0;
   kz.minutes = 0;
   const datetime gmt  = g_sessions.ToGMT(server);
   const long     g    = (long)gmt;
   const datetime day0 = (datetime)(g - g % 86400);
   const datetime off  = (datetime)(InpDisplayGMTOffset * 3600);

   string name;
   if(g_sessions.InKillZone(server, name))
     {
      const bool london = g_sessions.InLondonKZ(server);
      datetime e = day0 + (datetime)((london ? g_sessions.LondonEndMin() : g_sessions.NYEndMin()) * 60);
      if(e <= gmt)
         e += 86400;
      kz.active = true;
      kz.name   = london ? "London" : "NY";
      kz.at     = e + off;
      return;
     }
   datetime best = 0;
   for(int d = 0; d < 5 && best == 0; d++)
     {
      const datetime day = day0 + (datetime)(d * 86400);
      MqlDateTime t;
      TimeToStruct(day, t);
      if(t.day_of_week == 0 || t.day_of_week == 6)
         continue;   // no kill zones at the weekend
      const datetime lon = day + (datetime)(g_sessions.LondonStartMin() * 60);
      const datetime ny  = day + (datetime)(g_sessions.NYStartMin() * 60);
      if(lon > gmt && (best == 0 || lon < best))
        {
         best = lon;
         kz.name = "London";
        }
      if(ny > gmt && (best == 0 || ny < best))
        {
         best = ny;
         kz.name = "NY";
        }
     }
   if(best == 0)
      return;
   kz.at      = best + off;
   kz.minutes = (int)((long)(best - gmt) / 60);
  }

// "41 min", "3h 10m", or "Mon 15:00" when more than 12 hours away.
string PanelWhen(const PanelKz &kz)
  {
   if(kz.minutes < 60)
      return "in " + IntegerToString(kz.minutes) + " min";
   if(kz.minutes < 12 * 60)
      return "in " + IntegerToString(kz.minutes / 60) + "h " + IntegerToString(kz.minutes % 60) + "m";
   static string wd[7] = {"Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"};
   MqlDateTime t;
   TimeToStruct(kz.at, t);
   return wd[t.day_of_week] + " " + PanelHHMM(kz.at);
  }

//+------------------------------------------------------------------+
//| Build panel data and redraw (only if something changed).         |
//+------------------------------------------------------------------+
void RefreshAll(const bool force = false)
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

   if(!g_panelOn)
      return;

   const string   dot = PanelDot();
   const datetime now = TimeCurrent();
   GsDayStats st;
   g_gate.GetStats(st);
   const double balance = AccountInfoDouble(ACCOUNT_BALANCE);

   GsPanelData d;
   //--- Header + stats
   d.mode = GsModeName(InpMode);
   StringReplace(d.mode, "_", " ");
   d.debug      = InpDebugForceState != GS_FORCE_NONE;
   d.symLine    = _Symbol + dot + StringSubstr(EnumToString(_Period), 7) + dot + PanelHHMM(now);
   d.balance    = PanelMoneyShort(balance);
   d.pl         = (st.closedPL >= 0.0 ? "+" : "") + PanelMoney(st.closedPL);
   d.plNegative = st.closedPL < 0.0;
   d.risk       = PanelMoney(balance * g_risk.EffectiveRiskPct() / 100.0);

   //--- Gatekeeper grid. States come from the Gatekeeper's own checks,
   //    which Refresh() always adds in this order: kill zone, spread,
   //    news, trades, consecutive losses, daily loss.
   PanelKz kz;
   PanelKillZone(now, kz);
   const long   spread = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   const double lossLimit = st.dayStartBalance * g_gate.DailyLossPct() / 100.0;
   const double lossMoney = st.closedPL < 0.0 ? -st.closedPL : 0.0;

   d.cell[0].label = "Kill zone";
   d.cell[0].value = !InpOnlyKillZone ? "Off" : (kz.active ? kz.name : "Outside");
   d.cell[1].label = "Spread";
   d.cell[1].value = IntegerToString(spread) + "/" + IntegerToString(InpMaxSpreadPoints);
   d.cell[2].label = "News";
   GsNewsEvent nwsNow, nwsNext;
   nwsNow.time = 0;
   nwsNow.title = "";
   nwsNext.time = 0;
   nwsNext.title = "";
   const bool nwsBlack = InpUseNews && g_news.HasData() && g_news.Blackout(now, nwsNow);
   const bool nwsHasNext = InpUseNews && g_news.HasData() && g_news.Next(now, nwsNext);
   if(!InpUseNews)
      d.cell[2].value = "Off";
   else if(!g_news.HasData())
      d.cell[2].value = "No data";
   else if(nwsBlack)
      d.cell[2].value = "to " + PanelHHMM(PanelDisplayTime(nwsNow.time + (datetime)(InpNewsAfterMin * 60)));
   else if(nwsHasNext && nwsNext.time - now < 24 * 3600)
      d.cell[2].value = PanelHHMM(PanelDisplayTime(nwsNext.time));
   else
      d.cell[2].value = "Clear";
   d.cell[3].label = "Trades";
   d.cell[3].value = IntegerToString(st.trades) + "/" + IntegerToString(g_gate.MaxTrades());
   d.cell[4].label = "Streak";
   d.cell[4].value = IntegerToString(st.consecLosses) + "/" +
                     (g_gate.MaxConsecLoss() > 0 ? IntegerToString(g_gate.MaxConsecLoss()) : "Off");
   d.cell[5].label = "Day loss";
   d.cell[5].value = DoubleToString(st.lossPct, 1) + "%";
   for(int i = 0; i < 6; i++)
     {
      GsCheck c;
      d.cell[i].state = g_gate.GetCheck(i, c) ? c.state : GS_CHECK_WARN;
      d.cell[i].highlight = false;
     }
   d.cell[0].highlight = InpOnlyKillZone && kz.active;

   //--- State + reason (priority: Locked > Kill zone > USD news > Spread > Trades)
   const bool locked = g_gate.IsLocked();
   ENUM_GS_PANEL_STATE state = locked ? GS_PS_LOCKED : (g_gate.CanEnter() ? GS_PS_CLEARED : GS_PS_STANDBY);
   if(InpDebugForceState == GS_FORCE_STANDBY)
      state = GS_PS_STANDBY;
   else if(InpDebugForceState == GS_FORCE_CLEARED)
      state = GS_PS_CLEARED;
   else if(InpDebugForceState == GS_FORCE_LOCKED)
      state = GS_PS_LOCKED;

   string reason = "";
   if(state == GS_PS_LOCKED)
     {
      string why = "Locked for today";
      if(g_gate.MaxConsecLoss() > 0 && st.consecLosses >= g_gate.MaxConsecLoss())
         why = "Loss streak limit";
      else if(g_gate.DailyLossPct() > 0.0 && st.lossPct >= g_gate.DailyLossPct())
         why = "Daily loss limit";
      else if(g_gate.DailyTarget() > 0.0 && st.closedPL >= g_gate.DailyTarget())
         why = "Daily target reached";
      else if(InpDebugForceState == GS_FORCE_LOCKED)
         why = "Loss streak limit";
      const datetime until = locked ? g_gate.LockUntil() : (datetime)(g_sessions.DayStart(now) + 86400);
      reason = why + dot + "resumes " + PanelHHMM(PanelDisplayTime(until));
      if(InpDebugForceState == GS_FORCE_LOCKED)
         d.cell[4].state = GS_CHECK_FAIL;
     }
   else if(state == GS_PS_CLEARED)
     {
      reason = "All conditions met" + dot + "awaiting setup";
      if(InpDebugForceState == GS_FORCE_CLEARED)
         for(int i = 0; i < 6; i++)
            if(d.cell[i].state == GS_CHECK_FAIL)
               d.cell[i].state = GS_CHECK_OK;
     }
   else
     {
      if(InpDebugForceState == GS_FORCE_STANDBY)
         d.cell[0].state = GS_CHECK_FAIL;
      if(d.cell[0].state == GS_CHECK_FAIL)
         reason = "Outside kill zone" + (kz.name != "" && !kz.active ? dot + kz.name + " opens " + PanelHHMM(kz.at) : "");
      else if(d.cell[2].state == GS_CHECK_FAIL)
         reason = "USD news" + (nwsBlack ? dot + "blocked until " +
                  PanelHHMM(PanelDisplayTime(nwsNow.time + (datetime)(InpNewsAfterMin * 60))) : " blackout");
      else if(d.cell[1].state == GS_CHECK_FAIL)
         reason = "Spread too wide" + dot + d.cell[1].value + " pt";
      else if(d.cell[3].state == GS_CHECK_FAIL)
         reason = "Trade limit reached" + dot + d.cell[3].value + " today";
      else
         reason = "Conditions not met";
     }
   d.state = state;
   d.reason = reason;
   d.scoreMax = 6;
   d.score = 0;
   for(int i = 0; i < 6; i++)
      if(d.cell[i].state != GS_CHECK_FAIL)
         d.score++;

   //--- ORDER card: preview of what each button would send
   d.riskPct = g_risk.EffectiveRiskPct();
   const string atrTxt = "ATR" + PanelTimes() + DoubleToString(InpManualSL_ATR, 1);
   d.slLine = InpManualSLMode == GS_MANUAL_SL_SWING ? "Swing" + dot + atrTxt : atrTxt;
   d.tpLine = "RR " + DoubleToString(InpRR, 1);

   const double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   const double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   const double minSL = MinSLDistanceNow();
   for(int side = 0; side < 2; side++)
     {
      const bool   isBuy = side == 0;
      const double entry = isBuy ? ask : bid;
      double sl = 0.0;
      string how = "";
      GsLotResult lr;
      CRisk::ResetResult(lr);
      string lot = "-";
      string sub = "No valid SL";
      if(ManualStop(isBuy, entry, sl, how))
        {
         const double dist = isBuy ? entry - sl : sl - entry;
         const string ds = DoubleToString(dist, _Digits);
         if(dist < minSL)
            sub = "SL " + ds + " too close";
         else if(g_risk.CalcLot(dist, lr))
           {
            lot = DoubleToString(lr.lot, 2);
            sub = "SL " + ds + dot + PanelMoney(lr.riskMoney);
           }
         else
            sub = "SL " + ds + " too wide";
        }
      if(isBuy)
        {
         d.buyLot = lot;
         d.buySub = sub;
        }
      else
        {
         d.sellLot = lot;
         d.sellSub = sub;
        }
     }
   d.note = InpConfirmManual ? "Confirm dialog before each order" : "";
   d.noteWarn = false;
   if(state == GS_PS_STANDBY)
     {
      d.note = "Manual entry not advised" + dot + "alert only";
      d.noteWarn = true;
     }
   else if(state == GS_PS_LOCKED)
     {
      d.note = "Trading locked for this session";
      d.noteWarn = true;
     }
   //--- SEMI: TAKE SETUP button
   d.setupLive = false;
   d.setupTitle = "";
   d.setupSub = "";
   if(g_semiLive && TimeCurrent() >= g_semiUntil)
      g_semiLive = false;
   if(g_semiLive && InpMode == GS_MODE_SEMI)
     {
      const bool sb = g_semi.isBuy;
      const double se = sb ? ask : bid;
      const double sd = sb ? se - g_semi.sl : g_semi.sl - se;
      GsLotResult slr;
      CRisk::ResetResult(slr);
      const string slot = (sd > 0.0 && g_risk.CalcLot(sd, slr)) ? DoubleToString(slr.lot, 2) : "-";
      const long secLeft = (long)g_semiUntil - (long)TimeCurrent();
      const int left = secLeft > 0 ? (int)(secLeft / 60) : 0;
      d.setupLive  = true;
      d.setupTitle = "TAKE SETUP " + g_semiTag + dot + (sb ? "BUY " : "SELL ") + slot;
      d.setupSub   = "SL " + DoubleToString(g_semi.sl, _Digits) + dot + DoubleToString(GssR(g_semi), 1) + "R" + dot +
                     IntegerToString(left) + " min";
     }

   string manage = "";
   if(InpUseBE)
      manage += "BE " + DoubleToString(InpBE_AtR, 1) + "R";
   if(InpUsePartial)
      manage += (manage == "" ? "" : dot) + "Partial " + DoubleToString(InpTP1_R, 1) + "R";
   if(InpUseTrail)
      manage += (manage == "" ? "" : dot) + "Trail";
   d.manageLine = manage == "" ? "Off" : manage;

   //--- SESSION card (trading day = server day)
   d.trades    = st.trades;
   d.maxTrades = g_gate.MaxTrades();
   d.streak    = st.consecLosses;
   d.maxStreak = g_gate.MaxConsecLoss();
   d.lossText  = PanelMoneyShort(lossMoney) + "/" + DoubleToString(MathRound(lossLimit), 0);
   d.lossFrac  = lossLimit > 0.0 ? lossMoney / lossLimit : 0.0;

   //--- Footer: kill zone (left), news (right)
   if(state == GS_PS_LOCKED)
     {
      PanelKz nk;
      const datetime resumeAt = locked ? g_gate.LockUntil() : (datetime)(g_sessions.DayStart(now) + 86400);
      PanelKillZone(resumeAt, nk);
      d.footLeft  = nk.name == "" ? "Next session -" : "Next session " + PanelHHMM(nk.at);
      d.footRight = "Review journal first";
      d.footRightWarn = false;
     }
   else
     {
      if(kz.name == "")
         d.footLeft = "No session ahead";
      else if(kz.active)
         d.footLeft = kz.name + " session" + dot + "closes " + PanelHHMM(kz.at);
      else
         d.footLeft = kz.name + " session " + PanelWhen(kz);
      bool warn = false;
      d.footRight = PanelNewsLine(now, nwsBlack, nwsNow, nwsHasNext, nwsNext, warn);
      d.footRightWarn = warn;
     }

   g_panel.Update(d, force);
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
   if(id == CHARTEVENT_CHART_CHANGE)
     {
      g_panel.OnChartChange();
      RefreshAll(true);
      return;
     }
   // Only the click on the panel object itself is handled (one event per click,
   // so a single click can never send two orders).
   if(id != CHARTEVENT_OBJECT_CLICK || MQLInfoInteger(MQL_TESTER))
      return;
   const ENUM_GS_PANEL_ACTION a = g_panel.HitTest(sparam, lparam, dparam);
   switch(a)
     {
      case GS_PA_BUY:
      case GS_PA_SELL:
         // PANEL_V2: while LOCKED the buttons do nothing (the panel already
         // returns NONE when it shows LOCKED; this also covers a forced state).
         if(g_gate.IsLocked())
           {
            Print("GoldScalper: Gatekeeper locked - manual ", a == GS_PA_BUY ? "BUY" : "SELL", " ignored.");
            return;
           }
         ManualTrade(a == GS_PA_BUY);
         RefreshAll(true);
         break;
      case GS_PA_SETUP:
         if(g_gate.IsLocked() || !g_semiLive || InpMode != GS_MODE_SEMI)
            return;
         g_semiLive = false;   // one click = one attempt
         SetupTrade(g_semi, g_semiTag, false);
         RefreshAll(true);
         break;
      case GS_PA_TOGGLE:
         g_panel.Toggle();
         RefreshAll(true);
         break;
      case GS_PA_RISK_05:
      case GS_PA_RISK_1:
      case GS_PA_RISK_2:
        {
         const double pct = a == GS_PA_RISK_05 ? 0.5 : (a == GS_PA_RISK_1 ? 1.0 : 2.0);
         if(g_risk.SetRiskPct(pct))
            PrintFormat("GoldScalper: risk per trade set to %.1f%% from the panel (hard cap %.1f%%, until EA restart)",
                        g_risk.EffectiveRiskPct(), GS_HARD_MAX_RISK_PCT);
         RefreshAll(true);
         break;
        }
      default:
         break;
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
