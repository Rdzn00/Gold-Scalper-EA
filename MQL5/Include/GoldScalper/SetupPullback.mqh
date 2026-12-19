//+------------------------------------------------------------------+
//| SetupPullback.mqh — Setup C: trend pullback (intraday H1)        |
//| Gold Scalper Toolkit (SPEC §5C, research setup, default OFF)     |
//|                                                                  |
//| Evaluated once per CLOSED H1 bar (no look-ahead):                |
//|  1. Trend (last closed bar of TrendTF): close above EMA(trend)   |
//|     and that EMA higher than SlopeBars bars ago -> up (mirror).  |
//|  2. Pullback: one of the last PBLookback H1 bars (this one too)  |
//|     touched the H1 EMA(pullback): low <= EMA (up trend).         |
//|  3. Trigger: this H1 bar closes above the previous bar's high,   |
//|     above the EMA, and bullish (close > open). Mirror for sells. |
//|  4. Entry: market at that close. SL: lowest low of the last      |
//|     SwingBars H1 bars - SLBuffer x ATR(H1). SL distance must be  |
//|     MinSL..MaxSL x ATR(H1), else no trade. TP: RR.               |
//|  5. One signal at a time (the next waits for the last to end).   |
//| Reports signals as GsSweepSignal (level name "PB EMAxx") and     |
//| scores them on M5 bar data for up to 48 hours.                   |
//+------------------------------------------------------------------+
#ifndef GS_SETUPPULLBACK_MQH
#define GS_SETUPPULLBACK_MQH

#include <GoldScalper/SetupSweep.mqh>

enum ENUM_GS_PB_TREND
  {
   GS_PB_TREND_H4 = 0,   // H4
   GS_PB_TREND_D1 = 1    // D1
  };

struct GsPbParams
  {
   ENUM_GS_PB_TREND  trendTF;
   int               trendEMA;      // 50
   int               slopeBars;     // EMA compared with this many trend bars ago
   int               pbEMA;         // H1 EMA the pullback must touch (20 / 50)
   int               pbLookback;    // H1 bars searched for the touch
   int               swingBars;     // H1 bars for the SL swing
   double            slBufferATR;   // x ATR(H1)
   double            minSLATR;      // x ATR(H1)
   double            maxSLATR;      // x ATR(H1)
   double            rr;
  };

class CSetupPullback
  {
private:
   string            m_symbol;
   CSessions        *m_sessions;
   GsPbParams        m_p;
   int               m_emaTrend;
   int               m_emaPb;
   int               m_atrH1;
   ENUM_TIMEFRAMES   m_tf;
   datetime          m_lastH1;

   GsSweepSignal     m_sig;
   bool              m_open;
   int               m_nextId;
   bool              m_newSignal;
   bool              m_newOutcome;

   int               m_cBars;
   int               m_cTrend;
   int               m_cPullback;
   int               m_cTrigger;
   int               m_cSignal;
   int               m_cSLSmall;
   int               m_cSLBig;
   int               m_cBusy;
   int               m_cWin;
   int               m_cLoss;
   CRScore           m_score;

   void              FollowOpen(const MqlRates &bar);
   void              OnH1Close(const datetime h1Time);
   int               TrendDir(const datetime closeTime);

public:
                     CSetupPullback(void);
                    ~CSetupPullback(void) { Deinit(); }
   bool              Init(const string symbol, CSessions *sessions, const GsPbParams &p);
   void              Deinit(void);
   void              OnBar(const datetime barTime);   // closed M5 bar
   bool              TakeNewSignal(GsSweepSignal &s);
   bool              TakeNewOutcome(GsSweepSignal &s);
   string            Funnel(void) const;
   string            Diagnostics(void) const { return m_score.Report(); }
  };

//+------------------------------------------------------------------+
CSetupPullback::CSetupPullback(void) : m_symbol(""), m_sessions(NULL), m_emaTrend(INVALID_HANDLE),
   m_emaPb(INVALID_HANDLE), m_atrH1(INVALID_HANDLE), m_tf(PERIOD_H4), m_lastH1(0), m_open(false),
   m_nextId(200001), m_newSignal(false), m_newOutcome(false), m_cBars(0), m_cTrend(0), m_cPullback(0),
   m_cTrigger(0), m_cSignal(0), m_cSLSmall(0), m_cSLBig(0), m_cBusy(0), m_cWin(0), m_cLoss(0)
  {
   ZeroMemory(m_p);
   m_sig.id = 0;
   m_sig.outcome = GS_OUT_NONE;
   m_score.SetNames("Long", "Short", "07-16 GMT", "Other hours");
   m_score.SetMaxBars(576);   // 48 hours of M5 bars
  }

