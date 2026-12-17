//+------------------------------------------------------------------+
//| SetupSweep.mqh — Setup A: Sweep + Reclaim + Confirmation         |
//| Gold Scalper Toolkit (SPEC §5A, rules revised 2026-12-16)        |
//|                                                                  |
//| Processes one CLOSED M5 bar at a time (no look-ahead).           |
//| BUY side (SELL is the mirror):                                   |
//|  1. Sweep: inside a kill zone, a bar's low trades below a level  |
//|     (Asia low / PDL) by >= SweepMinATR x ATR, the bar before     |
//|     closed above it (price came from above).                     |
//|  2. Reclaim: within ReclaimBars bars (the sweep bar counts) a    |
//|     bar closes back above the level.                             |
//|  3. Confirmation within ConfirmBars bars after the reclaim:      |
//|     a bullish displacement bar (body >= DispBodyATR x ATR) and   |
//|     a close above the latest confirmed swing high (BOS).         |
//|     A close below the sweep extreme cancels it (re-tests of the  |
//|     level are allowed).                                          |
//|  4. Entry: LIMIT in the FVG nearest the BOS (FVG >= FvgMinATR x  |
//|     ATR; no FVG = no setup), or MARKET at the BOS close.         |
//|  5. SL: sweep extreme - SL_BufferATR x ATR; skip if > MaxSL.     |
//|  6. TP: FIXED_RR, or OPPOSITE_LIQ (nearest opposite level with   |
//|     RR >= MinRR, else skip).                                     |
//|  7. A limit expires after EntryExpiryBars or at kill-zone end,   |
//|     or if price reaches the SL first.                            |
//| One setup per level per day; one active setup at a time.         |
//|                                                                  |
//| The module never trades. It reports signals; the EA decides      |
//| (alert, SEMI button, AUTO order) and draws them.                 |
//| It also follows each signal on bar data (fill, TP / SL) so the   |
//| chart shows the outcome; that is a visual aid, not a backtest.   |
//+------------------------------------------------------------------+
#ifndef GS_SETUPSWEEP_MQH
#define GS_SETUPSWEEP_MQH

#include <GoldScalper/Sessions.mqh>
#include <GoldScalper/Levels.mqh>

enum ENUM_GS_SWEEP_ENTRY
  {
   GS_ENTRY_LIMIT_FVG  = 0, // Limit in the FVG
   GS_ENTRY_MARKET_BOS = 1, // Market at the BOS close
   GS_ENTRY_MARKET_RECLAIM = 2 // Market at the reclaim close (no displacement / BOS / FVG)
  };

enum ENUM_GS_TP_MODE
  {
   GS_TP_FIXED_RR     = 0, // Fixed RR
   GS_TP_OPPOSITE_LIQ = 1  // Nearest opposite liquidity (RR >= MinRR)
  };

struct GsSweepParams
  {
   bool                useAsia;
   bool                usePDHL;
   bool                killZoneOnly;
   double              sweepMinATR;
   int                 reclaimBars;
   int                 confirmBars;
   double              dispBodyATR;
   int                 swingLen;
   ENUM_GS_SWEEP_ENTRY entryMode;
   double              fvgMinATR;
   double              fvgEntryLevel;   // 0 = FVG edge nearest price, 0.5 = middle, 1 = far edge
   int                 entryExpiryBars;
   double              slBufferATR;
   double              maxSLPrice;      // max SL distance in price, 0 = off
   double              maxSLATR;        // max SL distance in ATR, 0 = off
   ENUM_GS_TP_MODE     tpMode;
   double              rr;
   double              minRR;
   bool                trendFilter;     // H1 EMA50 in the trade direction
  };

enum ENUM_GS_SWEEP_STATE
  {
   GS_SW_IDLE     = 0,
   GS_SW_SWEPT    = 1,   // level swept, waiting for the reclaim
   GS_SW_RECLAIM  = 2,   // reclaimed, waiting for displacement + BOS
   GS_SW_PENDING  = 3,   // signal out, limit waiting for a fill
   GS_SW_OPEN     = 4    // filled (bar-data follow-up only)
  };

enum ENUM_GS_SWEEP_OUTCOME
  {
   GS_OUT_NONE     = 0,
   GS_OUT_EXPIRED  = 1,   // limit not filled in time / kill zone ended
   GS_OUT_SL_FIRST = 2,   // price reached the SL before the entry
   GS_OUT_WIN      = 3,
   GS_OUT_LOSS     = 4
  };

