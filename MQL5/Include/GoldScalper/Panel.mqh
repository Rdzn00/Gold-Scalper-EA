//+------------------------------------------------------------------+
//| Panel.mqh — on-chart panel: Trade Manager -> Gatekeeper -> Hari  |
//| ini, plus manual BUY / SELL buttons (SPEC §3, §7, §10 mockup)    |
//| Gold Scalper Toolkit                                             |
//|                                                                  |
//| Pure display: the EA fills GsPanelData and calls Update().       |
//| Clicks are reported back through IsBuyClick / IsSellClick.       |
//+------------------------------------------------------------------+
#ifndef GS_PANEL_MQH
#define GS_PANEL_MQH

#include <GoldScalper/Common.mqh>
#include <GoldScalper/Gatekeeper.mqh>

#define GS_PANEL_W      300
#define GS_ROW_H        18
#define GS_PAD          10

struct GsPanelData
  {
   string            mode;
   string            symbolLine;     // "XAUUSD.m · M5 · Baki 2,000.00 USD"
   string            riskLine;       // "1.0% = 20.00 USD"
   string            slLine;         // "Swing (ATRx1.5)"
   string            tpLine;         // "RR 2.0"
   string            tmLine;         // "1.0R | 50%@1.0R | ATRx1.5"
   string            buyLine;        // lot for BUY, e.g. "0.04"
   string            sellLine;       // lot for SELL
   string            slInfo;         // "4.95 / 5.10" SL distance buy / sell
   int               tradesToday;
   int               maxTrades;
   int               consecLosses;
   int               maxConsec;
   double            plToday;
   string            dailyLossLine;  // "0.00 / 60.00"
   string            targetLine;     // "OFF" or "12.00 / 50.00"
   string            dayName;
  };

class CPanel
  {
private:
   long              m_chart;
   int               m_x;
   int               m_y;
   int               m_height;
   bool              m_created;

   string            Name(const string id) const { return GS_OBJ_PREFIX + "pnl_" + id; }
   void              Rect(const string id, const int x, const int y, const int w, const int h,
                          const color bg, const color border);
   void              Text(const string id, const int x, const int y, const string text, const color clr,
                          const int size = 9, const string font = "Arial", const ENUM_ANCHOR_POINT anchor = ANCHOR_LEFT_UPPER);
   void              Button(const string id, const int x, const int y, const int w, const int h,
                            const string text, const color bg, const color fg);
   int               Row(const int y, const string id, const string key, const string value, const color valueClr);

public:
                     CPanel(void) : m_chart(0), m_x(10), m_y(25), m_height(0), m_created(false) {}
                    ~CPanel(void) { Destroy(); }
   void              Init(const long chart, const int x, const int y);
   void              Update(const GsPanelData &d, CGatekeeper &gk);
   void              Destroy(void);
   bool              IsBuyClick(const string objName) const  { return objName == Name("btn_buy"); }
   bool              IsSellClick(const string objName) const { return objName == Name("btn_sell"); }
   void              ResetButtons(void);
   // Strategy Tester: clicks reach the chart but not OnChartEvent, so read the button state.
   bool              BuyPressed(void) const  { return ObjectGetInteger(m_chart, Name("btn_buy"), OBJPROP_STATE) != 0; }
   bool              SellPressed(void) const { return ObjectGetInteger(m_chart, Name("btn_sell"), OBJPROP_STATE) != 0; }
  };

//--- Palette (dark, matches docs/mockups).
#define GS_C_BG       C'20,26,34'
#define GS_C_HEAD     C'16,21,28'
#define GS_C_LINE     C'42,51,64'
#define GS_C_TEXT     C'215,221,229'
#define GS_C_MUTED    C'133,146,163'
#define GS_C_GOLD     C'224,180,76'
#define GS_C_GREEN    C'47,191,113'
#define GS_C_RED      C'229,83,75'
#define GS_C_AMBER    C'224,160,48'
#define GS_C_BUY      C'29,107,67'
#define GS_C_SELL     C'138,47,42'
#define GS_C_GO_BG    C'20,51,34'
#define GS_C_STOP_BG  C'58,21,19'

//+------------------------------------------------------------------+
void CPanel::Init(const long chart, const int x, const int y)
  {
   m_chart = chart;
   m_x = x;
   m_y = y;
  }