//+------------------------------------------------------------------+
bool CSetupPullback::Init(const string symbol, CSessions *sessions, const GsPbParams &p)
  {
   m_symbol   = symbol;
   m_sessions = sessions;
   m_p        = p;
   if(m_p.trendEMA < 2)
      m_p.trendEMA = 50;
   if(m_p.pbEMA < 2)
      m_p.pbEMA = 20;
   if(m_p.slopeBars < 1)
      m_p.slopeBars = 3;
   if(m_p.pbLookback < 1)
      m_p.pbLookback = 5;
   if(m_p.swingBars < 2)
      m_p.swingBars = 5;
   m_tf = m_p.trendTF == GS_PB_TREND_D1 ? PERIOD_D1 : PERIOD_H4;
   m_emaTrend = iMA(m_symbol, m_tf, m_p.trendEMA, 0, MODE_EMA, PRICE_CLOSE);
   m_emaPb    = iMA(m_symbol, PERIOD_H1, m_p.pbEMA, 0, MODE_EMA, PRICE_CLOSE);
   m_atrH1    = iATR(m_symbol, PERIOD_H1, 14);
   return m_emaTrend != INVALID_HANDLE && m_emaPb != INVALID_HANDLE && m_atrH1 != INVALID_HANDLE;
  }

void CSetupPullback::Deinit(void)
  {
   if(m_emaTrend != INVALID_HANDLE)
      IndicatorRelease(m_emaTrend);
   if(m_emaPb != INVALID_HANDLE)
      IndicatorRelease(m_emaPb);
   if(m_atrH1 != INVALID_HANDLE)
      IndicatorRelease(m_atrH1);
   m_emaTrend = INVALID_HANDLE;
   m_emaPb = INVALID_HANDLE;
   m_atrH1 = INVALID_HANDLE;
  }

//+------------------------------------------------------------------+
void CSetupPullback::OnBar(const datetime barTime)
  {
   MqlRates r[];
   if(CopyRates(m_symbol, PERIOD_M5, barTime, 1, r) != 1 || r[0].time != barTime)
      return;
   m_score.OnBar(r[0]);
   FollowOpen(r[0]);

   //--- The H1 bar that contains this M5 bar is complete when this is its last M5 bar.
   const datetime closeTime = barTime + PeriodSeconds(PERIOD_M5);
   const datetime h1Time = barTime - (datetime)((long)barTime % 3600);
   if((long)closeTime % 3600 != 0 || h1Time == m_lastH1)
      return;
   m_lastH1 = h1Time;
   OnH1Close(h1Time);
  }

//+------------------------------------------------------------------+
void CSetupPullback::FollowOpen(const MqlRates &bar)
  {
   if(!m_open)
      return;
   const bool buy = m_sig.isBuy;
   const bool slHit = buy ? bar.low <= m_sig.sl : bar.high >= m_sig.sl;
   const bool tpHit = buy ? bar.high >= m_sig.tp : bar.low <= m_sig.tp;
   if(!slHit && !tpHit)
      return;
   m_sig.outcome = slHit ? GS_OUT_LOSS : GS_OUT_WIN;   // SL first when both
   m_sig.outcomeTime = bar.time;
   if(slHit)
      m_cLoss++;
   else
      m_cWin++;
   m_newOutcome = true;
   m_open = false;
  }

//+------------------------------------------------------------------+
//| +1 up, -1 down, 0 none, from the trend TF bar closed by          |
//| closeTime.                                                       |
//+------------------------------------------------------------------+
int CSetupPullback::TrendDir(const datetime closeTime)
  {
   const int tfSec = PeriodSeconds(m_tf);
   const int shift = iBarShift(m_symbol, m_tf, closeTime - tfSec, false);
   if(shift < 0)
      return 0;
   double ema[];
   const int need = m_p.slopeBars + 1;
   if(CopyBuffer(m_emaTrend, 0, shift, need, ema) != need)
      return 0;
   const double c = iClose(m_symbol, m_tf, shift);
   const double now = ema[need - 1];
   const double then = ema[0];
   if(c > now && now > then)
      return 1;
   if(c < now && now < then)
      return -1;
   return 0;
  }