struct GsSweepSignal
  {
   int               id;           // running number
   bool              isBuy;
   string            levelName;    // "Asia L", "PDH", ...
   double            level;
   double            extreme;      // sweep extreme
   double            entry;
   double            sl;
   double            tp;
   double            fvgLo;        // 0 when no FVG (market entry)
   double            fvgHi;
   datetime          sweepTime;
   datetime          confirmTime;  // bar that confirmed (BOS close)
   datetime          expiry;       // limit valid until (server time)
   ENUM_GS_SWEEP_ENTRY entryMode;
   ENUM_GS_SWEEP_OUTCOME outcome;
   datetime          outcomeTime;
  };

//--- Diagnostics: every filled signal followed until SL or 48 bars, to
//    score several RR targets and splits in one tester run.
struct GsShadow
  {
   bool              isBuy;
   double            entry;
   double            dist;        // risk distance (price)
   double            costR;       // spread at the signal, in R
   double            mfe;         // best excursion in R before the SL
   int               bars;
   int               kz;          // 0 London, 1 New York, 2 other
   int               lvl;         // 0 Asia, 1 PDH/PDL
  };

struct GsSweepLevel
  {
   string            name;
   double            price;
   bool              isLow;        // low = BUY side, high = SELL side
   datetime          activeFrom;   // Asia levels: only after the Asia range ends
   bool              used;         // one setup (or failed attempt) per level per day
  };

class CSetupSweep
  {
private:
   string            m_symbol;
   CSessions        *m_sessions;
   GsSweepParams     m_p;
   int               m_atr;         // ATR(14) M5 handle
   int               m_ema;         // EMA50 H1 handle (trend filter)

   datetime          m_day;
   GsSweepLevel      m_levels[4];
   int               m_nLevels;

   ENUM_GS_SWEEP_STATE m_state;
   int               m_lvl;         // index of the active level
   double            m_extreme;
   datetime          m_sweepTime;
   int               m_barsSweep;
   datetime          m_reclaimTime;
   int               m_barsReclaim;
   bool              m_disp;        // displacement seen since the reclaim

   GsSweepSignal     m_sig;         // current / last signal
   int               m_nextId;
   bool              m_newSignal;
   bool              m_newOutcome;
   string            m_lastNote;    // why the last attempt failed (log)
   int               m_cSweep;      // funnel counters (tester summary)
   int               m_cReclaim;
   int               m_cSignal;
   int               m_cConfirm;    // reached displacement + BOS
   int               m_cWin;
   int               m_cLoss;
   int               m_cExpired;
   double            m_winR;        // sum of R of the wins (bar data)
   int               m_cFail[8];
   GsShadow          m_sh[];
   int               m_dN;          // diagnostics: trades scored
   double            m_dSum[5];     // net R per RR target (after spread)
   double            m_dPos[5];
   double            m_dNeg[5];
   int               m_dWin[5];
   double            m_bSum[4];     // RR 2.0 split: London, New York, Asia, PDH/PDL
   int               m_bN[4];    // no reclaim, closed back, no confirm, no FVG, SL, trend, no opposite liq, KZ end

   double            AtrAt(const datetime t) const;
   bool              TrendOk(const bool isBuy, const datetime t) const;
   void              BuildLevels(const datetime barTime);
   void              Fail(const string why);
   bool              Confirm(const MqlRates &r[], const int n, const double atr);
   bool              BuildSignal(const double entry, const double fLo, const double fHi, const double atr,
                                 const datetime barTime);
   int               IndexOf(const MqlRates &r[], const int n, const datetime t) const;
   double            LastSwing(const MqlRates &r[], const int n, const bool high) const;
   void              FollowUp(const MqlRates &bar);
   void              AddShadow(void);
   void              UpdateShadows(const MqlRates &bar);
   void              Finalize(const GsShadow &sh, const bool stopped, const double closeR);

public:
                     CSetupSweep(void);
                    ~CSetupSweep(void) { Deinit(); }
   bool              Init(const string symbol, CSessions *sessions, const GsSweepParams &p);
   void              Deinit(void);

   //--- Feed the bar that just closed (time of that bar). Call once per bar, in order.
   void              OnBar(const datetime barTime);

   bool              TakeNewSignal(GsSweepSignal &s);   // true once per new signal
   bool              TakeNewOutcome(GsSweepSignal &s);  // true once per expiry / fill result
   ENUM_GS_SWEEP_STATE State(void) const    { return m_state; }
   bool              Current(GsSweepSignal &s) const;   // the pending / open signal, if any
   string            LastNote(void) const   { return m_lastNote; }
   string            Describe(void) const;              // short state for the panel / log
   string            Funnel(void) const;                // counts: sweeps -> signals -> outcomes, fail reasons
   string            Diagnostics(void) const;           // RR 1-3 and session / level split, after spread
  };

