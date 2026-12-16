//+------------------------------------------------------------------+
//| Gatekeeper.mqh — entry filters and daily lock (SPEC §7)          |
//| Gold Scalper Toolkit                                             |
//|                                                                  |
//| Checks: kill zone, spread, USD news (NewsFilter), trades today,  |
//| consecutive losses, daily loss, optional daily target.           |
//| Daily figures are rebuilt from deal history each refresh, so     |
//| they survive restarts. The lock itself is also stored in a       |
//| terminal GlobalVariable until the next server day (SPEC §7).     |
//|                                                                  |
//| Definitions (SPEC §7, owner answers 2026-12-16):                 |
//| - Day starts 00:00 server time.                                  |
//| - Daily loss = closed P/L today vs start-of-day balance          |
//|   (floating P/L not counted).                                    |
//| - A position closed by its breakeven SL is not a loss.           |
//| - Trades today counts every position opened on the symbol        |
//|   today (manual included); a partial close is still 1 trade.     |
//| - Manual buttons: warned while conditions fail (STANDBY); since  |
//|   panel v2 (PANEL_V2.md) they do nothing while LOCKED. That rule |
//|   lives in the EA / panel, not here.                             |
//+------------------------------------------------------------------+
#ifndef GS_GATEKEEPER_MQH
#define GS_GATEKEEPER_MQH

#include <GoldScalper/Common.mqh>
#include <GoldScalper/Sessions.mqh>
#include <GoldScalper/NewsFilter.mqh>

#define GS_MAX_CHECKS 8

struct GsCheck
  {
   string            name;
   ENUM_GS_CHECK     state;
   string            detail;
  };

struct GsDayStats
  {
   int               trades;           // positions opened today on the symbol
   int               consecLosses;     // latest closed positions in a row with loss
   double            closedPL;         // closed P/L today, all symbols (money)
   double            dayStartBalance;  // balance - closedPL
   double            lossPct;          // daily loss as % of start balance (>= 0)
  };

enum ENUM_GS_LOCK
  {
   GS_LOCK_NONE        = 0,
   GS_LOCK_CONSEC_LOSS = 1,
   GS_LOCK_DAILY_LOSS  = 2,
   GS_LOCK_TARGET      = 3
  };

class CGatekeeper
  {
private:
   string            m_symbol;
   CSessions        *m_sessions;
   CNewsFilter      *m_news;           // NULL = no news check
   int               m_maxTrades;
   int               m_maxConsecLoss;
   double            m_dailyLossPct;
   double            m_dailyTarget;     // money, 0 = OFF
   int               m_maxSpread;       // points
   bool              m_onlyKillZone;

   GsCheck           m_checks[GS_MAX_CHECKS];
   int               m_count;
   GsDayStats        m_stats;
   ENUM_GS_LOCK      m_lock;
   datetime          m_lockUntil;
   bool              m_lockJustSet;

   void              Add(const string name, const ENUM_GS_CHECK state, const string detail);
   void              ComputeDayStats(const datetime now);
   void              UpdateLock(const datetime now);

public:
                     CGatekeeper(void);
   void              Init(const string symbol, CSessions *sessions, const int maxTrades, const int maxConsecLoss,
                          const double dailyLossPct, const double dailyTarget, const int maxSpread,
                          const bool onlyKillZone);
   void              SetNews(CNewsFilter *news)        { m_news = news; }
   void              Refresh(void);

   bool              CanEnter(void) const;
   int               Count(void) const                 { return m_count; }
   bool              GetCheck(const int i, GsCheck &c) const;
   int               PassedCount(void) const;
   string            FailedList(void) const;
   void              GetStats(GsDayStats &s) const     { s = m_stats; }
   bool              IsLocked(void) const              { return m_lock != GS_LOCK_NONE; }
   string            LockReason(void) const;
   datetime          LockUntil(void) const             { return m_lockUntil; }
   bool              TakeLockEvent(void);              // true once, right after a new lock
   int               MaxTrades(void) const             { return m_maxTrades; }
   int               MaxConsecLoss(void) const         { return m_maxConsecLoss; }
   double            DailyLossPct(void) const          { return m_dailyLossPct; }
   double            DailyTarget(void) const           { return m_dailyTarget; }
  };

