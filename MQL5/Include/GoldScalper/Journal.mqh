//+------------------------------------------------------------------+
//| Journal.mqh — CSV log of every trade event                       |
//| Gold Scalper Toolkit                                             |
//|                                                                  |
//| File: MQL5/Files/GoldScalper/journal.csv (append only).          |
//| One row per event; rows of one trade share `position_id`.        |
//|   OPEN     order filled (EA buttons/setups, or EXTERNAL trade)   |
//|   PARTIAL  part of the position closed                           |
//|   CLOSE    position fully closed                                 |
//|   SKIP     trade not sent (e.g. "risiko terlalu kecil", cancel)  |
//|   LOCK     Gatekeeper locked for the day                         |
//|   SETUP    a setup signal (Setup A/B), with the Gatekeeper state  |
//| The weekly Python report (Phase 4) reads this file.              |
//+------------------------------------------------------------------+
#ifndef GS_JOURNAL_MQH
#define GS_JOURNAL_MQH

struct GsJournalRow
  {
   string            event;
   long              positionId;
   string            source;       // MANUAL, SETUP_A, SETUP_B, EXTERNAL
   string            direction;    // BUY / SELL
   double            lot;
   double            price;
   double            sl;
   double            tp;
   double            riskMoney;
   double            pl;           // money result of this event (close/partial)
   double            rMultiple;    // pl / riskMoney
   bool              gatekeeperOk;
   string            gatekeeperFailed;
   string            mode;
   string            session;
   string            note;
  };

class CJournal
  {
private:
   string            m_file;
   int               m_digits;

   static string     Clean(const string s);

public:
                     CJournal(void) : m_file("GoldScalper\\journal.csv"), m_digits(2) {}
   void              Init(const string fileName, const int priceDigits);
   static void       Reset(GsJournalRow &row);
   bool              Write(const GsJournalRow &row);
  };

//+------------------------------------------------------------------+
void CJournal::Init(const string fileName, const int priceDigits)
  {
   m_file   = fileName;
   m_digits = priceDigits;
  }

//+------------------------------------------------------------------+
void CJournal::Reset(GsJournalRow &row)
  {
   row.event = "";
   row.positionId = 0;
   row.source = "";
   row.direction = "";
   row.lot = 0.0;
   row.price = 0.0;
   row.sl = 0.0;
   row.tp = 0.0;
   row.riskMoney = 0.0;
   row.pl = 0.0;
   row.rMultiple = 0.0;
   row.gatekeeperOk = true;
   row.gatekeeperFailed = "";
   row.mode = "";
   row.session = "";
   row.note = "";
  }

//+------------------------------------------------------------------+
string CJournal::Clean(const string s)
  {
   string out = s;
   StringReplace(out, ",", ";");
   StringReplace(out, "\r", " ");
   StringReplace(out, "\n", " ");
   return out;
  }

//+------------------------------------------------------------------+
bool CJournal::Write(const GsJournalRow &row)
  {
   const int h = FileOpen(m_file, FILE_READ | FILE_WRITE | FILE_SHARE_READ | FILE_TXT | FILE_ANSI);
   if(h == INVALID_HANDLE)
     {
      PrintFormat("Journal: cannot open %s (error %d)", m_file, GetLastError());
      return false;
     }
   if(FileSize(h) == 0)
      FileWriteString(h, "time_server,event,position_id,symbol,source,direction,lot,price,sl,tp,"
                         "risk_money,pl_money,r_multiple,gatekeeper_ok,gatekeeper_failed,mode,session,balance,note\r\n");
   FileSeek(h, 0, SEEK_END);

   const string line =
      TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS) + "," +
      Clean(row.event) + "," +
      IntegerToString(row.positionId) + "," +
      _Symbol + "," +
      Clean(row.source) + "," +
      Clean(row.direction) + "," +
      DoubleToString(row.lot, 2) + "," +
      DoubleToString(row.price, m_digits) + "," +
      DoubleToString(row.sl, m_digits) + "," +
      DoubleToString(row.tp, m_digits) + "," +
      DoubleToString(row.riskMoney, 2) + "," +
      DoubleToString(row.pl, 2) + "," +
      DoubleToString(row.rMultiple, 2) + "," +
      (row.gatekeeperOk ? "1" : "0") + "," +
      Clean(row.gatekeeperFailed) + "," +
      Clean(row.mode) + "," +
      Clean(row.session) + "," +
      DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE), 2) + "," +
      Clean(row.note) + "\r\n";
   FileWriteString(h, line);
   FileClose(h);
   return true;
  }

#endif // GS_JOURNAL_MQH