//+------------------------------------------------------------------+
CSetupSweep::CSetupSweep(void) : m_symbol(""), m_sessions(NULL), m_atr(INVALID_HANDLE), m_ema(INVALID_HANDLE),
   m_day(0), m_nLevels(0), m_state(GS_SW_IDLE), m_lvl(-1), m_extreme(0.0), m_sweepTime(0), m_barsSweep(0),
   m_reclaimTime(0), m_barsReclaim(0), m_disp(false), m_nextId(1), m_newSignal(false), m_newOutcome(false),
   m_lastNote(""), m_cSweep(0), m_cReclaim(0), m_cSignal(0), m_cConfirm(0), m_cWin(0), m_cLoss(0), m_cExpired(0), m_winR(0.0)
  {
   ZeroMemory(m_p);
   ArrayInitialize(m_cFail, 0);
   m_dN = 0;
   ArrayInitialize(m_dSum, 0.0);
   ArrayInitialize(m_dPos, 0.0);
   ArrayInitialize(m_dNeg, 0.0);
   ArrayInitialize(m_dWin, 0);
   ArrayInitialize(m_bSum, 0.0);
   ArrayInitialize(m_bN, 0);
   m_sig.id = 0;
   m_sig.outcome = GS_OUT_NONE;
  }

//+------------------------------------------------------------------+
bool CSetupSweep::Init(const string symbol, CSessions *sessions, const GsSweepParams &p)
  {
   m_symbol   = symbol;
   m_sessions = sessions;
   m_p        = p;
   if(m_p.swingLen < 1)
      m_p.swingLen = 1;
   m_atr = iATR(m_symbol, PERIOD_M5, 14);
   if(m_atr == INVALID_HANDLE)
      return false;
   if(m_p.trendFilter)
     {
      m_ema = iMA(m_symbol, PERIOD_H1, 50, 0, MODE_EMA, PRICE_CLOSE);
      if(m_ema == INVALID_HANDLE)
         return false;
     }
   return true;
  }

//+------------------------------------------------------------------+
void CSetupSweep::Deinit(void)
  {
   if(m_atr != INVALID_HANDLE)
     {
      IndicatorRelease(m_atr);
      m_atr = INVALID_HANDLE;
     }
   if(m_ema != INVALID_HANDLE)
     {
      IndicatorRelease(m_ema);
      m_ema = INVALID_HANDLE;
     }
  }

//+------------------------------------------------------------------+
double CSetupSweep::AtrAt(const datetime t) const
  {
   double v[];
   if(CopyBuffer(m_atr, 0, t, 1, v) != 1)
      return 0.0;
   return v[0];
  }

//+------------------------------------------------------------------+
//| Trend filter: last CLOSED H1 bar vs EMA50 (no look-ahead).       |
//+------------------------------------------------------------------+
bool CSetupSweep::TrendOk(const bool isBuy, const datetime t) const
  {
   if(!m_p.trendFilter || m_ema == INVALID_HANDLE)
      return true;
   const int sh = iBarShift(m_symbol, PERIOD_H1, t, false);
   if(sh < 0)
      return true;
   double ema[];
   if(CopyBuffer(m_ema, 0, sh + 1, 1, ema) != 1)
      return true;
   const double c = iClose(m_symbol, PERIOD_H1, sh + 1);
   return isBuy ? c > ema[0] : c < ema[0];
  }

//+------------------------------------------------------------------+
//| Levels of the server day of `barTime`.                           |
//+------------------------------------------------------------------+
void CSetupSweep::BuildLevels(const datetime barTime)
  {
   m_nLevels = 0;
   const datetime day = m_sessions.DayStart(barTime);
   if(m_p.useAsia)
     {
      const datetime as = m_sessions.ServerAt(day, m_sessions.AsiaStartMin());
      datetime ae = m_sessions.ServerAt(day, m_sessions.AsiaEndMin());
      if(ae <= as)
         ae += 86400;
      double hi = 0.0, lo = 0.0;
      // Only a finished Asia range is a level (it is rebuilt once it ends).
      if(barTime >= ae && CLevels::RangeHL(m_symbol, as, ae, hi, lo))
        {
         m_levels[m_nLevels].name = "Asia H"; m_levels[m_nLevels].price = hi; m_levels[m_nLevels].isLow = false;
         m_levels[m_nLevels].activeFrom = ae; m_levels[m_nLevels].used = false; m_nLevels++;
         m_levels[m_nLevels].name = "Asia L"; m_levels[m_nLevels].price = lo; m_levels[m_nLevels].isLow = true;
         m_levels[m_nLevels].activeFrom = ae; m_levels[m_nLevels].used = false; m_nLevels++;
        }
     }
   if(m_p.usePDHL)
     {
      double hi = 0.0, lo = 0.0;
      if(CLevels::PrevDayHL(m_symbol, barTime, hi, lo))
        {
         m_levels[m_nLevels].name = "PDH"; m_levels[m_nLevels].price = hi; m_levels[m_nLevels].isLow = false;
         m_levels[m_nLevels].activeFrom = day; m_levels[m_nLevels].used = false; m_nLevels++;
         m_levels[m_nLevels].name = "PDL"; m_levels[m_nLevels].price = lo; m_levels[m_nLevels].isLow = true;
         m_levels[m_nLevels].activeFrom = day; m_levels[m_nLevels].used = false; m_nLevels++;
        }
     }
  }

