//+------------------------------------------------------------------+
//| SetupAsiaMR.mqh — Setup E: Asia session mean reversion (M5)      |
//| Gold Scalper Toolkit (SPEC §5E, research setup, default OFF)     |
//|                                                                  |
//| Closed M5 bars only:                                             |
//|  1. Window: the bar closes inside [WindowStart, WindowEnd) GMT.  |
//|  2. Bands: SMA(BBPeriod) +/- BBDev x stdev of the last BBPeriod  |
//|     closes (this bar included).                                  |
//|  3. Signal: close above the upper band -> SELL, below the lower  |
//|     band -> BUY (fade back to the mean).                         |
//|  4. Optional trend filter: skip when the last closed H1 close is |
//|     more than TrendMaxATR x ATR(H1) away from the H1 EMA50.      |
//|  5. Entry: market at the close. TP = the SMA (fixed at the       |
//|     signal). SL = entry -/+ SLATR x ATR(M5).                     |
//|  6. Exit: SL (checked first in a bar), TP, or MaxBars M5 bars    |
//|     (close of that bar). One trade at a time.                    |
//| Each trade's R is scored on bar data after the spread at the     |
//| signal, and again with StressPts extra points of cost (Asia      |
//| spreads are often wider than the data's fixed spread).           |
//+------------------------------------------------------------------+
#ifndef GS_SETUPASIAMR_MQH
#define GS_SETUPASIAMR_MQH

#include <GoldScalper/SetupSweep.mqh>

struct GsMrParams
  {
   int               winStart;      // minutes of the GMT day
   int               winEnd;
   int               bbPeriod;
   double            bbDev;
   double            slATR;         // x ATR(M5, 14)
   int               maxBars;       // M5 bars before the time exit
   bool              trendFilter;
   double            trendMaxATR;   // x ATR(H1, 14) from the H1 EMA50
   int               stressPts;     // extra cost (points) for the stressed score
  };

class CSetupAsiaMR
  {
private:
   string            m_symbol;
   CSessions        *m_sessions;
   GsMrParams        m_p;
   int               m_atr;
   int               m_ema1;
   int               m_atr1;

   GsSweepSignal     m_sig;
   bool              m_open;
   int               m_bars;
   double            m_dist;
   double            m_costR;
   double            m_stressR;
   int               m_nextId;
   bool              m_newSignal;
   bool              m_newOutcome;

   int               m_cWin;         // M5 bars in the window
   int               m_cTouch;       // closes outside a band
   int               m_cTrend;       // skipped by the trend filter
   int               m_cBusy;
   int               m_cSignal;
   int               m_cTP;
   int               m_cSL;
   int               m_cTime;
   //--- results: [0] base cost, [1] stressed cost
   double            m_sum[2];
   double            m_pos[2];
   double            m_neg[2];
   double            m_tpRSum;
   double            m_ySum[40];
   int               m_yN[40];
   double            m_dSum[2];      // base R: long / short
   int               m_dN[2];

   bool              InWindow(const datetime closeTime) const;
   void              Finish(const MqlRates &bar, const double grossR, const ENUM_GS_SWEEP_OUTCOME out);

public:
                     CSetupAsiaMR(void);
                    ~CSetupAsiaMR(void) { Deinit(); }
   bool              Init(const string symbol, CSessions *sessions, const GsMrParams &p);
   void              Deinit(void);
   void              OnBar(const datetime barTime);   // closed M5 bar
   bool              TakeNewSignal(GsSweepSignal &s);
   bool              TakeNewOutcome(GsSweepSignal &s);
   string            Funnel(void) const;
   string            Diagnostics(void) const;
  };

//+------------------------------------------------------------------+
CSetupAsiaMR::CSetupAsiaMR(void) : m_symbol(""), m_sessions(NULL), m_atr(INVALID_HANDLE), m_ema1(INVALID_HANDLE),
   m_atr1(INVALID_HANDLE), m_open(false), m_bars(0), m_dist(0.0), m_costR(0.0), m_stressR(0.0), m_nextId(400001),
   m_newSignal(false), m_newOutcome(false), m_cWin(0), m_cTouch(0), m_cTrend(0), m_cBusy(0), m_cSignal(0), m_cTP(0),
   m_cSL(0), m_cTime(0), m_tpRSum(0.0)
  {
   ZeroMemory(m_p);
   ArrayInitialize(m_sum, 0.0);
   ArrayInitialize(m_pos, 0.0);
   ArrayInitialize(m_neg, 0.0);
   ArrayInitialize(m_ySum, 0.0);
   ArrayInitialize(m_yN, 0);
   ArrayInitialize(m_dSum, 0.0);
   ArrayInitialize(m_dN, 0);
   m_sig.id = 0;
   m_sig.outcome = GS_OUT_NONE;
  }

