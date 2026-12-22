//+------------------------------------------------------------------+
//| SetupORB.mqh — Setup B: Opening Range Breakout (NY / London)     |
//| Gold Scalper Toolkit (SPEC §5B, comparison setup, default OFF)   |
//|                                                                  |
//| Processes one CLOSED M5 bar at a time (no look-ahead).           |
//|  1. Range = high / low of the M5 bars from ORB_Start for         |
//|     ORB_Minutes. ORB_Start is local time of the chosen clock     |
//|     (New York or London, DST handled) or fixed GMT.              |
//|  2. Entry: the first bar that CLOSES outside the range within    |
//|     ORB_WindowMin after it -> market at that close.              |
//|  3. SL: the other side of the range, or ORB_SL_ATR x ATR if that |
//|     is closer. TP: RR.                                           |
//|  4. One trade per day.                                           |
//| Like Setup A it only reports signals (GsSweepSignal, level name  |
//| "ORB H" / "ORB L") and scores them on bar data; it never trades. |
//+------------------------------------------------------------------+
#ifndef GS_SETUPORB_MQH
#define GS_SETUPORB_MQH

#include <GoldScalper/SetupSweep.mqh>

enum ENUM_GS_ORB_CLOCK
  {
   GS_ORB_NEWYORK = 0,   // New York local time (EST/EDT)
   GS_ORB_LONDON  = 1,   // London local time (GMT/BST)
   GS_ORB_GMT     = 2    // Fixed GMT all year
  };

struct GsOrbParams
  {
   ENUM_GS_ORB_CLOCK clock;
   int               startMin;      // minutes of the day in `clock` time (09:30 -> 570)
   int               minutes;       // range length
   int               windowMin;     // breakout window after the range
   double            slATR;
   double            rr;
  };

class CSetupORB
  {
private:
   string            m_symbol;
   CSessions        *m_sessions;
   GsOrbParams       m_p;
   int               m_atr;
   datetime          m_day;
   bool              m_rangeReady;
   bool              m_traded;
   double            m_hi;
   double            m_lo;
   datetime          m_rangeStart;
   datetime          m_rangeEnd;

   GsSweepSignal     m_sig;
   bool              m_open;
   int               m_nextId;
   bool              m_newSignal;
   bool              m_newOutcome;

   int               m_cDays;
   int               m_cSignal;
   int               m_cNoBreak;
   int               m_cWin;
   int               m_cLoss;
   CRScore           m_score;

public:
                     CSetupORB(void);
                    ~CSetupORB(void) { Deinit(); }
   bool              Init(const string symbol, CSessions *sessions, const GsOrbParams &p);
   void              Deinit(void);
   void              OnBar(const datetime barTime);
   bool              TakeNewSignal(GsSweepSignal &s);
   bool              TakeNewOutcome(GsSweepSignal &s);
   string            Funnel(void) const;
   string            Diagnostics(void) const { return m_score.Report(); }
   static int        StartGmtMinute(const ENUM_GS_ORB_CLOCK clock, const int localMin, const datetime gmtDate);
  };

//+------------------------------------------------------------------+
//| Range start in minutes of the GMT day for that GMT date. Local   |
//| DST is judged at 12:00 GMT, far from any switch hour.            |
//+------------------------------------------------------------------+
int CSetupORB::StartGmtMinute(const ENUM_GS_ORB_CLOCK clock, const int localMin, const datetime gmtDate)
  {
   const datetime noon = gmtDate + 12 * 3600;
   if(clock == GS_ORB_NEWYORK)
      return localMin + (CSessions::IsUsDst(noon) ? 240 : 300);   // EDT = GMT-4, EST = GMT-5
   if(clock == GS_ORB_LONDON)
      return localMin - (CSessions::IsUkDst(noon) ? 60 : 0);      // BST = GMT+1
   return localMin;
  }

//+------------------------------------------------------------------+
CSetupORB::CSetupORB(void) : m_symbol(""), m_sessions(NULL), m_atr(INVALID_HANDLE), m_day(0), m_rangeReady(false),
   m_traded(false), m_hi(0.0), m_lo(0.0), m_rangeStart(0), m_rangeEnd(0), m_open(false), m_nextId(100001),
   m_newSignal(false), m_newOutcome(false), m_cDays(0), m_cSignal(0), m_cNoBreak(0), m_cWin(0), m_cLoss(0)
  {
   ZeroMemory(m_p);
   m_sig.id = 0;
   m_sig.outcome = GS_OUT_NONE;
   m_score.SetNames("Long", "Short", "Range<ATR", "Range>=ATR");
  }

//+------------------------------------------------------------------+
bool CSetupORB::Init(const string symbol, CSessions *sessions, const GsOrbParams &p)
  {
   m_symbol   = symbol;
   m_sessions = sessions;
   m_p        = p;
   if(m_p.minutes < 5)
      m_p.minutes = 5;
   m_atr = iATR(m_symbol, PERIOD_M5, 14);
   return m_atr != INVALID_HANDLE;
  }

void CSetupORB::Deinit(void)
  {
   if(m_atr != INVALID_HANDLE)
     {
      IndicatorRelease(m_atr);
      m_atr = INVALID_HANDLE;
     }
  }