//+------------------------------------------------------------------+
void CSetupSweep::Fail(const string why)
  {
   int c = -1;
   if(StringFind(why, "no reclaim") == 0)
      c = 0;
   else if(StringFind(why, "closed back") == 0)
      c = 1;
   else if(StringFind(why, "no displacement") == 0)
      c = 2;
   else if(StringFind(why, "no FVG") == 0)
      c = 3;
   else if(StringFind(why, "SL") == 0)
      c = 4;
   else if(StringFind(why, "against") == 0)
      c = 5;
   else if(StringFind(why, "no opposite") == 0)
      c = 6;
   else if(StringFind(why, "kill zone") == 0)
      c = 7;
   if(c >= 0)
      m_cFail[c]++;
   if(m_lvl >= 0 && m_lvl < m_nLevels)
     {
      m_levels[m_lvl].used = true;
      m_lastNote = (m_levels[m_lvl].isLow ? "BUY " : "SELL ") + m_levels[m_lvl].name + ": " + why;
     }
   m_state = GS_SW_IDLE;
   m_lvl = -1;
  }

//+------------------------------------------------------------------+
int CSetupSweep::IndexOf(const MqlRates &r[], const int n, const datetime t) const
  {
   for(int i = n - 1; i >= 0; i--)
      if(r[i].time <= t)
         return r[i].time == t ? i : -1;
   return -1;
  }

//+------------------------------------------------------------------+
//| Latest confirmed fractal high / low: needs swingLen closed bars  |
//| on each side, all at or before the last bar of r[] (closed).     |
//+------------------------------------------------------------------+
double CSetupSweep::LastSwing(const MqlRates &r[], const int n, const bool high) const
  {
   const int L = m_p.swingLen;
   for(int i = n - 1 - L; i >= L; i--)
     {
      bool ok = true;
      for(int k = 1; k <= L && ok; k++)
        {
         if(high)
            ok = r[i].high > r[i - k].high && r[i].high > r[i + k].high;
         else
            ok = r[i].low < r[i - k].low && r[i].low < r[i + k].low;
        }
      if(ok)
         return high ? r[i].high : r[i].low;
     }
   return 0.0;
  }

//+------------------------------------------------------------------+
//| Displacement + BOS on the last bar; builds the signal.           |
//+------------------------------------------------------------------+
bool CSetupSweep::Confirm(const MqlRates &r[], const int n, const double atr)
  {
   GsSweepLevel lv = m_levels[m_lvl];
   const bool   buy  = lv.isLow;
   MqlRates     bar  = r[n - 1];

   // Swing used for the BOS: latest confirmed swing (after the sweep when
   // one has formed, else the last one before it).
   const double bos = LastSwing(r, n, buy);
   if(bos <= 0.0)
      return false;
   if(buy ? (bar.close <= bos || bos <= lv.price) : (bar.close >= bos || bos >= lv.price))
      return false;
   if(!m_disp)
      return false;
   m_cConfirm++;

   // --- Entry
   const int iSweep = IndexOf(r, n, m_sweepTime);
   double entry = bar.close, fLo = 0.0, fHi = 0.0;
   if(m_p.entryMode == GS_ENTRY_LIMIT_FVG)
     {
      bool found = false;
      const int from = iSweep >= 0 ? iSweep : n - 1 - m_p.reclaimBars - m_p.confirmBars;
      for(int i = n - 1; i >= from + 2 && i >= 2 && !found; i--)   // newest first = nearest the BOS
        {
         if(buy && r[i].low > r[i - 2].high && r[i].low - r[i - 2].high >= m_p.fvgMinATR * atr)
           {
            fLo = r[i - 2].high;
            fHi = r[i].low;
            found = true;
           }
         else if(!buy && r[i].high < r[i - 2].low && r[i - 2].low - r[i].high >= m_p.fvgMinATR * atr)
           {
            fLo = r[i].high;
            fHi = r[i - 2].low;
            found = true;
           }
        }
      if(!found)
        {
         Fail("no FVG");
         return true;   // handled (failed)
        }
      // 0 = edge nearest price (top for BUY), 1 = far edge.
      entry = buy ? fHi - (fHi - fLo) * m_p.fvgEntryLevel : fLo + (fHi - fLo) * m_p.fvgEntryLevel;
     }

   return BuildSignal(entry, fLo, fHi, atr, bar.time);
  }

