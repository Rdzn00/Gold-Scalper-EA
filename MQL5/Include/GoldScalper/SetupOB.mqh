//+------------------------------------------------------------------+
//| SetupOB.mqh — Setup D: SMC order block retest (intraday H1)      |
//| Gold Scalper Toolkit (SPEC §5D, research setup, default OFF)     |
//|                                                                  |
//| Own implementation of common Smart Money Concepts definitions    |
//| (swing legs, BOS / CHoCH, order block), the same ideas as the    |
//| public "Smart Money Concepts" indicators. Closed bars only.      |
//|                                                                  |
//| At each closed H1 bar:                                           |
//|  1. Swing legs: the bar PivotLen bars ago is a swing high when   |
//|     its high is above every high after it (PivotLen bars); a     |
//|     swing high is recorded when the leg turns bearish (mirror    |
//|     for lows).                                                   |
//|  2. Structure break: a close crossing above the last uncrossed   |
//|     swing high = bullish break; CHoCH if the structure trend was |
//|     bearish, else BOS. Mirror for bearish.                       |
//|  3. Order block: between the swing bar and the break bar, the    |
//|     bar with the lowest low (bullish; bars >= 2 x ATR(200) are   |
//|     ignored). Zone = that bar's high / low.                      |
//|  4. Retest (on M5 bars, up to RetestBars H1 bars): a buy limit   |
//|     at the OB top; SL = OB bottom - SLBuffer x ATR(H1). The      |
//|     setup is dropped after RetestBars, on an opposite break, or  |
//|     when a newer OB replaces it.                                 |
//|  5. SL distance 0.5-3.0 x ATR(H1), else no trade. One at a time. |
//| A fill that also reaches the SL in the same M5 bar is a loss.    |
//+------------------------------------------------------------------+
#ifndef GS_SETUPOB_MQH
#define GS_SETUPOB_MQH

#include <GoldScalper/SetupSweep.mqh>

struct GsObParams
  {
   int               pivotLen;      // swing leg length (H1 bars)
   bool              chochOnly;     // trade only CHoCH breaks
   int               retestBars;    // H1 bars the OB waits for a retest
   double            slBufferATR;   // x ATR(H1)
   double            minSLATR;
   double            maxSLATR;
   double            rr;
  };

struct GsObSwing
  {
   double            level;
   datetime          time;
   bool              crossed;
   bool              valid;
  };

class CSetupOB
  {
private:
   string            m_symbol;
   GsObParams        m_p;
   int               m_atr14;
   int               m_atr200;
   datetime          m_lastH1;

   int               m_leg;          // 1 bullish leg, 0 bearish leg, -1 unknown
   int               m_trend;        // +1 / -1 / 0 structure trend
   GsObSwing         m_hi;
   GsObSwing         m_lo;

   //--- pending order block
   bool              m_pend;
   bool              m_pBuy;
   bool              m_pChoch;
   double            m_pTop;
   double            m_pBot;
   double            m_pAtr;
   datetime          m_pFrom;        // valid from (server time)
   datetime          m_pUntil;
   datetime          m_pObTime;

   GsSweepSignal     m_sig;
   bool              m_open;
   int               m_nextId;
   bool              m_newSignal;
   bool              m_newOutcome;

   int               m_cBars;
   int               m_cBos;
   int               m_cChoch;
   int               m_cOb;
   int               m_cFill;
   int               m_cExpire;
   int               m_cReplace;
   int               m_cOpp;
   int               m_cSLSmall;
   int               m_cSLBig;
   int               m_cBusy;
   int               m_cSameBar;
   int               m_cWin;
   int               m_cLoss;
   CRScore           m_score;

   void              FollowOpen(const MqlRates &bar);
   void              CheckPending(const MqlRates &bar);
   void              OnH1Close(const datetime h1Time);
   void              OnBreak(const bool bull, const GsObSwing &sw, const datetime h1Time, const double atr);

public:
                     CSetupOB(void);
                    ~CSetupOB(void) { Deinit(); }
   bool              Init(const string symbol, const GsObParams &p);
   void              Deinit(void);
   void              OnBar(const datetime barTime);   // closed M5 bar
   bool              TakeNewSignal(GsSweepSignal &s);
   bool              TakeNewOutcome(GsSweepSignal &s);
   string            Funnel(void) const;
   string            Diagnostics(void) const { return m_score.Report(); }
  };