//+------------------------------------------------------------------+
void CSetupORB::OnBar(const datetime barTime)
  {
   if(m_sessions == NULL)
      return;
   MqlRates r[];
   if(CopyRates(m_symbol, PERIOD_M5, barTime, 1, r) != 1 || r[0].time != barTime)
      return;
   MqlRates bar = r[0];

   m_score.OnBar(bar);

   //--- Follow an open signal on bar data (chart / log only).
   if(m_open)
     {
      const bool buy = m_sig.isBuy;
      const bool slHit = buy ? bar.low <= m_sig.sl : bar.high >= m_sig.sl;
      const bool tpHit = buy ? bar.high >= m_sig.tp : bar.low <= m_sig.tp;
      if(slHit || tpHit)
        {
         m_sig.outcome = slHit ? GS_OUT_LOSS : GS_OUT_WIN;
         m_sig.outcomeTime = bar.time;
         if(slHit)
            m_cLoss++;
         else
            m_cWin++;
         m_newOutcome = true;
         m_open = false;
        }
     }

   //--- New server day
   const datetime day = m_sessions.DayStart(barTime);
   if(day != m_day)
     {
      m_day = day;
      m_rangeReady = false;
      m_traded = false;
      const datetime gmtDate = m_sessions.GmtDate(day);
      m_rangeStart = m_sessions.FromGMT(gmtDate + (datetime)(StartGmtMinute(m_p.clock, m_p.startMin, gmtDate) * 60));
      m_rangeEnd = m_rangeStart + (datetime)(m_p.minutes * 60);
     }

   //--- 1. Range, once its last bar has closed
   const int step = PeriodSeconds(PERIOD_M5);
   if(!m_rangeReady)
     {
      if(barTime + step < m_rangeEnd)
         return;
      if(!CLevels::RangeHL(m_symbol, m_rangeStart, m_rangeEnd, m_hi, m_lo))
        {
         m_traded = true;   // no data for the range: skip the day
         return;
        }
      m_rangeReady = true;
      m_cDays++;
      if(barTime + step == m_rangeEnd)
         return;   // this bar is the range's last bar
     }

   if(m_traded || m_open)
      return;
   if(barTime >= m_rangeEnd + (datetime)(m_p.windowMin * 60))
     {
      m_traded = true;
      m_cNoBreak++;
      return;
     }

   //--- 2. Breakout close
   const bool up = bar.close > m_hi;
   const bool dn = bar.close < m_lo;
   if(!up && !dn)
      return;
   m_traded = true;

   double atrBuf[];
   const double atr = CopyBuffer(m_atr, 0, barTime, 1, atrBuf) == 1 ? atrBuf[0] : 0.0;
   const double entry = bar.close;
   double sl = up ? m_lo : m_hi;
   if(atr > 0.0 && m_p.slATR > 0.0)
     {
      const double slAtr = up ? entry - m_p.slATR * atr : entry + m_p.slATR * atr;
      if(up ? slAtr > sl : slAtr < sl)
         sl = slAtr;   // the closer of the two
     }
   const double dist = up ? entry - sl : sl - entry;
   if(dist <= 0.0)
      return;

   m_sig.id          = m_nextId++;
   m_sig.isBuy       = up;
   m_sig.levelName   = up ? "ORB H" : "ORB L";
   m_sig.level       = up ? m_hi : m_lo;
   m_sig.extreme     = up ? m_hi : m_lo;
   m_sig.entry       = NormalizeDouble(entry, _Digits);
   m_sig.sl          = NormalizeDouble(sl, _Digits);
   m_sig.tp          = NormalizeDouble(up ? entry + m_p.rr * dist : entry - m_p.rr * dist, _Digits);
   m_sig.fvgLo       = 0.0;
   m_sig.fvgHi       = 0.0;
   m_sig.sweepTime   = m_rangeStart;
   m_sig.confirmTime = barTime;
   m_sig.expiry      = barTime;
   m_sig.entryMode   = GS_ENTRY_MARKET_BOS;
   m_sig.outcome     = GS_OUT_NONE;
   m_sig.outcomeTime = 0;
   m_open = true;
   m_newSignal = true;
   m_cSignal++;

   const double range = m_hi - m_lo;
   m_score.Add(up, m_sig.entry, m_sig.sl,
               SymbolInfoInteger(m_symbol, SYMBOL_SPREAD) * SymbolInfoDouble(m_symbol, SYMBOL_POINT),
               up ? 0 : 1, atr > 0.0 ? (range < atr ? 0 : 1) : -1);
  }

//+------------------------------------------------------------------+
bool CSetupORB::TakeNewSignal(GsSweepSignal &s)
  {
   if(!m_newSignal)
      return false;
   m_newSignal = false;
   s = m_sig;
   return true;
  }

bool CSetupORB::TakeNewOutcome(GsSweepSignal &s)
  {
   if(!m_newOutcome)
      return false;
   m_newOutcome = false;
   s = m_sig;
   return true;
  }

//+------------------------------------------------------------------+
string CSetupORB::Funnel(void) const
  {
   const string clk = m_p.clock == GS_ORB_NEWYORK ? "New York" : (m_p.clock == GS_ORB_LONDON ? "London" : "GMT");
   return StringFormat("[start %02d:%02d %s, %d min, window %d min, SL %.1fATR, RR %.1f] days %d -> signals %d, "
                       "no breakout %d (bar data: win %d, loss %d)",
                       m_p.startMin / 60, m_p.startMin % 60, clk, m_p.minutes, m_p.windowMin, m_p.slATR, m_p.rr,
                       m_cDays, m_cSignal, m_cNoBreak, m_cWin, m_cLoss);
  }

#endif // GS_SETUPORB_MQH