//+------------------------------------------------------------------+
//| SL / TP checks and the signal itself. Returns true when handled  |
//| (signal out, or the attempt failed and was recorded).            |
//+------------------------------------------------------------------+
bool CSetupSweep::BuildSignal(const double entry, const double fLo, const double fHi, const double atr,
                              const datetime barTime)
  {
   GsSweepLevel lv = m_levels[m_lvl];
   const bool buy = lv.isLow;
   // --- SL / risk distance
   const double sl   = buy ? m_extreme - m_p.slBufferATR * atr : m_extreme + m_p.slBufferATR * atr;
   const double dist = buy ? entry - sl : sl - entry;
   if(dist <= 0.0)
     {
      Fail("SL on the wrong side");
      return true;
     }
   if(m_p.maxSLPrice > 0.0 && dist > m_p.maxSLPrice)
     {
      Fail(StringFormat("SL %.2f > max %.2f", dist, m_p.maxSLPrice));
      return true;
     }
   if(m_p.maxSLATR > 0.0 && dist > m_p.maxSLATR * atr)
     {
      Fail(StringFormat("SL %.2f > %.1f ATR", dist, m_p.maxSLATR));
      return true;
     }
   if(!TrendOk(buy, barTime))
     {
      Fail("against the H1 trend");
      return true;
     }

   // --- TP
   double tp = buy ? entry + m_p.rr * dist : entry - m_p.rr * dist;
   if(m_p.tpMode == GS_TP_OPPOSITE_LIQ)
     {
      double best = 0.0;
      for(int k = 0; k < m_nLevels; k++)
        {
         const double px = m_levels[k].price;
         if(m_levels[k].isLow == buy)
            continue;   // same side as the sweep
         const double rrK = buy ? (px - entry) / dist : (entry - px) / dist;
         if(rrK < m_p.minRR)
            continue;
         if(best == 0.0 || (buy ? px < best : px > best))
            best = px;
        }
      if(best == 0.0)
        {
         Fail("no opposite liquidity with RR >= " + DoubleToString(m_p.minRR, 1));
         return true;
        }
      tp = best;
     }

   // --- Signal
   m_sig.id          = m_nextId++;
   m_sig.isBuy       = buy;
   m_sig.levelName   = lv.name;
   m_sig.level       = lv.price;
   m_sig.extreme     = m_extreme;
   m_sig.entry       = NormalizeDouble(entry, _Digits);
   m_sig.sl          = NormalizeDouble(sl, _Digits);
   m_sig.tp          = NormalizeDouble(tp, _Digits);
   m_sig.fvgLo       = fLo;
   m_sig.fvgHi       = fHi;
   m_sig.sweepTime   = m_sweepTime;
   m_sig.confirmTime = barTime;
   m_sig.expiry      = barTime + (datetime)((m_p.entryExpiryBars + 1) * PeriodSeconds(PERIOD_M5));
   m_sig.entryMode   = m_p.entryMode;
   m_sig.outcome     = GS_OUT_NONE;
   m_sig.outcomeTime = 0;
   m_levels[m_lvl].used = true;
   m_newSignal = true;
   m_cSignal++;
   m_state = m_p.entryMode == GS_ENTRY_LIMIT_FVG ? GS_SW_PENDING : GS_SW_OPEN;
   if(m_state == GS_SW_OPEN)
      AddShadow();
   m_lastNote = "";
   return true;
  }

//+------------------------------------------------------------------+
//| Bar-data follow-up of the signal (chart / log only).             |
//+------------------------------------------------------------------+
void CSetupSweep::FollowUp(const MqlRates &bar)
  {
   const bool buy = m_sig.isBuy;
   if(m_state == GS_SW_PENDING)
     {
      string kz;
      const bool inKz = m_sessions.InKillZone(bar.time, kz);
      const bool slHit = buy ? bar.low <= m_sig.sl : bar.high >= m_sig.sl;
      const bool fill  = buy ? bar.low <= m_sig.entry : bar.high >= m_sig.entry;
      if(fill && slHit)
        {
         // Same bar: entry and SL both touched -> count as a loss.
         m_sig.outcome = GS_OUT_LOSS;
        }
      else if(fill)
        {
         m_state = GS_SW_OPEN;
         AddShadow();
         return;
        }
      else if(bar.time >= m_sig.expiry || (m_p.killZoneOnly && !inKz))
         m_sig.outcome = GS_OUT_EXPIRED;
      else
         return;
      if(m_sig.outcome == GS_OUT_LOSS)
         m_cLoss++;
      else
         m_cExpired++;
      m_sig.outcomeTime = bar.time;
      m_newOutcome = true;
      m_state = GS_SW_IDLE;
      return;
     }
   if(m_state == GS_SW_OPEN)
     {
      const bool slHit = buy ? bar.low <= m_sig.sl : bar.high >= m_sig.sl;
      const bool tpHit = buy ? bar.high >= m_sig.tp : bar.low <= m_sig.tp;
      if(!slHit && !tpHit)
         return;
      m_sig.outcome = slHit ? GS_OUT_LOSS : GS_OUT_WIN;   // both on one bar -> loss (conservative)
      if(slHit)
         m_cLoss++;
      else
        {
         m_cWin++;
         const double risk = MathAbs(m_sig.entry - m_sig.sl);
         m_winR += risk > 0.0 ? MathAbs(m_sig.tp - m_sig.entry) / risk : 0.0;
        }
      m_sig.outcomeTime = bar.time;
      m_newOutcome = true;
      m_state = GS_SW_IDLE;
     }
  }