//+------------------------------------------------------------------+
void CPanel::Rect(const string id, const int x, const int y, const int w, const int h,
                  const color bg, const color border)
  {
   const string n = Name(id);
   if(ObjectFind(m_chart, n) < 0)
     {
      ObjectCreate(m_chart, n, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(m_chart, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(m_chart, n, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(m_chart, n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(m_chart, n, OBJPROP_HIDDEN, true);
      ObjectSetInteger(m_chart, n, OBJPROP_BACK, false);
     }
   ObjectSetInteger(m_chart, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(m_chart, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(m_chart, n, OBJPROP_XSIZE, w);
   ObjectSetInteger(m_chart, n, OBJPROP_YSIZE, h);
   ObjectSetInteger(m_chart, n, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(m_chart, n, OBJPROP_COLOR, border);
  }

//+------------------------------------------------------------------+
void CPanel::Text(const string id, const int x, const int y, const string text, const color clr,
                  const int size, const string font, const ENUM_ANCHOR_POINT anchor)
  {
   const string n = Name(id);
   if(ObjectFind(m_chart, n) < 0)
     {
      ObjectCreate(m_chart, n, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(m_chart, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(m_chart, n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(m_chart, n, OBJPROP_HIDDEN, true);
     }
   ObjectSetInteger(m_chart, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(m_chart, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(m_chart, n, OBJPROP_ANCHOR, anchor);
   // An empty OBJ_LABEL shows the word "Label"; use a space instead.
   ObjectSetString(m_chart, n, OBJPROP_TEXT, text == "" ? " " : text);
   ObjectSetString(m_chart, n, OBJPROP_FONT, font);
   ObjectSetInteger(m_chart, n, OBJPROP_FONTSIZE, size);
   ObjectSetInteger(m_chart, n, OBJPROP_COLOR, clr);
  }

//+------------------------------------------------------------------+
void CPanel::Button(const string id, const int x, const int y, const int w, const int h,
                    const string text, const color bg, const color fg)
  {
   const string n = Name(id);
   if(ObjectFind(m_chart, n) < 0)
     {
      ObjectCreate(m_chart, n, OBJ_BUTTON, 0, 0, 0);
      ObjectSetInteger(m_chart, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(m_chart, n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(m_chart, n, OBJPROP_HIDDEN, true);
      ObjectSetString(m_chart, n, OBJPROP_FONT, "Arial Bold");
      ObjectSetInteger(m_chart, n, OBJPROP_FONTSIZE, 9);
     }
   ObjectSetInteger(m_chart, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(m_chart, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(m_chart, n, OBJPROP_XSIZE, w);
   ObjectSetInteger(m_chart, n, OBJPROP_YSIZE, h);
   ObjectSetString(m_chart, n, OBJPROP_TEXT, text);
   ObjectSetInteger(m_chart, n, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(m_chart, n, OBJPROP_COLOR, fg);
   ObjectSetInteger(m_chart, n, OBJPROP_BORDER_COLOR, bg);
  }

//+------------------------------------------------------------------+
int CPanel::Row(const int y, const string id, const string key, const string value, const color valueClr)
  {
   Text(id + "_k", m_x + GS_PAD, y, key, GS_C_MUTED);
   Text(id + "_v", m_x + GS_PANEL_W - GS_PAD, y, value, valueClr, 9, "Consolas", ANCHOR_RIGHT_UPPER);
   return y + GS_ROW_H;
  }

//+------------------------------------------------------------------+
void CPanel::Update(const GsPanelData &d, CGatekeeper &gk)
  {
   const int x = m_x;
   int y = m_y;

   //--- Header
   Rect("bg", x, y, GS_PANEL_W, MathMax(m_height, 100), GS_C_BG, GS_C_LINE);
   Rect("head", x + 1, y + 1, GS_PANEL_W - 2, 42, GS_C_HEAD, GS_C_HEAD);
   Text("title", x + GS_PAD, y + 7, "GOLD SCALPER  BETA", GS_C_GOLD, 10, "Arial Bold");
   Text("mode", x + GS_PANEL_W - GS_PAD, y + 7, d.mode, d.mode == "ALERT_ONLY" ? GS_C_GREEN : GS_C_GOLD,
        9, "Consolas", ANCHOR_RIGHT_UPPER);
   Text("sym", x + GS_PAD, y + 25, d.symbolLine, GS_C_MUTED, 8, "Consolas");
   y += 50;

   //--- Trade Manager
   Text("h_tm", x + GS_PAD, y, "TRADE MANAGER", GS_C_MUTED, 8, "Arial Bold");
   y += GS_ROW_H;
   y = Row(y, "risk", "Risiko / trade", d.riskLine, GS_C_TEXT);
   y = Row(y, "sl", "SL auto", d.slLine, GS_C_TEXT);
   y = Row(y, "tp", "TP", d.tpLine, GS_C_TEXT);
   y = Row(y, "tm", "BE | Partial | Trail", d.tmLine, GS_C_TEXT);
   y += 4;
   const int bw = (GS_PANEL_W - 2 * GS_PAD - 8) / 2;
   Button("btn_buy", x + GS_PAD, y, bw, 36, "BUY  " + d.buyLine, GS_C_BUY, clrWhite);
   Button("btn_sell", x + GS_PAD + bw + 8, y, bw, 36, "SELL  " + d.sellLine, GS_C_SELL, clrWhite);
   y += 42;
   y = Row(y, "slinfo", "Jarak SL beli / jual", d.slInfo, GS_C_TEXT);
   y += 2;

   //--- Gatekeeper
   const bool go = gk.CanEnter();
   Rect("sep1", x + 1, y, GS_PANEL_W - 2, 1, GS_C_LINE, GS_C_LINE);
   y += 8;
   Text("h_gk", x + GS_PAD, y, "GATEKEEPER", GS_C_MUTED, 8, "Arial Bold");
   Text("h_gk_n", x + GS_PANEL_W - GS_PAD, y,
        IntegerToString(gk.PassedCount()) + "/" + IntegerToString(gk.Count()), GS_C_MUTED, 8, "Arial Bold", ANCHOR_RIGHT_UPPER);
   y += GS_ROW_H;
   for(int i = 0; i < GS_MAX_CHECKS; i++)
     {
      GsCheck c;
      const string id = "chk" + IntegerToString(i);
      if(!gk.GetCheck(i, c))
        {
         ObjectDelete(m_chart, Name(id + "_i"));
         ObjectDelete(m_chart, Name(id + "_k"));
         ObjectDelete(m_chart, Name(id + "_v"));
         continue;
        }
      const string icon = c.state == GS_CHECK_OK ? "OK" : (c.state == GS_CHECK_FAIL ? "X" : "!");
      const color  ic   = c.state == GS_CHECK_OK ? GS_C_GREEN : (c.state == GS_CHECK_FAIL ? GS_C_RED : GS_C_AMBER);
      Text(id + "_i", x + GS_PAD, y, icon, ic, 9, "Arial Bold");
      Text(id + "_k", x + GS_PAD + 26, y, c.name, GS_C_TEXT);
      Text(id + "_v", x + GS_PANEL_W - GS_PAD, y, c.detail, GS_C_MUTED, 9, "Consolas", ANCHOR_RIGHT_UPPER);
      y += GS_ROW_H;
     }
   y += 4;
   Rect("status", x + GS_PAD, y, GS_PANEL_W - 2 * GS_PAD, 40, go ? GS_C_GO_BG : GS_C_STOP_BG, go ? GS_C_GREEN : GS_C_RED);
   Text("status_t", x + GS_PANEL_W / 2, y + 5, go ? "BOLEH MASUK" : "JANGAN MASUK", go ? GS_C_GREEN : GS_C_RED,
        11, "Arial Bold", ANCHOR_UPPER);
   string sub = "";
   if(gk.IsLocked())
      sub = gk.LockReason() + " - kunci hingga " + TimeToString(gk.LockUntil(), TIME_DATE | TIME_MINUTES);
   else if(!go)
      sub = "butang manual: amaran sahaja";
   Text("status_s", x + GS_PANEL_W / 2, y + 23, sub, go ? GS_C_GREEN : GS_C_RED, 8, "Arial", ANCHOR_UPPER);
   y += 48;

   //--- Hari ini
   Rect("sep2", x + 1, y, GS_PANEL_W - 2, 1, GS_C_LINE, GS_C_LINE);
   y += 8;
   Text("h_day", x + GS_PAD, y, "HARI INI", GS_C_MUTED, 8, "Arial Bold");
   Text("h_day_n", x + GS_PANEL_W - GS_PAD, y, d.dayName, GS_C_MUTED, 8, "Arial Bold", ANCHOR_RIGHT_UPPER);
   y += GS_ROW_H;
   y = Row(y, "d_tr", "Trade", IntegerToString(d.tradesToday) + " / " + IntegerToString(d.maxTrades),
           d.tradesToday >= d.maxTrades ? GS_C_RED : GS_C_TEXT);
   y = Row(y, "d_cl", "Rugi berturut", IntegerToString(d.consecLosses) + " / " + IntegerToString(d.maxConsec),
           d.consecLosses >= d.maxConsec ? GS_C_RED : GS_C_TEXT);
   y = Row(y, "d_pl", "P/L hari ini", (d.plToday >= 0 ? "+" : "") + GsMoney(d.plToday),
           d.plToday >= 0 ? GS_C_GREEN : GS_C_RED);
   y = Row(y, "d_dl", "Had rugi harian", d.dailyLossLine, GS_C_TEXT);
   y = Row(y, "d_tg", "Sasaran harian", d.targetLine, GS_C_TEXT);
   y += 6;

   const int h = y - m_y;
   if(h != m_height)
     {
      m_height = h;
      Rect("bg", x, m_y, GS_PANEL_W, m_height, GS_C_BG, GS_C_LINE);
     }
   m_created = true;
   ChartRedraw(m_chart);
  }

//+------------------------------------------------------------------+
void CPanel::ResetButtons(void)
  {
   ObjectSetInteger(m_chart, Name("btn_buy"), OBJPROP_STATE, false);
   ObjectSetInteger(m_chart, Name("btn_sell"), OBJPROP_STATE, false);
   ChartRedraw(m_chart);
  }

//+------------------------------------------------------------------+
void CPanel::Destroy(void)
  {
   if(!m_created)
      return;
   ObjectsDeleteAll(m_chart, GS_OBJ_PREFIX + "pnl_");
   m_created = false;
   ChartRedraw(m_chart);
  }

#endif // GS_PANEL_MQH
