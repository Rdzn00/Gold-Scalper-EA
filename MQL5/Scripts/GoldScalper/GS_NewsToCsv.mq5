//+------------------------------------------------------------------+
//| GS_NewsToCsv.mq5                                                 |
//| Phase 2 helper: exports high-impact USD events from the MT5      |
//| economic calendar to MQL5/Files/GoldScalper/news.csv, so the     |
//| Strategy Tester (which has no calendar) can apply the news       |
//| filter on history (SPEC §7, §8).                                 |
//| Format: datetime_gmt,currency,impact,title                       |
//| Read-only on the account: this script never sends any order.     |
//+------------------------------------------------------------------+
#property copyright   "Gold Scalper EA"
#property version     "1.00"
#property description "Export high-impact USD news from the MT5 calendar to news.csv (for the Strategy Tester)."
#property strict
#property script_show_inputs

#include <GoldScalper/Sessions.mqh>

input group "Range (server time)"
input datetime InpFrom            = D'2022.01.01 00:00'; // From
input datetime InpTo              = 0;                   // To (0 = today + 30 days)

input group "Broker time (same as the EA)"
input int      InpBrokerGMTOffset = 2;                   // Broker GMT offset outside DST (hours)
input bool     InpAutoDST         = true;                // Auto +1h while US DST is active

input group "Output"
input string   InpFile            = "GoldScalper\\news.csv"; // File in MQL5/Files

//+------------------------------------------------------------------+
void OnStart()
  {
   CSessions sess;
   string err;
   if(!sess.Init(InpBrokerGMTOffset, InpAutoDST, "00:00", "06:00", "07:00", "10:00", "12:30", "15:30", err))
     {
      Alert("GS_NewsToCsv: " + err);
      return;
     }
   const datetime to = InpTo > 0 ? InpTo : TimeTradeServer() + 30 * 86400;
   if(to <= InpFrom)
     {
      Alert("GS_NewsToCsv: 'To' must be after 'From'");
      return;
     }

   const int h = FileOpen(InpFile, FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(h == INVALID_HANDLE)
     {
      Alert("GS_NewsToCsv: cannot write ", InpFile, " (", GetLastError(), ")");
      return;
     }
   FileWriteString(h, "datetime_gmt,currency,impact,title\r\n");

   int written = 0;
   datetime lastTime = 0;
   // Month-sized chunks keep each calendar request small.
   for(datetime a = InpFrom; a < to; a += 31 * 86400)
     {
      const datetime b = (a + 31 * 86400 < to) ? a + 31 * 86400 : to;
      MqlCalendarValue values[];
      ResetLastError();
      if(!CalendarValueHistory(values, a, b, NULL, "USD"))
        {
         PrintFormat("GS_NewsToCsv: calendar request %s - %s failed (%d)",
                     TimeToString(a, TIME_DATE), TimeToString(b, TIME_DATE), GetLastError());
         continue;
        }
      for(int i = 0; i < ArraySize(values); i++)
        {
         if(values[i].time < a || values[i].time >= b)
            continue;   // chunk edges: keep each event once
         MqlCalendarEvent ev;
         if(!CalendarEventById(values[i].event_id, ev) || ev.importance != CALENDAR_IMPORTANCE_HIGH)
            continue;
         string title = ev.name;
         StringReplace(title, "\r", " ");
         StringReplace(title, "\n", " ");
         const datetime gmt = sess.ToGMT(values[i].time);
         FileWriteString(h, TimeToString(gmt, TIME_DATE | TIME_MINUTES) + ",USD,High," + title + "\r\n");
         written++;
         if(values[i].time > lastTime)
            lastTime = values[i].time;
        }
     }
   FileClose(h);

   const string msg = StringFormat("GS_NewsToCsv: %d high-impact USD event(s) written to MQL5\\Files\\%s (last: %s server)",
                                   written, InpFile, lastTime > 0 ? TimeToString(lastTime, TIME_DATE | TIME_MINUTES) : "-");
   Print(msg);
   if(written == 0)
      Alert("GS_NewsToCsv: no events written. Is the calendar available (Tools > Options > Server: news enabled)?");
   else
      Alert(msg);
  }
//+------------------------------------------------------------------+