//+------------------------------------------------------------------+
void CSetupSweep::OnBar(const datetime barTime)
  {
   if(m_sessions == NULL)
      return;
   const int need = 120;
   MqlRates r[];
   const int n = CopyRates(m_symbol, PERIOD_M5, barTime, need, r);
   if(n < 2 * m_p.swingLen + 5 || r[n - 1].time != barTime)
      return;
   MqlRates bar  = r[n - 1];

   //--- New server day: fresh levels, drop half-built setups.
   const datetime day = m_sessions.DayStart(barTime);
   if(day != m_day)
     {
      m_day = day;
      if(m_state == GS_SW_SWEPT || m_state == GS_SW_RECLAIM)
         m_state = GS_SW_IDLE;
      BuildLevels(barTime);
     }
   else if(m_p.useAsia)
     {
      // The Asia range finishes during the day: build it once it is complete.
      bool haveAsia = false;
      for(int k = 0; k < m_nLevels; k++)
         if(StringFind(m_levels[k].name, "Asia") == 0)
            haveAsia = true;
      if(!haveAsia)
        {
         const datetime ae = m_sessions.ServerAt(day, m_sessions.AsiaEndMin());
         if(barTime >= ae)
           {
            bool used[4];
            string names[4];
            const int was = m_nLevels;
            for(int k = 0; k < was; k++)
              {
               used[k] = m_levels[k].used;
               names[k] = m_levels[k].name;
              }
            BuildLevels(barTime);
            for(int k = 0; k < m_nLevels; k++)
               for(int j = 0; j < was; j++)
                  if(m_levels[k].name == names[j])
                     m_levels[k].used = used[j];
           }
        }
     }

   UpdateShadows(bar);

   //--- Signal already out: follow it on bar data.
   if(m_state == GS_SW_PENDING || m_state == GS_SW_OPEN)
     {
      FollowUp(bar);
      if(m_state != GS_SW_IDLE)
         return;
     }

   const double atr = AtrAt(barTime);
   if(atr <= 0.0)
      return;
   string kz;
   const bool inKz = m_sessions.InKillZone(barTime, kz) || !m_p.killZoneOnly;

   //--- 1. Sweep
   if(m_state == GS_SW_IDLE)
     {
      if(!inKz)
         return;
      for(int k = 0; k < m_nLevels; k++)
        {
         if(m_levels[k].used || barTime < m_levels[k].activeFrom)
            continue;
         const double px = m_levels[k].price;
         // Price came from the other side: one of the 3 closes before this bar
         // was beyond the level (a sweep often takes 2-3 bars).
         bool cameFrom = false;
         for(int j = n - 2; j >= n - 4 && j >= 0 && !cameFrom; j--)
            cameFrom = m_levels[k].isLow ? r[j].close > px : r[j].close < px;
         const bool swept = cameFrom && (m_levels[k].isLow ? bar.low <= px - m_p.sweepMinATR * atr
                                                            : bar.high >= px + m_p.sweepMinATR * atr);
         if(!swept)
            continue;
         m_state = GS_SW_SWEPT;
         m_cSweep++;
         m_lvl = k;
         m_extreme = m_levels[k].isLow ? bar.low : bar.high;
         m_sweepTime = barTime;
         m_barsSweep = 1;
         m_disp = false;
         break;
        }
      if(m_state != GS_SW_SWEPT)
         return;
     }
   else if(m_state == GS_SW_SWEPT || m_state == GS_SW_RECLAIM)
     {
      if(m_p.killZoneOnly && !inKz)
        {
         Fail("kill zone ended");
         return;
        }
      const bool lowSide = m_levels[m_lvl].isLow;
      // After the reclaim, a re-test of the level is allowed; a close beyond
      // the sweep extreme means the sweep failed.
      if(m_state == GS_SW_RECLAIM && (lowSide ? bar.close < m_extreme : bar.close > m_extreme))
        {
         Fail("closed back beyond the sweep extreme");
         return;
        }
      m_extreme = lowSide ? MathMin(m_extreme, bar.low) : MathMax(m_extreme, bar.high);
      if(m_state == GS_SW_SWEPT)
         m_barsSweep++;
      else
         m_barsReclaim++;
     }

   GsSweepLevel lv = m_levels[m_lvl];
   const bool buy = lv.isLow;

   //--- 2. Reclaim
   if(m_state == GS_SW_SWEPT)
     {
      if(buy ? bar.close > lv.price : bar.close < lv.price)
        {
         m_state = GS_SW_RECLAIM;
         m_cReclaim++;
         m_reclaimTime = barTime;
         m_barsReclaim = 0;
         if(m_p.entryMode == GS_ENTRY_MARKET_RECLAIM)
           {
            BuildSignal(bar.close, 0.0, 0.0, atr, barTime);
            return;
           }
        }
      else
        {
         if(m_barsSweep >= m_p.reclaimBars)
            Fail("no reclaim in " + IntegerToString(m_p.reclaimBars) + " bars");
         return;
        }
     }

   //--- 3. Confirmation
   if(m_state == GS_SW_RECLAIM)
     {
      const double body = buy ? bar.close - bar.open : bar.open - bar.close;
      if(body >= m_p.dispBodyATR * atr)
         m_disp = true;
      if(Confirm(r, n, atr))
         return;   // signal out, or failed inside
      if(m_barsReclaim >= m_p.confirmBars)
         Fail("no displacement + BOS in " + IntegerToString(m_p.confirmBars) + " bars");
     }
  }

