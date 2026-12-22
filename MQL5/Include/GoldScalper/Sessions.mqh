//+------------------------------------------------------------------+
//| Sessions.mqh — server time <-> GMT, DST, Asia range, kill zones   |
//| Gold Scalper Toolkit (SPEC §4)                                   |
//|                                                                  |
//| All session windows are defined in GMT. Everything the EA sees   |
//| is broker server time, converted with BrokerGMTOffset (+1 hour   |
//| while US daylight saving is active when AutoDST is on).          |
//| TimeGMT() is NOT used: in the Strategy Tester it is not real GMT.|
//+------------------------------------------------------------------+
#ifndef GS_SESSIONS_MQH
#define GS_SESSIONS_MQH

class CSessions
  {
private:
   int               m_winterOffset;   // broker offset in hours outside DST
   bool              m_autoDst;
   int               m_asiaStart;      // minutes of day, GMT
   int               m_asiaEnd;
   int               m_lonStart;
   int               m_lonEnd;
   int               m_nyStart;
   int               m_nyEnd;

   static datetime   MakeTime(const int year, const int mon, const int day, const int hour);
   static int        NthSunday(const int year, const int mon, const int n);
   static int        LastSunday(const int year, const int mon);
   static bool       InWindow(const int minute, const int start, const int end);
   int               GmtMinuteOfDay(const datetime server) const;

public:
                     CSessions(void);
   bool              Init(const int brokerGmtOffset, const bool autoDst,
                          const string asiaStart, const string asiaEnd,
                          const string londonStart, const string londonEnd,
                          const string nyStart, const string nyEnd, string &err);

   static int        ParseHHMM(const string text);     // "07:30" -> 450, -1 if invalid
   static bool       IsUsDst(const datetime utc);       // US daylight saving active?
   static bool       IsUkDst(const datetime utc);       // UK summer time (BST) active?

   int               OffsetHours(const datetime server) const;
   datetime          ToGMT(const datetime server) const;
   datetime          FromGMT(const datetime gmt) const;              // GMT -> server time
   //--- Server time of `gmtMinute` (minutes of the GMT day) on the GMT
   //    date that falls in the middle of the server day `serverDay`.
   datetime          ServerAt(const datetime serverDay, const int gmtMinute) const;
   //--- 00:00 GMT of the GMT date in the middle of the server day.
   datetime          GmtDate(const datetime serverDay) const;
   datetime          DayStart(const datetime server) const; // 00:00 server time
   bool              InAsia(const datetime server) const;
   bool              InLondonKZ(const datetime server) const;
   bool              InNewYorkKZ(const datetime server) const;
   bool              InKillZone(const datetime server, string &name) const;
   //--- Session bounds, minutes of the GMT day.
   int               AsiaStartMin(void) const   { return m_asiaStart; }
   int               AsiaEndMin(void) const     { return m_asiaEnd; }
   int               LondonStartMin(void) const { return m_lonStart; }
   int               LondonEndMin(void) const   { return m_lonEnd; }
   int               NYStartMin(void) const     { return m_nyStart; }
   int               NYEndMin(void) const       { return m_nyEnd; }
   string            SessionName(const datetime server) const;
  };

//+------------------------------------------------------------------+
CSessions::CSessions(void) : m_winterOffset(2), m_autoDst(true),
   m_asiaStart(0), m_asiaEnd(360), m_lonStart(420), m_lonEnd(600),
   m_nyStart(750), m_nyEnd(930)
  {
  }

//+------------------------------------------------------------------+
bool CSessions::Init(const int brokerGmtOffset, const bool autoDst,
                     const string asiaStart, const string asiaEnd,
                     const string londonStart, const string londonEnd,
                     const string nyStart, const string nyEnd, string &err)
  {
   err = "";
   if(brokerGmtOffset < -12 || brokerGmtOffset > 14)
     {
      err = "BrokerGMTOffset out of range";
      return false;
     }
   m_winterOffset = brokerGmtOffset;
   m_autoDst      = autoDst;

   m_asiaStart = ParseHHMM(asiaStart);
   m_asiaEnd   = ParseHHMM(asiaEnd);
   m_lonStart  = ParseHHMM(londonStart);
   m_lonEnd    = ParseHHMM(londonEnd);
   m_nyStart   = ParseHHMM(nyStart);
   m_nyEnd     = ParseHHMM(nyEnd);
   if(m_asiaStart < 0 || m_asiaEnd < 0 || m_lonStart < 0 || m_lonEnd < 0 || m_nyStart < 0 || m_nyEnd < 0)
     {
      err = "Session time must be HH:MM (00:00-23:59)";
      return false;
     }
   return true;
  }

//+------------------------------------------------------------------+
int CSessions::ParseHHMM(const string text)
  {
   string parts[];
   if(StringSplit(text, ':', parts) != 2)
      return -1;
   if(StringLen(parts[0]) < 1 || StringLen(parts[0]) > 2 || StringLen(parts[1]) != 2)
      return -1;
   for(int p = 0; p < 2; p++)
      for(int i = 0; i < StringLen(parts[p]); i++)
        {
         const ushort c = StringGetCharacter(parts[p], i);
         if(c < '0' || c > '9')
            return -1;
        }
   const int h = (int)StringToInteger(parts[0]);
   const int m = (int)StringToInteger(parts[1]);
   if(h > 23 || m > 59)
      return -1;
   return h * 60 + m;
  }