//+------------------------------------------------------------------+
bool CSetupAsiaMR::Init(const string symbol, CSessions *sessions, const GsMrParams &p)
  {
   m_symbol   = symbol;
   m_sessions = sessions;
   m_p        = p;
   if(m_p.bbPeriod < 5)
      m_p.bbPeriod = 20;
   if(m_p.maxBars < 1)
      m_p.maxBars = 24;
   m_atr  = iATR(m_symbol, PERIOD_M5, 14);
   m_ema1 = iMA(m_symbol, PERIOD_H1, 50, 0, MODE_EMA, PRICE_CLOSE);
   m_atr1 = iATR(m_symbol, PERIOD_H1, 14);
   return m_atr != INVALID_HANDLE && m_ema1 != INVALID_HANDLE && m_atr1 != INVALID_HANDLE && m_sessions != NULL;
  }

void CSetupAsiaMR::Deinit(void)
  {
   if(m_atr != INVALID_HANDLE)
      IndicatorRelease(m_atr);
   if(m_ema1 != INVALID_HANDLE)
      IndicatorRelease(m_ema1);
   if(m_atr1 != INVALID_HANDLE)
      IndicatorRelease(m_atr1);
   m_atr = INVALID_HANDLE;
   m_ema1 = INVALID_HANDLE;
   m_atr1 = INVALID_HANDLE;
  }

//+------------------------------------------------------------------+
bool CSetupAsiaMR::InWindow(const datetime closeTime) const
  {
   MqlDateTime g;
   TimeToStruct(m_sessions.ToGMT(closeTime), g);
   const int m = g.hour * 60 + g.min;
   if(m_p.winStart == m_p.winEnd)
      return false;
   if(m_p.winStart < m_p.winEnd)
      return m >= m_p.winStart && m < m_p.winEnd;
   return m >= m_p.winStart || m < m_p.winEnd;   // window crosses midnight
  }

//+------------------------------------------------------------------+
void CSetupAsiaMR::Finish(const MqlRates &bar, const double grossR, const ENUM_GS_SWEEP_OUTCOME out)
  {
   double r[2];
   r[0] = grossR - m_costR;
   r[1] = grossR - m_stressR;
   for(int k = 0; k < 2; k++)
     {
      m_sum[k] += r[k];
      if(r[k] > 0.0)
         m_pos[k] += r[k];
      else
         m_neg[k] -= r[k];
     }
   MqlDateTime t;
   TimeToStruct(bar.time, t);
   const int yi = t.year - 2000;
   if(yi >= 0 && yi < 40)
     {
      m_ySum[yi] += r[0];
      m_yN[yi]++;
     }
   const int d = m_sig.isBuy ? 0 : 1;
   m_dSum[d] += r[0];
   m_dN[d]++;

   m_sig.outcome = out;
   m_sig.outcomeTime = bar.time;
   m_newOutcome = true;
   m_open = false;
  }

//+------------------------------------------------------------------+
void CSetupAsiaMR::OnBar(const datetime barTime)
  {
   MqlRates r[];
   if(CopyRates(m_symbol, PERIOD_M5, barTime, 1, r) != 1 || r[0].time != barTime)
      return;
   const MqlRates bar = r[0];

   //--- Follow the open trade (SL first when a bar touches both)
   if(m_open)
     {
      m_bars++;
      const bool buy = m_sig.isBuy;
      if(buy ? bar.low <= m_sig.sl : bar.high >= m_sig.sl)
        {
         m_cSL++;
         Finish(bar, -1.0, GS_OUT_LOSS);
        }
      else if(buy ? bar.high >= m_sig.tp : bar.low <= m_sig.tp)
        {
         m_cTP++;
         Finish(bar, MathAbs(m_sig.tp - m_sig.entry) / m_dist, GS_OUT_WIN);
        }
      else if(m_bars >= m_p.maxBars)
        {
         m_cTime++;
         const double cr = (buy ? bar.close - m_sig.entry : m_sig.entry - bar.close) / m_dist;
         Finish(bar, cr, cr > 0.0 ? GS_OUT_WIN : GS_OUT_LOSS);
        }
     }

   //--- New signal on this bar
   const datetime closeTime = barTime + PeriodSeconds(PERIOD_M5);
   if(!InWindow(closeTime))
      return;
   m_cWin++;

   const int n = m_p.bbPeriod;
   double c[];
   if(CopyClose(m_symbol, PERIOD_M5, barTime, n, c) != n)
      return;
   double mean = 0.0;
   for(int i = 0; i < n; i++)
      mean += c[i];
   mean /= n;
   double var = 0.0;
   for(int i = 0; i < n; i++)
      var += (c[i] - mean) * (c[i] - mean);
   const double sd = MathSqrt(var / n);
   if(sd <= 0.0)
      return;
   const double close = c[n - 1];
   const bool sell = close > mean + m_p.bbDev * sd;
   const bool buy  = close < mean - m_p.bbDev * sd;
   if(!sell && !buy)
      return;
   m_cTouch++;

   if(m_p.trendFilter)
     {
      //--- last H1 bar closed by this M5 close
      const int sh = iBarShift(m_symbol, PERIOD_H1, closeTime - 3600, false);
      double e[], a[];
      if(sh < 0 || CopyBuffer(m_ema1, 0, sh, 1, e) != 1 || CopyBuffer(m_atr1, 0, sh, 1, a) != 1 || a[0] <= 0.0)
         return;
      if(MathAbs(iClose(m_symbol, PERIOD_H1, sh) - e[0]) > m_p.trendMaxATR * a[0])
        {
         m_cTrend++;
         return;
        }
     }
   if(m_open)
     {
      m_cBusy++;
      return;
     }
   double atrB[];
   if(CopyBuffer(m_atr, 0, barTime, 1, atrB) != 1 || atrB[0] <= 0.0)
      return;
   const double dist = m_p.slATR * atrB[0];
   const double point = SymbolInfoDouble(m_symbol, SYMBOL_POINT);
   const double spread = SymbolInfoInteger(m_symbol, SYMBOL_SPREAD) * point;

   m_sig.id          = m_nextId++;
   m_sig.isBuy       = buy;
   m_sig.levelName   = "MR BB";
   m_sig.level       = mean;
   m_sig.extreme     = close;
   m_sig.entry       = NormalizeDouble(close, _Digits);
   m_sig.sl          = NormalizeDouble(buy ? close - dist : close + dist, _Digits);
   m_sig.tp          = NormalizeDouble(mean, _Digits);
   m_sig.fvgLo       = 0.0;
   m_sig.fvgHi       = 0.0;
   m_sig.sweepTime   = barTime;
   m_sig.confirmTime = barTime;
   m_sig.expiry      = barTime;
   m_sig.entryMode   = GS_ENTRY_MARKET_BOS;
   m_sig.outcome     = GS_OUT_NONE;
   m_sig.outcomeTime = 0;
   m_dist    = dist;
   m_costR   = spread / dist;
   m_stressR = (spread + m_p.stressPts * point) / dist;
   m_tpRSum += MathAbs(mean - close) / dist;
   m_bars    = 0;
   m_open    = true;
   m_newSignal = true;
   m_cSignal++;
  }