//+------------------------------------------------------------------+
CSetupOB::CSetupOB(void) : m_symbol(""), m_atr14(INVALID_HANDLE), m_atr200(INVALID_HANDLE), m_lastH1(0),
   m_leg(-1), m_trend(0), m_pend(false), m_pBuy(true), m_pChoch(false), m_pTop(0.0), m_pBot(0.0), m_pAtr(0.0),
   m_pFrom(0), m_pUntil(0), m_pObTime(0), m_open(false), m_nextId(300001), m_newSignal(false),
   m_newOutcome(false), m_cBars(0), m_cBos(0), m_cChoch(0), m_cOb(0), m_cFill(0), m_cExpire(0),
   m_cReplace(0), m_cOpp(0), m_cSLSmall(0), m_cSLBig(0), m_cBusy(0), m_cSameBar(0), m_cWin(0), m_cLoss(0)
  {
   ZeroMemory(m_p);
   ZeroMemory(m_hi);
   ZeroMemory(m_lo);
   m_sig.id = 0;
   m_sig.outcome = GS_OUT_NONE;
   m_score.SetNames("Long", "Short", "CHoCH", "BOS");
   m_score.SetMaxBars(576);   // 48 hours of M5 bars
  }

//+------------------------------------------------------------------+
bool CSetupOB::Init(const string symbol, const GsObParams &p)
  {
   m_symbol = symbol;
   m_p = p;
   if(m_p.pivotLen < 2)
      m_p.pivotLen = 20;
   if(m_p.retestBars < 1)
      m_p.retestBars = 48;
   m_atr14  = iATR(m_symbol, PERIOD_H1, 14);
   m_atr200 = iATR(m_symbol, PERIOD_H1, 200);
   return m_atr14 != INVALID_HANDLE && m_atr200 != INVALID_HANDLE;
  }

void CSetupOB::Deinit(void)
  {
   if(m_atr14 != INVALID_HANDLE)
      IndicatorRelease(m_atr14);
   if(m_atr200 != INVALID_HANDLE)
      IndicatorRelease(m_atr200);
   m_atr14 = INVALID_HANDLE;
   m_atr200 = INVALID_HANDLE;
  }

//+------------------------------------------------------------------+
void CSetupOB::OnBar(const datetime barTime)
  {
   MqlRates r[];
   if(CopyRates(m_symbol, PERIOD_M5, barTime, 1, r) != 1 || r[0].time != barTime)
      return;
   m_score.OnBar(r[0]);
   FollowOpen(r[0]);
   CheckPending(r[0]);

   const datetime closeTime = barTime + PeriodSeconds(PERIOD_M5);
   const datetime h1Time = barTime - (datetime)((long)barTime % 3600);
   if((long)closeTime % 3600 != 0 || h1Time == m_lastH1)
      return;
   m_lastH1 = h1Time;
   OnH1Close(h1Time);
  }