//+------------------------------------------------------------------+
bool CSetupSweep::TakeNewSignal(GsSweepSignal &s)
  {
   if(!m_newSignal)
      return false;
   m_newSignal = false;
   s = m_sig;
   return true;
  }

bool CSetupSweep::TakeNewOutcome(GsSweepSignal &s)
  {
   if(!m_newOutcome)
      return false;
   m_newOutcome = false;
   s = m_sig;
   return true;
  }

bool CSetupSweep::Current(GsSweepSignal &s) const
  {
   if(m_state != GS_SW_PENDING && m_state != GS_SW_OPEN)
      return false;
   s = m_sig;
   return true;
  }

//+------------------------------------------------------------------+
void CSetupSweep::AddShadow(void)
  {
   GsShadow sh;
   sh.isBuy = m_sig.isBuy;
   sh.entry = m_sig.entry;
   sh.dist  = MathAbs(m_sig.entry - m_sig.sl);
   if(sh.dist <= 0.0)
      return;
   sh.costR = SymbolInfoInteger(m_symbol, SYMBOL_SPREAD) * SymbolInfoDouble(m_symbol, SYMBOL_POINT) / sh.dist;
   sh.mfe   = 0.0;
   sh.bars  = 0;
   string kz;
   m_sessions.InKillZone(m_sig.confirmTime, kz);
   sh.kz  = kz == "London" ? 0 : (kz == "New York" ? 1 : 2);
   sh.lvl = StringFind(m_sig.levelName, "Asia") == 0 ? 0 : 1;
   const int n = ArraySize(m_sh);
   ArrayResize(m_sh, n + 1, 16);
   m_sh[n] = sh;
  }

//+------------------------------------------------------------------+
//| On a bar that touches the SL, the SL is assumed first (the high  |
//| of that bar does not count toward the excursion).                |
//+------------------------------------------------------------------+
void CSetupSweep::UpdateShadows(const MqlRates &bar)
  {
   for(int i = ArraySize(m_sh) - 1; i >= 0; i--)
     {
      const bool buy = m_sh[i].isBuy;
      const double sl = buy ? m_sh[i].entry - m_sh[i].dist : m_sh[i].entry + m_sh[i].dist;
      if(buy ? bar.low <= sl : bar.high >= sl)
        {
         Finalize(m_sh[i], true, -1.0);
         ArrayRemove(m_sh, i, 1);
         continue;
        }
      const double best = buy ? (bar.high - m_sh[i].entry) / m_sh[i].dist : (m_sh[i].entry - bar.low) / m_sh[i].dist;
      if(best > m_sh[i].mfe)
         m_sh[i].mfe = best;
      m_sh[i].bars++;
      if(m_sh[i].bars >= 48)
        {
         const double closeR = buy ? (bar.close - m_sh[i].entry) / m_sh[i].dist : (m_sh[i].entry - bar.close) / m_sh[i].dist;
         Finalize(m_sh[i], false, closeR);
         ArrayRemove(m_sh, i, 1);
        }
     }
  }