//+------------------------------------------------------------------+
CGatekeeper::CGatekeeper(void) : m_symbol(""), m_sessions(NULL), m_news(NULL), m_maxTrades(3), m_maxConsecLoss(2),
   m_dailyLossPct(3.0), m_dailyTarget(0.0), m_maxSpread(35), m_onlyKillZone(true),
   m_count(0), m_lock(GS_LOCK_NONE), m_lockUntil(0), m_lockJustSet(false)
  {
   ZeroMemory(m_stats);
  }

//+------------------------------------------------------------------+
void CGatekeeper::Init(const string symbol, CSessions *sessions, const int maxTrades, const int maxConsecLoss,
                       const double dailyLossPct, const double dailyTarget, const int maxSpread,
                       const bool onlyKillZone)
  {
   m_symbol        = symbol;
   m_sessions      = sessions;
   m_maxTrades     = maxTrades;
   m_maxConsecLoss = maxConsecLoss;
   m_dailyLossPct  = dailyLossPct;
   m_dailyTarget   = dailyTarget;
   m_maxSpread     = maxSpread;
   m_onlyKillZone  = onlyKillZone;
  }

//+------------------------------------------------------------------+
void CGatekeeper::Add(const string name, const ENUM_GS_CHECK state, const string detail)
  {
   if(m_count >= GS_MAX_CHECKS)
      return;
   m_checks[m_count].name   = name;
   m_checks[m_count].state  = state;
   m_checks[m_count].detail = detail;
   m_count++;
  }

//+------------------------------------------------------------------+
void CGatekeeper::ComputeDayStats(const datetime now)
  {
   ZeroMemory(m_stats);
   const datetime dayStart = m_sessions.DayStart(now);
   if(!HistorySelect(dayStart, now + 60))
      return;

   long   posIds[];
   double posPL[];
   long   posLastOut[];
   int    nPos = 0;

   const int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
     {
      const ulong ticket = HistoryDealGetTicket(i);
      if(ticket == 0)
         continue;
      const ENUM_DEAL_TYPE type = (ENUM_DEAL_TYPE)HistoryDealGetInteger(ticket, DEAL_TYPE);
      if(type != DEAL_TYPE_BUY && type != DEAL_TYPE_SELL)
         continue;   // skip balance/credit operations

      const double money = HistoryDealGetDouble(ticket, DEAL_PROFIT) + HistoryDealGetDouble(ticket, DEAL_SWAP) +
                           HistoryDealGetDouble(ticket, DEAL_COMMISSION) + HistoryDealGetDouble(ticket, DEAL_FEE);
      m_stats.closedPL += money;

      if(HistoryDealGetString(ticket, DEAL_SYMBOL) != m_symbol)
         continue;

      const ENUM_DEAL_ENTRY entry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(ticket, DEAL_ENTRY);
      if(entry == DEAL_ENTRY_IN)
         m_stats.trades++;

      const long posId = HistoryDealGetInteger(ticket, DEAL_POSITION_ID);
      int idx = -1;
      for(int k = 0; k < nPos; k++)
         if(posIds[k] == posId)
           {
            idx = k;
            break;
           }
      if(idx < 0)
        {
         idx = nPos++;
         ArrayResize(posIds, nPos);
         ArrayResize(posPL, nPos);
         ArrayResize(posLastOut, nPos);
         posIds[idx] = posId;
         posPL[idx] = 0.0;
         posLastOut[idx] = 0;
        }
      posPL[idx] += money;
      if(entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_OUT_BY || entry == DEAL_ENTRY_INOUT)
         posLastOut[idx] = (long)HistoryDealGetInteger(ticket, DEAL_TIME);
     }

   // Consecutive losses: fully closed positions, newest first.
   bool used[];
   ArrayResize(used, nPos);
   for(int k = 0; k < nPos; k++)
      used[k] = false;
   for(int pass = 0; pass < nPos; pass++)
     {
      int best = -1;
      for(int k = 0; k < nPos; k++)
        {
         if(used[k] || posLastOut[k] == 0)
            continue;
         if(best < 0 || posLastOut[k] > posLastOut[best])
            best = k;
        }
      if(best < 0)
         break;
      used[best] = true;
      if(PositionSelectByTicket((ulong)posIds[best]))
         continue;   // still open (only partially closed)
      const bool closedAtBreakeven = GsGvFlag("BE", posIds[best]);
      if(posPL[best] < 0.0 && !closedAtBreakeven)
         m_stats.consecLosses++;
      else
         break;
     }

   m_stats.dayStartBalance = AccountInfoDouble(ACCOUNT_BALANCE) - m_stats.closedPL;
   if(m_stats.closedPL < 0.0 && m_stats.dayStartBalance > 0.0)
      m_stats.lossPct = -m_stats.closedPL / m_stats.dayStartBalance * 100.0;
  }