//+------------------------------------------------------------------+
void CSetupPullback::OnH1Close(const datetime h1Time)
  {
   m_cBars++;
   const int n = (m_p.pbLookback > m_p.swingBars ? m_p.pbLookback : m_p.swingBars) + 1;
   MqlRates h[];
   if(CopyRates(m_symbol, PERIOD_H1, h1Time, n, h) != n || h[n - 1].time != h1Time)
      return;
   double ema[];
   if(CopyBuffer(m_emaPb, 0, h1Time, n, ema) != n)
      return;
   double atrB[];
   if(CopyBuffer(m_atrH1, 0, h1Time, 1, atrB) != 1 || atrB[0] <= 0.0)
      return;
   const double atr = atrB[0];

   const int dir = TrendDir(h1Time + 3600);
   if(dir == 0)
      return;
   m_cTrend++;

   //--- 2. Pullback touch in the last PBLookback bars (this one included)
   bool touched = false;
   for(int i = n - m_p.pbLookback; i < n; i++)
      if(dir > 0 ? h[i].low <= ema[i] : h[i].high >= ema[i])
         touched = true;
   if(!touched)
      return;
   m_cPullback++;

   //--- 3. Trigger
   const MqlRates cur = h[n - 1];
   const MqlRates prev = h[n - 2];
   const bool up = dir > 0;
   const bool trig = up ? (cur.close > prev.high && cur.close > ema[n - 1] && cur.close > cur.open)
                        : (cur.close < prev.low && cur.close < ema[n - 1] && cur.close < cur.open);
   if(!trig)
      return;
   m_cTrigger++;
   if(m_open)
     {
      m_cBusy++;
      return;
     }

   //--- 4. SL from the swing
   double ext = up ? cur.low : cur.high;
   for(int i = n - m_p.swingBars; i < n; i++)
      ext = up ? MathMin(ext, h[i].low) : MathMax(ext, h[i].high);
   const double entry = cur.close;
   const double sl = up ? ext - m_p.slBufferATR * atr : ext + m_p.slBufferATR * atr;
   const double dist = up ? entry - sl : sl - entry;
   if(dist < m_p.minSLATR * atr)
     {
      m_cSLSmall++;
      return;
     }
   if(m_p.maxSLATR > 0.0 && dist > m_p.maxSLATR * atr)
     {
      m_cSLBig++;
      return;
     }

   const datetime sigTime = h1Time + 3600;
   m_sig.id          = m_nextId++;
   m_sig.isBuy       = up;
   m_sig.levelName   = "PB EMA" + IntegerToString(m_p.pbEMA);
   m_sig.level       = ema[n - 1];
   m_sig.extreme     = ext;
   m_sig.entry       = NormalizeDouble(entry, _Digits);
   m_sig.sl          = NormalizeDouble(sl, _Digits);
   m_sig.tp          = NormalizeDouble(up ? entry + m_p.rr * dist : entry - m_p.rr * dist, _Digits);
   m_sig.fvgLo       = 0.0;
   m_sig.fvgHi       = 0.0;
   m_sig.sweepTime   = h[n - m_p.swingBars].time;
   m_sig.confirmTime = h1Time;
   m_sig.expiry      = sigTime;
   m_sig.entryMode   = GS_ENTRY_MARKET_BOS;
   m_sig.outcome     = GS_OUT_NONE;
   m_sig.outcomeTime = 0;
   m_open = true;
   m_newSignal = true;
   m_cSignal++;

   MqlDateTime g;
   TimeToStruct(m_sessions != NULL ? m_sessions.ToGMT(sigTime) : sigTime, g);
   m_score.Add(up, m_sig.entry, m_sig.sl,
               SymbolInfoInteger(m_symbol, SYMBOL_SPREAD) * SymbolInfoDouble(m_symbol, SYMBOL_POINT),
               up ? 0 : 1, (g.hour >= 7 && g.hour < 16) ? 0 : 1);
  }

//+------------------------------------------------------------------+
bool CSetupPullback::TakeNewSignal(GsSweepSignal &s)
  {
   if(!m_newSignal)
      return false;
   m_newSignal = false;
   s = m_sig;
   return true;
  }

bool CSetupPullback::TakeNewOutcome(GsSweepSignal &s)
  {
   if(!m_newOutcome)
      return false;
   m_newOutcome = false;
   s = m_sig;
   return true;
  }

//+------------------------------------------------------------------+
string CSetupPullback::Funnel(void) const
  {
   const int closed = m_cWin + m_cLoss;
   const double net = m_cWin * m_p.rr - m_cLoss;
   return StringFormat("[trend %s EMA%d, pullback H1 EMA%d, lookback %d, swing %d, SL %.1f-%.1fATR, RR %.1f] "
                       "H1 bars %d -> in trend %d -> pullback %d -> trigger %d -> signals %d | "
                       "skipped: busy %d, SL small %d, SL big %d | bar data: win %d, loss %d, %s",
                       m_tf == PERIOD_D1 ? "D1" : "H4", m_p.trendEMA, m_p.pbEMA, m_p.pbLookback, m_p.swingBars,
                       m_p.minSLATR, m_p.maxSLATR, m_p.rr, m_cBars, m_cTrend, m_cPullback, m_cTrigger, m_cSignal,
                       m_cBusy, m_cSLSmall, m_cSLBig, m_cWin, m_cLoss,
                       closed > 0 ? StringFormat("net %+.1fR (%.2fR/trade)", net, net / closed) : "no closed trades");
  }

#endif // GS_SETUPPULLBACK_MQH