//+------------------------------------------------------------------+
bool CSetupAsiaMR::TakeNewSignal(GsSweepSignal &s)
  {
   if(!m_newSignal)
      return false;
   m_newSignal = false;
   s = m_sig;
   return true;
  }

bool CSetupAsiaMR::TakeNewOutcome(GsSweepSignal &s)
  {
   if(!m_newOutcome || m_newSignal)
      return false;
   m_newOutcome = false;
   s = m_sig;
   return true;
  }

//+------------------------------------------------------------------+
string CSetupAsiaMR::Funnel(void) const
  {
   return StringFormat("[window %02d:%02d-%02d:%02d GMT, BB %d/%.1f, SL %.1fATR, max %d bars, trend filter %s, stress +%d pts] "
                       "window bars %d -> band closes %d -> skipped: trend %d, busy %d -> trades %d | exits: TP %d, SL %d, time %d",
                       m_p.winStart / 60, m_p.winStart % 60, m_p.winEnd / 60, m_p.winEnd % 60, m_p.bbPeriod, m_p.bbDev,
                       m_p.slATR, m_p.maxBars, m_p.trendFilter ? StringFormat("ON (%.1f ATR H1)", m_p.trendMaxATR) : "off",
                       m_p.stressPts, m_cWin, m_cTouch, m_cTrend, m_cBusy, m_cSignal, m_cTP, m_cSL, m_cTime);
  }

//+------------------------------------------------------------------+
string CSetupAsiaMR::Diagnostics(void) const
  {
   const int n = m_cTP + m_cSL + m_cTime;
   if(n == 0)
      return "no trades scored";
   string s = StringFormat("%d trades, avg TP distance %.2fR |", n, m_cSignal > 0 ? m_tpRSum / m_cSignal : 0.0);
   string names[2] = {"after spread", "stressed"};
   for(int k = 0; k < 2; k++)
      s += StringFormat(" %s: %+.1fR, %+.3fR/tr, PF %s |", names[k], m_sum[k], m_sum[k] / n,
                        m_neg[k] > 0.0 ? DoubleToString(m_pos[k] / m_neg[k], 2) : "inf");
   s += StringFormat(" win (TP) %.0f%% | Long %d tr %+.3fR/tr; Short %d tr %+.3fR/tr | by year:",
                     100.0 * m_cTP / n, m_dN[0], m_dN[0] > 0 ? m_dSum[0] / m_dN[0] : 0.0,
                     m_dN[1], m_dN[1] > 0 ? m_dSum[1] / m_dN[1] : 0.0);
   for(int y = 0; y < 40; y++)
      if(m_yN[y] > 0)
         s += StringFormat(" %d %d tr %+.2fR/tr;", 2000 + y, m_yN[y], m_ySum[y] / m_yN[y]);
   return s;
  }

#endif // GS_SETUPASIAMR_MQH
