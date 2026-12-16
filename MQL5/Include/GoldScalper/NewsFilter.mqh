//+------------------------------------------------------------------+
//| NewsFilter.mqh — high-impact USD news windows (SPEC §7)          |
//| Gold Scalper Toolkit                                             |
//|                                                                  |
//| Live: the MT5 economic calendar (CalendarValueHistory), events   |
//| of the US with CALENDAR_IMPORTANCE_HIGH. Calendar times are in   |
//| trade-server time.                                               |
//| Strategy Tester (no calendar there): MQL5/Files/GoldScalper/     |
//| news.csv with lines  datetime_gmt,currency,impact,title          |
//| e.g.  2026.12.18 13:30,USD,High,Retail Sales m/m                 |
//| GMT is converted to server time with CSessions (offset + DST).   |
//|                                                                  |
//| Blackout = [event - before, event + after] minutes.              |
//+------------------------------------------------------------------+
#ifndef GS_NEWSFILTER_MQH
#define GS_NEWSFILTER_MQH

#include <GoldScalper/Sessions.mqh>

struct GsNewsEvent
  {
   datetime          time;       // server time
   string            title;
  };

enum ENUM_GS_NEWS_SOURCE
  {
   GS_NEWS_NONE     = 0,   // no data loaded
   GS_NEWS_CALENDAR = 1,   // MT5 economic calendar
   GS_NEWS_CSV      = 2    // news.csv
  };

class CNewsFilter
  {
private:
   CSessions        *m_sessions;
   bool              m_enabled;
   string            m_currency;      // "USD"
   int               m_before;        // minutes
   int               m_after;         // minutes
   string            m_csvFile;       // relative to MQL5/Files
   ENUM_GS_NEWS_SOURCE m_source;
   GsNewsEvent       m_events[];      // sorted by time
   datetime          m_lastLoad;      // calendar reload throttle (local time)
   string            m_error;

   void              Add(const datetime t, const string title);
   void              SortEvents(void);
   bool              LoadCalendar(const datetime now);
   bool              LoadCsv(void);

public:
                     CNewsFilter(void);
   void              Init(CSessions *sessions, const bool enabled, const string currency,
                          const int beforeMin, const int afterMin, const string csvFile);
   void              Refresh(const datetime now);

   bool              Enabled(void) const        { return m_enabled; }
   bool              HasData(void) const        { return m_source != GS_NEWS_NONE; }
   ENUM_GS_NEWS_SOURCE Source(void) const       { return m_source; }
   int               Count(void) const          { return ArraySize(m_events); }
   string            LastError(void) const      { return m_error; }
   int               BeforeMin(void) const      { return m_before; }
   int               AfterMin(void) const       { return m_after; }

   //--- Event whose blackout window holds `now` (the earliest such one).
   bool              Blackout(const datetime now, GsNewsEvent &ev) const;
   //--- First event at or after `now`.
   bool              Next(const datetime now, GsNewsEvent &ev) const;
   bool              GetEvent(const int i, GsNewsEvent &ev) const;

   //--- Pure helpers, used by GS_SelfTest.
   static bool       InWindow(const datetime ev, const datetime now, const int beforeMin, const int afterMin);
   static bool       ParseCsvLine(const string line, datetime &gmt, string &currency, string &impact, string &title);
  };

//+------------------------------------------------------------------+
CNewsFilter::CNewsFilter(void) : m_sessions(NULL), m_enabled(true), m_currency("USD"), m_before(30), m_after(30),
   m_csvFile("GoldScalper\\news.csv"), m_source(GS_NEWS_NONE), m_lastLoad(0), m_error("")
  {
  }

//+------------------------------------------------------------------+
void CNewsFilter::Init(CSessions *sessions, const bool enabled, const string currency,
                       const int beforeMin, const int afterMin, const string csvFile)
  {
   m_sessions = sessions;
   m_enabled  = enabled;
   m_currency = currency;
   m_before   = beforeMin < 0 ? 0 : beforeMin;
   m_after    = afterMin < 0 ? 0 : afterMin;
   m_csvFile  = csvFile;
   m_lastLoad = 0;
   ArrayResize(m_events, 0);
   m_source = GS_NEWS_NONE;
   if(!m_enabled)
      return;
   // The tester has no calendar: load the CSV once for the whole test.
   if(MQLInfoInteger(MQL_TESTER))
      LoadCsv();
  }

//+------------------------------------------------------------------+
//| Live: reload the calendar every 10 minutes (it can change: new   |
//| or moved events); fall back to the CSV if the calendar fails.    |
//+------------------------------------------------------------------+
void CNewsFilter::Refresh(const datetime now)
  {
   if(!m_enabled || MQLInfoInteger(MQL_TESTER))
      return;
   const datetime local = TimeLocal();
   if(m_lastLoad != 0 && local - m_lastLoad < 600)
      return;
   m_lastLoad = local;
   if(LoadCalendar(now))
      return;
   if(m_source != GS_NEWS_CSV)
      LoadCsv();
  }

//+------------------------------------------------------------------+
void CNewsFilter::Add(const datetime t, const string title)
  {
   const int n = ArraySize(m_events);
   ArrayResize(m_events, n + 1, 64);
   m_events[n].time  = t;
   m_events[n].title = title;
  }