//+------------------------------------------------------------------+
void CSetupOB::FollowOpen(const MqlRates &bar)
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
//| Retest of the pending order block on one closed M5 bar.          |
//+------------------------------------------------------------------+
void CSetupOB::CheckPending(const MqlRates &bar)
  {
   if(!m_pend || bar.time < m_pFrom)
      return;
   if(bar.time >= m_pUntil)
     {
      m_pend = false;
      m_cExpire++;
      return;
     }
   const bool buy = m_pBuy;
   const bool touch = buy ? bar.low <= m_pTop : bar.high >= m_pBot;
   if(!touch)
      return;
   m_pend = false;
   if(m_open)
     {
      m_cBusy++;
      return;
     }
   const double limit = buy ? m_pTop : m_pBot;
   const double entry = buy ? MathMin(bar.open, limit) : MathMax(bar.open, limit);
   const double sl = buy ? m_pBot - m_p.slBufferATR * m_pAtr : m_pTop + m_p.slBufferATR * m_pAtr;
   const double dist = buy ? entry - sl : sl - entry;
   if(dist <= 0.0 || dist < m_p.minSLATR * m_pAtr)
     {
      m_cSLSmall++;
      return;
     }
   if(m_p.maxSLATR > 0.0 && dist > m_p.maxSLATR * m_pAtr)
     {
      m_cSLBig++;
      return;
     }
   m_cFill++;
   const double spread = SymbolInfoInteger(m_symbol, SYMBOL_SPREAD) * SymbolInfoDouble(m_symbol, SYMBOL_POINT);
   const int catA = buy ? 0 : 1;
   const int catB = m_pChoch ? 0 : 1;

   m_sig.id          = m_nextId++;
   m_sig.isBuy       = buy;
   m_sig.levelName   = m_pChoch ? "OB CHoCH" : "OB BOS";
   m_sig.level       = limit;
   m_sig.extreme     = buy ? m_pBot : m_pTop;
   m_sig.entry       = NormalizeDouble(entry, _Digits);
   m_sig.sl          = NormalizeDouble(sl, _Digits);
   m_sig.tp          = NormalizeDouble(buy ? entry + m_p.rr * dist : entry - m_p.rr * dist, _Digits);
   m_sig.fvgLo       = m_pBot;
   m_sig.fvgHi       = m_pTop;
   m_sig.sweepTime   = m_pObTime;
   m_sig.confirmTime = bar.time;
   m_sig.expiry      = bar.time;
   m_sig.entryMode   = GS_ENTRY_MARKET_BOS;
   m_sig.outcome     = GS_OUT_NONE;
   m_sig.outcomeTime = 0;
   m_newSignal = true;

   if(buy ? bar.low <= sl : bar.high >= sl)
     {
      //--- filled and stopped inside the same M5 bar
      m_cSameBar++;
      m_cLoss++;
      m_score.AddStopped(m_sig.entry, m_sig.sl, spread, bar.time, catA, catB);
      m_sig.outcome = GS_OUT_LOSS;
      m_sig.outcomeTime = bar.time;
      m_newOutcome = true;
      return;
     }
   m_score.Add(buy, m_sig.entry, m_sig.sl, spread, catA, catB);
   m_open = true;
  }

//+------------------------------------------------------------------+
void CSetupOB::OnH1Close(const datetime h1Time)
  {
   m_cBars++;
   const int L = m_p.pivotLen;
   MqlRates h[];
   if(CopyRates(m_symbol, PERIOD_H1, h1Time, L + 2, h) != L + 2 || h[L + 1].time != h1Time)
      return;
   double atrB[];
   if(CopyBuffer(m_atr14, 0, h1Time, 1, atrB) != 1 || atrB[0] <= 0.0)
      return;
   const double atr = atrB[0];

   //--- 1. Swing legs: candidate = h[1] (L bars before the current bar h[L + 1])
   double hh = -DBL_MAX;
   double ll = DBL_MAX;
   for(int i = 2; i <= L + 1; i++)
     {
      hh = MathMax(hh, h[i].high);
      ll = MathMin(ll, h[i].low);
     }
   int leg = m_leg;
   if(h[1].high > hh)
      leg = 0;          // bearish leg starts: h[1] is a swing high
   else if(h[1].low < ll)
      leg = 1;          // bullish leg starts: h[1] is a swing low
   if(leg != m_leg && m_leg != -1)
     {
      if(leg == 0)
        {
         m_hi.level = h[1].high;
         m_hi.time = h[1].time;
         m_hi.crossed = false;
         m_hi.valid = true;
        }
      else
        {
         m_lo.level = h[1].low;
         m_lo.time = h[1].time;
         m_lo.crossed = false;
         m_lo.valid = true;
        }
     }
   m_leg = leg;

   //--- 2. Structure breaks on the current close
   const MqlRates cur = h[L + 1];
   const MqlRates prev = h[L];
   if(m_hi.valid && !m_hi.crossed && cur.close > m_hi.level && prev.close <= m_hi.level)
     {
      m_hi.crossed = true;
      OnBreak(true, m_hi, h1Time, atr);
     }
   if(m_lo.valid && !m_lo.crossed && cur.close < m_lo.level && prev.close >= m_lo.level)
     {
      m_lo.crossed = true;
      OnBreak(false, m_lo, h1Time, atr);
     }
  }