//+------------------------------------------------------------------+
datetime CSessions::MakeTime(const int year, const int mon, const int day, const int hour)
  {
   MqlDateTime t;
   ZeroMemory(t);
   t.year = year;
   t.mon  = mon;
   t.day  = day;
   t.hour = hour;
   return StructToTime(t);
  }

//+------------------------------------------------------------------+
int CSessions::NthSunday(const int year, const int mon, const int n)
  {
   MqlDateTime first;
   TimeToStruct(MakeTime(year, mon, 1, 0), first);
   const int firstSunday = 1 + (7 - first.day_of_week) % 7;
   return firstSunday + 7 * (n - 1);
  }

//+------------------------------------------------------------------+
int CSessions::LastSunday(const int year, const int mon)
  {
   const int y = mon == 12 ? year + 1 : year;
   const int m = mon == 12 ? 1 : mon + 1;
   MqlDateTime last;
   TimeToStruct(MakeTime(y, m, 1, 0) - 86400, last);   // last day of `mon`
   return last.day - last.day_of_week;
  }

//+------------------------------------------------------------------+
//| UK summer time: last Sunday of March 01:00 UTC until last Sunday |
//| of October 01:00 UTC.                                            |
//+------------------------------------------------------------------+
bool CSessions::IsUkDst(const datetime utc)
  {
   MqlDateTime t;
   TimeToStruct(utc, t);
   const datetime start = MakeTime(t.year, 3, LastSunday(t.year, 3), 1);
   const datetime end   = MakeTime(t.year, 10, LastSunday(t.year, 10), 1);
   return utc >= start && utc < end;
  }

//+------------------------------------------------------------------+
//| US DST: 2nd Sunday of March 02:00 EST (07:00 UTC) until          |
//| 1st Sunday of November 02:00 EDT (06:00 UTC).                    |
//+------------------------------------------------------------------+
bool CSessions::IsUsDst(const datetime utc)
  {
   MqlDateTime t;
   TimeToStruct(utc, t);
   const datetime start = MakeTime(t.year, 3, NthSunday(t.year, 3, 2), 7);
   const datetime end   = MakeTime(t.year, 11, NthSunday(t.year, 11, 1), 6);
   return utc >= start && utc < end;
  }

//+------------------------------------------------------------------+
int CSessions::OffsetHours(const datetime server) const
  {
   if(!m_autoDst)
      return m_winterOffset;
   // Approximate UTC with the winter offset; only the hour around a switch can differ.
   const datetime approxUtc = server - (datetime)(m_winterOffset * 3600);
   return m_winterOffset + (IsUsDst(approxUtc) ? 1 : 0);
  }

//+------------------------------------------------------------------+
datetime CSessions::ToGMT(const datetime server) const
  {
   return server - (datetime)(OffsetHours(server) * 3600);
  }

//+------------------------------------------------------------------+
datetime CSessions::FromGMT(const datetime gmt) const
  {
   const int off = m_winterOffset + ((m_autoDst && IsUsDst(gmt)) ? 1 : 0);
   return gmt + (datetime)(off * 3600);
  }

//+------------------------------------------------------------------+
datetime CSessions::GmtDate(const datetime serverDay) const
  {
   const long mid = (long)ToGMT(DayStart(serverDay) + 12 * 3600);
   return (datetime)(mid - mid % 86400);
  }

datetime CSessions::ServerAt(const datetime serverDay, const int gmtMinute) const
  {
   return FromGMT(GmtDate(serverDay) + (datetime)(gmtMinute * 60));
  }

//+------------------------------------------------------------------+
datetime CSessions::DayStart(const datetime server) const
  {
   const long t = (long)server;
   return (datetime)(t - t % 86400);
  }

//+------------------------------------------------------------------+
int CSessions::GmtMinuteOfDay(const datetime server) const
  {
   MqlDateTime t;
   TimeToStruct(ToGMT(server), t);
   return t.hour * 60 + t.min;
  }

//+------------------------------------------------------------------+
bool CSessions::InWindow(const int minute, const int start, const int end)
  {
   if(start == end)
      return false;
   if(start < end)
      return minute >= start && minute < end;
   return minute >= start || minute < end;   // window crosses midnight
  }

//+------------------------------------------------------------------+
bool CSessions::InAsia(const datetime server) const
  {
   return InWindow(GmtMinuteOfDay(server), m_asiaStart, m_asiaEnd);
  }

bool CSessions::InLondonKZ(const datetime server) const
  {
   return InWindow(GmtMinuteOfDay(server), m_lonStart, m_lonEnd);
  }

bool CSessions::InNewYorkKZ(const datetime server) const
  {
   return InWindow(GmtMinuteOfDay(server), m_nyStart, m_nyEnd);
  }

//+------------------------------------------------------------------+
bool CSessions::InKillZone(const datetime server, string &name) const
  {
   if(InLondonKZ(server))
     {
      name = "London";
      return true;
     }
   if(InNewYorkKZ(server))
     {
      name = "New York";
      return true;
     }
   name = "Luar KZ";
   return false;
  }

//+------------------------------------------------------------------+
string CSessions::SessionName(const datetime server) const
  {
   string kz;
   if(InKillZone(server, kz))
      return kz;
   if(InAsia(server))
      return "Asia";
   return "Luar sesi";
  }

#endif // GS_SESSIONS_MQH