//+------------------------------------------------------------------+
void CGatekeeper::UpdateLock(const datetime now)
  {
   const string keyUntil = GsGvKey("LOCK_UNTIL");
   const string keyCode  = GsGvKey("LOCK_CODE");

   ENUM_GS_LOCK lock = GS_LOCK_NONE;
   if(m_maxConsecLoss > 0 && m_stats.consecLosses >= m_maxConsecLoss)
      lock = GS_LOCK_CONSEC_LOSS;
   else if(m_dailyLossPct > 0.0 && m_stats.lossPct >= m_dailyLossPct)
      lock = GS_LOCK_DAILY_LOSS;
   else if(m_dailyTarget > 0.0 && m_stats.closedPL >= m_dailyTarget)
      lock = GS_LOCK_TARGET;

   const datetime nextDay = m_sessions.DayStart(now) + 86400;

   if(lock != GS_LOCK_NONE)
     {
      if(m_lock == GS_LOCK_NONE)
         m_lockJustSet = true;
      m_lock = lock;
      m_lockUntil = nextDay;
      GlobalVariableSet(keyUntil, (double)nextDay);
      GlobalVariableSet(keyCode, (double)lock);
      return;
     }

   // No lock from today's figures: honour a stored lock that has not expired.
   if(GlobalVariableCheck(keyUntil))
     {
      const datetime until = (datetime)(long)GlobalVariableGet(keyUntil);
      if(until > now)
        {
         m_lock = (ENUM_GS_LOCK)(int)GlobalVariableGet(keyCode);
         m_lockUntil = until;
         return;
        }
      GlobalVariableDel(keyUntil);
      GlobalVariableDel(keyCode);
     }
   m_lock = GS_LOCK_NONE;
   m_lockUntil = 0;
  }