//+------------------------------------------------------------------+
void CSetupOB::OnBreak(const bool bull, const GsObSwing &sw, const datetime h1Time, const double atr)
  {
   const bool choch = bull ? m_trend < 0 : m_trend > 0;
   m_trend = bull ? 1 : -1;
   if(choch)
      m_cChoch++;
   else
      m_cBos++;
   if(m_pend && m_pBuy != bull)
     {
      m_pend = false;   // opposite break kills the waiting OB
      m_cOpp++;
     }
   if(m_p.chochOnly && !choch)
      return;

   //--- 3. Order block between the swing bar and the break bar (break bar excluded)
   MqlRates b[];
   const int n = CopyRates(m_symbol, PERIOD_H1, sw.time, h1Time, b);
   if(n < 2)
      return;
   double a200[];
   const bool haveA = CopyBuffer(m_atr200, 0, sw.time, h1Time, a200) == n;
   int best = -1;
   double bestV = bull ? DBL_MAX : -DBL_MAX;
   for(int i = 0; i < n - 1; i++)
     {
      const bool wild = haveA && a200[i] > 0.0 && (b[i].high - b[i].low) >= 2.0 * a200[i];
      if(wild)
         continue;
      if(bull ? b[i].low < bestV : b[i].high > bestV)
        {
         bestV = bull ? b[i].low : b[i].high;
         best = i;
        }
     }
   if(best < 0)
      return;
   if(m_pend)
      m_cReplace++;
   m_cOb++;
   m_pend    = true;
   m_pBuy    = bull;
   m_pChoch  = choch;
   m_pTop    = b[best].high;
   m_pBot    = b[best].low;
   m_pAtr    = atr;
   m_pObTime = b[best].time;
   m_pFrom   = h1Time + 3600;
   m_pUntil  = m_pFrom + (datetime)(m_p.retestBars * 3600);
  }

//+------------------------------------------------------------------+
bool CSetupOB::TakeNewSignal(GsSweepSignal &s)
  {
   if(!m_newSignal)
      return false;
   m_newSignal = false;
   s = m_sig;
   return true;
  }

bool CSetupOB::TakeNewOutcome(GsSweepSignal &s)
  {
   if(!m_newOutcome || m_newSignal)
      return false;   // the signal is reported before its outcome
   m_newOutcome = false;
   s = m_sig;
   return true;
  }

//+------------------------------------------------------------------+
string CSetupOB::Funnel(void) const
  {
   const int closed = m_cWin + m_cLoss;
   const double net = m_cWin * m_p.rr - m_cLoss;
   return StringFormat("[pivot %d H1, %s, retest %d H1 bars, SL buffer %.1f, SL %.1f-%.1fATR, RR %.1f] "
                       "H1 bars %d -> breaks: BOS %d, CHoCH %d -> OBs %d -> filled %d | dropped: "
                       "expired %d, replaced %d, opposite break %d, busy %d, SL small %d, SL big %d | same-bar SL %d | "
                       "bar data: win %d, loss %d, %s",
                       m_p.pivotLen, m_p.chochOnly ? "CHoCH only" : "BOS + CHoCH", m_p.retestBars, m_p.slBufferATR,
                       m_p.minSLATR, m_p.maxSLATR, m_p.rr, m_cBars, m_cBos, m_cChoch, m_cOb, m_cFill,
                       m_cExpire, m_cReplace, m_cOpp, m_cBusy, m_cSLSmall, m_cSLBig, m_cSameBar, m_cWin, m_cLoss,
                       closed > 0 ? StringFormat("net %+.1fR (%.2fR/trade)", net, net / closed) : "no closed trades");
  }

#endif // GS_SETUPOB_MQH