//+------------------------------------------------------------------+
void CNewsFilter::SortEvents(void)
  {
   const int n = ArraySize(m_events);
   for(int i = 1; i < n; i++)   // insertion sort: small lists
     {
      GsNewsEvent key = m_events[i];
      int j = i - 1;
      while(j >= 0 && m_events[j].time > key.time)
        {
         m_events[j + 1] = m_events[j];
         j--;
        }
      m_events[j + 1] = key;
     }
  }

//+------------------------------------------------------------------+
bool CNewsFilter::LoadCalendar(const datetime now)
  {
   MqlCalendarValue values[];
   ResetLastError();
   if(!CalendarValueHistory(values, now - 2 * 86400, now + 7 * 86400, NULL, m_currency))
     {
      m_error = "calendar error " + IntegerToString(GetLastError());
      return false;
     }
   ArrayResize(m_events, 0);
   const int n = ArraySize(values);
   for(int i = 0; i < n; i++)
     {
      MqlCalendarEvent ev;
      if(!CalendarEventById(values[i].event_id, ev))
         continue;
      if(ev.importance != CALENDAR_IMPORTANCE_HIGH)
         continue;
      Add(values[i].time, ev.name);
     }
   SortEvents();
   m_source = GS_NEWS_CALENDAR;
   m_error = "";
   return true;
  }

//+------------------------------------------------------------------+
bool CNewsFilter::LoadCsv(void)
  {
   ResetLastError();
   const int h = FileOpen(m_csvFile, FILE_READ | FILE_TXT | FILE_ANSI | FILE_SHARE_READ);
   if(h == INVALID_HANDLE)
     {
      m_error = "no " + m_csvFile + " (" + IntegerToString(GetLastError()) + ")";
      return false;
     }
   ArrayResize(m_events, 0);
   while(!FileIsEnding(h))
     {
      const string line = FileReadString(h);
      datetime gmt;
      string cur, impact, title;
      if(!ParseCsvLine(line, gmt, cur, impact, title))
         continue;
      if(StringCompare(cur, m_currency, false) != 0 || StringCompare(impact, "High", false) != 0)
         continue;
      Add(m_sessions != NULL ? m_sessions.FromGMT(gmt) : gmt, title);
     }
   FileClose(h);
   SortEvents();
   m_source = GS_NEWS_CSV;
   m_error = ArraySize(m_events) == 0 ? "news.csv has no high-impact " + m_currency + " events" : "";
   return true;
  }

//+------------------------------------------------------------------+
bool CNewsFilter::InWindow(const datetime ev, const datetime now, const int beforeMin, const int afterMin)
  {
   return now >= ev - (datetime)(beforeMin * 60) && now <= ev + (datetime)(afterMin * 60);
  }

//+------------------------------------------------------------------+
//| "2026.12.18 13:30,USD,High,Retail Sales m/m" (also 2026-12-18).  |
//| Header and lines starting with # are skipped. The title may hold |
//| commas: everything after the third comma is the title.           |
//+------------------------------------------------------------------+
bool CNewsFilter::ParseCsvLine(const string line, datetime &gmt, string &currency, string &impact, string &title)
  {
   gmt = 0;
   currency = "";
   impact = "";
   title = "";
   string s = line;
   StringTrimLeft(s);
   StringTrimRight(s);
   if(s == "" || StringGetCharacter(s, 0) == '#')
      return false;
   const int c1 = StringFind(s, ",");
   const int c2 = c1 < 0 ? -1 : StringFind(s, ",", c1 + 1);
   const int c3 = c2 < 0 ? -1 : StringFind(s, ",", c2 + 1);
   if(c3 < 0)
      return false;
   string when = StringSubstr(s, 0, c1);
   currency = StringSubstr(s, c1 + 1, c2 - c1 - 1);
   impact   = StringSubstr(s, c2 + 1, c3 - c2 - 1);
   title    = StringSubstr(s, c3 + 1);
   StringTrimLeft(when);
   StringTrimRight(when);
   StringTrimLeft(currency);
   StringTrimRight(currency);
   StringTrimLeft(impact);
   StringTrimRight(impact);
   StringTrimLeft(title);
   StringTrimRight(title);
   StringReplace(when, "-", ".");
   // Expect "YYYY.MM.DD HH:MM" (seconds optional).
   if(StringLen(when) < 16 || StringGetCharacter(when, 4) != '.' || StringGetCharacter(when, 13) != ':')
      return false;
   gmt = StringToTime(when);
   return gmt > 0 && currency != "";
  }

//+------------------------------------------------------------------+
bool CNewsFilter::Blackout(const datetime now, GsNewsEvent &ev) const
  {
   const int n = ArraySize(m_events);
   for(int i = 0; i < n; i++)
     {
      if(m_events[i].time - (datetime)(m_before * 60) > now)
         break;   // sorted: later events start their window later
      if(InWindow(m_events[i].time, now, m_before, m_after))
        {
         ev = m_events[i];
         return true;
        }
     }
   return false;
  }

//+------------------------------------------------------------------+
bool CNewsFilter::Next(const datetime now, GsNewsEvent &ev) const
  {
   const int n = ArraySize(m_events);
   for(int i = 0; i < n; i++)
      if(m_events[i].time >= now)
        {
         ev = m_events[i];
         return true;
        }
   return false;
  }

//+------------------------------------------------------------------+
bool CNewsFilter::GetEvent(const int i, GsNewsEvent &ev) const
  {
   if(i < 0 || i >= ArraySize(m_events))
      return false;
   ev = m_events[i];
   return true;
  }

#endif // GS_NEWSFILTER_MQH