//+------------------------------------------------------------------+
void CGatekeeper::Refresh(void)
  {
   if(m_sessions == NULL)
      return;
   const datetime now = TimeCurrent();
   ComputeDayStats(now);
   UpdateLock(now);

   m_count = 0;

   string kz;
   const bool inKz = m_sessions.InKillZone(now, kz);
   if(m_onlyKillZone)
      Add("Kill zone", inKz ? GS_CHECK_OK : GS_CHECK_FAIL, kz);
   else
      Add("Kill zone", GS_CHECK_OK, "OFF");

   const long spread = SymbolInfoInteger(m_symbol, SYMBOL_SPREAD);
   Add("Spread", spread <= m_maxSpread ? GS_CHECK_OK : GS_CHECK_FAIL,
       IntegerToString(spread) + " / " + IntegerToString(m_maxSpread) + " pt");

   // USD news (SPEC §7): blocks [event - before, event + after].
   if(m_news == NULL || !m_news.Enabled())
      Add("Berita USD", GS_CHECK_OK, "OFF");
   else
     {
      m_news.Refresh(now);
      GsNewsEvent ev;
      if(!m_news.HasData())
         Add("Berita USD", GS_CHECK_WARN, "tiada data");
      else if(m_news.Blackout(now, ev))
         Add("Berita USD", GS_CHECK_FAIL, ev.title + " " + TimeToString(ev.time, TIME_MINUTES));
      else if(m_news.Next(now, ev))
         Add("Berita USD", GS_CHECK_OK, "seterusnya " + TimeToString(ev.time, TIME_MINUTES));
      else
         Add("Berita USD", GS_CHECK_OK, "tiada");
     }

   Add("Trade hari ini", m_stats.trades < m_maxTrades ? GS_CHECK_OK : GS_CHECK_FAIL,
       IntegerToString(m_stats.trades) + " / " + IntegerToString(m_maxTrades));

   // 0 = OFF, consistent with UpdateLock().
   Add("Rugi berturut", (m_maxConsecLoss <= 0 || m_stats.consecLosses < m_maxConsecLoss) ? GS_CHECK_OK : GS_CHECK_FAIL,
       IntegerToString(m_stats.consecLosses) + " / " + (m_maxConsecLoss > 0 ? IntegerToString(m_maxConsecLoss) : "OFF"));

   Add("Had rugi harian", m_stats.lossPct < m_dailyLossPct ? GS_CHECK_OK : GS_CHECK_FAIL,
       DoubleToString(m_stats.lossPct, 1) + " / " + DoubleToString(m_dailyLossPct, 1) + "%");

   if(m_dailyTarget > 0.0)
      Add("Sasaran harian", m_stats.closedPL < m_dailyTarget ? GS_CHECK_OK : GS_CHECK_FAIL,
          GsMoney(m_stats.closedPL) + " / " + GsMoney(m_dailyTarget));

   if(IsLocked())
      Add("Kunci harian", GS_CHECK_FAIL, LockReason());
  }

//+------------------------------------------------------------------+
bool CGatekeeper::CanEnter(void) const
  {
   for(int i = 0; i < m_count; i++)
      if(m_checks[i].state == GS_CHECK_FAIL)
         return false;
   return m_count > 0;
  }

//+------------------------------------------------------------------+
bool CGatekeeper::GetCheck(const int i, GsCheck &c) const
  {
   if(i < 0 || i >= m_count)
      return false;
   c = m_checks[i];
   return true;
  }

//+------------------------------------------------------------------+
int CGatekeeper::PassedCount(void) const
  {
   int n = 0;
   for(int i = 0; i < m_count; i++)
      if(m_checks[i].state != GS_CHECK_FAIL)
         n++;
   return n;
  }

//+------------------------------------------------------------------+
string CGatekeeper::FailedList(void) const
  {
   string s = "";
   for(int i = 0; i < m_count; i++)
      if(m_checks[i].state == GS_CHECK_FAIL)
         s += (s == "" ? "" : "; ") + m_checks[i].name + " (" + m_checks[i].detail + ")";
   return s;
  }

//+------------------------------------------------------------------+
string CGatekeeper::LockReason(void) const
  {
   switch(m_lock)
     {
      case GS_LOCK_CONSEC_LOSS: return IntegerToString(m_maxConsecLoss) + " rugi berturut";
      case GS_LOCK_DAILY_LOSS:  return "had rugi harian " + DoubleToString(m_dailyLossPct, 1) + "%";
      case GS_LOCK_TARGET:      return "sasaran harian dicapai";
      default:                  return "";
     }
  }

//+------------------------------------------------------------------+
bool CGatekeeper::TakeLockEvent(void)
  {
   const bool ev = m_lockJustSet;
   m_lockJustSet = false;
   return ev;
  }

#endif // GS_GATEKEEPER_MQH