//+------------------------------------------------------------------+
void CSetupSweep::Finalize(const GsShadow &sh, const bool stopped, const double closeR)
  {
   double rrs[5] = {1.0, 1.5, 2.0, 2.5, 3.0};
   m_dN++;
   for(int k = 0; k < 5; k++)
     {
      double res = sh.mfe >= rrs[k] ? rrs[k] : (stopped ? -1.0 : closeR);
      res -= sh.costR;
      m_dSum[k] += res;
      if(res > 0.0)
         m_dPos[k] += res;
      else
         m_dNeg[k] -= res;
      if(sh.mfe >= rrs[k])
         m_dWin[k]++;
      if(k == 2)
        {
         if(sh.kz < 2)
           {
            m_bSum[sh.kz] += res;
            m_bN[sh.kz]++;
           }
         m_bSum[2 + sh.lvl] += res;
         m_bN[2 + sh.lvl]++;
        }
     }
  }

//+------------------------------------------------------------------+
string CSetupSweep::Diagnostics(void) const
  {
   if(m_dN == 0)
      return "no trades scored";
   double rrs[5] = {1.0, 1.5, 2.0, 2.5, 3.0};
   string s = StringFormat("%d trades, after spread (SL or 48 bars) |", m_dN);
   for(int k = 0; k < 5; k++)
      s += StringFormat(" RR%.1f: %+.1fR, %+.3fR/tr, PF %s, win %.0f%% |", rrs[k], m_dSum[k], m_dSum[k] / m_dN,
                        m_dNeg[k] > 0.0 ? DoubleToString(m_dPos[k] / m_dNeg[k], 2) : "inf", 100.0 * m_dWin[k] / m_dN);
   string names[4] = {"London", "New York", "Asia", "PDH/PDL"};
   s += " RR2 split:";
   for(int b = 0; b < 4; b++)
      s += StringFormat(" %s %d tr %+.3fR/tr;", names[b], m_bN[b], m_bN[b] > 0 ? m_bSum[b] / m_bN[b] : 0.0);
   return s;
  }

//+------------------------------------------------------------------+
string CSetupSweep::Funnel(void) const
  {
   const int closed = m_cWin + m_cLoss;
   const double net = m_winR - m_cLoss;
   const string perf = closed > 0 ? StringFormat("net %+.1fR, %.2fR/trade, PF %s, win %.0f%%", net, net / closed,
                                    m_cLoss > 0 ? DoubleToString(m_winR / m_cLoss, 2) : "inf",
                                    100.0 * m_cWin / closed) : "no closed trades";
   const string cfg = StringFormat("[entry %s, RR %.1f, trend %s, maxSL %.1fATR/$%.1f, KZ %s, disp %.1f] ",
                                   m_p.entryMode == GS_ENTRY_LIMIT_FVG ? "FVG" : (m_p.entryMode == GS_ENTRY_MARKET_BOS ? "BOS" : "RECLAIM"),
                                   m_p.rr, m_p.trendFilter ? "ON" : "off", m_p.maxSLATR, m_p.maxSLPrice,
                                   m_p.killZoneOnly ? "only" : "all", m_p.dispBodyATR);
   return cfg + StringFormat("sweeps %d -> reclaimed %d -> disp+BOS %d -> signals %d (bar data: win %d, loss %d, expired %d; %s) | "
                       "fails: no reclaim %d, closed back %d, no disp+BOS %d, no FVG %d, SL too big %d, "
                       "trend %d, no opposite liq %d, kill zone ended %d",
                       m_cSweep, m_cReclaim, m_cConfirm, m_cSignal, m_cWin, m_cLoss, m_cExpired, perf,
                       m_cFail[0], m_cFail[1], m_cFail[2], m_cFail[3], m_cFail[4], m_cFail[5], m_cFail[6], m_cFail[7]);
  }

//+------------------------------------------------------------------+
string CSetupSweep::Describe(void) const
  {
   if(m_lvl < 0 && m_state != GS_SW_PENDING && m_state != GS_SW_OPEN)
      return "Watching";
   const string side = (m_state == GS_SW_PENDING || m_state == GS_SW_OPEN) ? (m_sig.isBuy ? "BUY" : "SELL")
                       : (m_levels[m_lvl].isLow ? "BUY" : "SELL");
   switch(m_state)
     {
      case GS_SW_SWEPT:   return side + " " + m_levels[m_lvl].name + " swept";
      case GS_SW_RECLAIM: return side + " " + m_levels[m_lvl].name + " reclaimed";
      case GS_SW_PENDING: return side + " limit " + DoubleToString(m_sig.entry, _Digits);
      case GS_SW_OPEN:    return side + " " + m_sig.levelName + " in play";
      default:            return "Watching";
     }
  }

#endif // GS_SETUPSWEEP_MQH
