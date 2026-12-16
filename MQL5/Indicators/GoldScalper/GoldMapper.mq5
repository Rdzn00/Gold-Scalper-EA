//+------------------------------------------------------------------+
//| GoldMapper.mq5                                                   |
//| Gold Scalper Toolkit — chart mapping for XAUUSD M5 (SPEC §2, §9) |
//|                                                                  |
//| Draws, for the last few server days:                             |
//|  - PDH / PDL (previous server day high / low)                    |
//|  - Asia range box (GMT window) and its high / low extended       |
//|  - London and New York kill zones (GMT windows)                  |
//|  - fractal swing highs / lows (plot buffers)                     |
//|  - high-impact USD news with its blackout window                 |
//| Draws only. It never sends, changes or closes an order.          |
//+------------------------------------------------------------------+
#property copyright   "Gold Scalper EA"
#property version     "1.00"
#property description "GoldMapper: PDH/PDL, Asia range, kill zones, swings and USD news. Draws only, never trades."
#property strict
#property icon        "\\Images\\GoldScalper\\GoldScalper.ico"
#property tester_file "GoldScalper\\news.csv"
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   2
#property indicator_label1  "Swing high"
#property indicator_type1   DRAW_ARROW
#property indicator_color1  C'139,147,161'
#property indicator_width1  1
#property indicator_label2  "Swing low"
#property indicator_type2   DRAW_ARROW
#property indicator_color2  C'139,147,161'
#property indicator_width2  1

#include <GoldScalper/Sessions.mqh>
#include <GoldScalper/Levels.mqh>
#include <GoldScalper/NewsFilter.mqh>

//--- Inputs -----------------------------------------------------------
input group "Sessions (times in GMT) - keep the same as the EA"
input int    InpBrokerGMTOffset = 2;       // Broker GMT offset outside DST (hours)
input bool   InpAutoDST         = true;    // Auto +1h while US DST is active
input string InpAsiaStartGMT    = "00:00"; // Asia range start (GMT)
input string InpAsiaEndGMT      = "06:00"; // Asia range end (GMT)
input string InpLondonStartGMT  = "07:00"; // London kill zone start (GMT)
input string InpLondonEndGMT    = "10:00"; // London kill zone end (GMT)
input string InpNYStartGMT      = "12:30"; // New York kill zone start (GMT)
input string InpNYEndGMT        = "15:30"; // New York kill zone end (GMT)

input group "What to draw"
input int    InpDays            = 3;       // Server days to draw (today included)
input bool   InpShowPDHL        = true;    // PDH / PDL
input bool   InpShowAsia        = true;    // Asia range box + high / low
input bool   InpShowKillZones   = true;    // London / New York kill zones
input bool   InpShowSwings      = true;    // Swing highs / lows
input int    InpSwingLen        = 3;       // Swing fractal length (bars each side)
input bool   InpShowNews        = true;    // High-impact USD news + blackout window
input int    InpNewsBeforeMin   = 30;      // News blackout: minutes before
input int    InpNewsAfterMin    = 30;      // News blackout: minutes after
input bool   InpShowLabels      = true;    // Text labels on the levels

input group "Colours"
input color  InpClrPD           = C'224,180,76';   // PDH / PDL
input color  InpClrAsia         = C'157,189,245';  // Asia high / low
input color  InpClrAsiaFill     = C'22,30,46';     // Asia box fill
input color  InpClrLondon       = C'18,30,26';     // London kill zone fill
input color  InpClrNY           = C'34,27,16';     // New York kill zone fill
input color  InpClrNews         = C'248,113,113';  // News line
input color  InpClrNewsFill     = C'46,20,23';     // News blackout fill

#define GSM_PREFIX "GSM_"

//--- State ------------------------------------------------------------
CSessions   g_sess;
CNewsFilter g_news;
double      g_swingHi[];
double      g_swingLo[];
datetime    g_lastBar = 0;

//+------------------------------------------------------------------+
int OnInit()
  {
   string err;
   if(!g_sess.Init(InpBrokerGMTOffset, InpAutoDST, InpAsiaStartGMT, InpAsiaEndGMT,
                   InpLondonStartGMT, InpLondonEndGMT, InpNYStartGMT, InpNYEndGMT, err))
     {
      Alert("GoldMapper: " + err);
      return INIT_PARAMETERS_INCORRECT;
     }
   SetIndexBuffer(0, g_swingHi, INDICATOR_DATA);
   SetIndexBuffer(1, g_swingLo, INDICATOR_DATA);
   PlotIndexSetInteger(0, PLOT_ARROW, 159);
   PlotIndexSetInteger(1, PLOT_ARROW, 159);
   PlotIndexSetInteger(0, PLOT_ARROW_SHIFT, -8);
   PlotIndexSetInteger(1, PLOT_ARROW_SHIFT, 8);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetInteger(0, PLOT_DRAW_TYPE, InpShowSwings ? DRAW_ARROW : DRAW_NONE);
   PlotIndexSetInteger(1, PLOT_DRAW_TYPE, InpShowSwings ? DRAW_ARROW : DRAW_NONE);
   IndicatorSetString(INDICATOR_SHORTNAME, "GoldMapper");
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);

   g_news.Init(GetPointer(g_sess), InpShowNews, "USD", InpNewsBeforeMin, InpNewsAfterMin, "GoldScalper\\news.csv");
   g_lastBar = 0;
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0, GSM_PREFIX);
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
  {
   const int L = InpSwingLen < 1 ? 1 : InpSwingLen;
   if(rates_total < 2 * L + 3)
      return 0;

   //--- Swings: a fractal at bar i needs L closed bars on each side
   //    (the last bar, rates_total - 1, is still forming).
   int start = prev_calculated - 2 * L - 2;
   if(prev_calculated == 0 || start < L)
     {
      ArrayInitialize(g_swingHi, EMPTY_VALUE);
      ArrayInitialize(g_swingLo, EMPTY_VALUE);
      start = L;
     }
   for(int i = start; i < rates_total; i++)
     {
      g_swingHi[i] = EMPTY_VALUE;
      g_swingLo[i] = EMPTY_VALUE;
      if(i + L > rates_total - 2)
         continue;
      bool isHi = true, isLo = true;
      for(int k = 1; k <= L && (isHi || isLo); k++)
        {
         if(high[i] <= high[i - k] || high[i] <= high[i + k])
            isHi = false;
         if(low[i] >= low[i - k] || low[i] >= low[i + k])
            isLo = false;
        }
      if(isHi)
         g_swingHi[i] = high[i];
      if(isLo)
         g_swingLo[i] = low[i];
     }

   //--- Objects: redraw on each new bar
   if(time[rates_total - 1] != g_lastBar)
     {
      g_lastBar = time[rates_total - 1];
      DrawMap();
     }
   return rates_total;
  }

//+------------------------------------------------------------------+
//| Object helpers                                                   |
//+------------------------------------------------------------------+
void ObjCommon(const string name, const string tip)
  {
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetString(0, name, OBJPROP_TOOLTIP, tip);
  }

void Segment(const string name, const datetime t1, const datetime t2, const double price, const color clr,
             const ENUM_LINE_STYLE style, const int width, const string tip)
  {
   if(!ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price))
      return;
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjCommon(name, tip);
  }

void Area(const string name, const datetime t1, const datetime t2, const double p1, const double p2,
          const color clr, const string tip)
  {
   if(!ObjectCreate(0, name, OBJ_RECTANGLE, 0, t1, p1, t2, p2))
      return;
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FILL, true);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjCommon(name, tip);
  }

void Label(const string name, const datetime t, const double price, const string text, const color clr,
           const ENUM_ANCHOR_POINT anchor)
  {
   if(!InpShowLabels)
      return;
   if(!ObjectCreate(0, name, OBJ_TEXT, 0, t, price))
      return;
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 7);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, anchor);
   // Behind the chart, like the lines: the EA panel stays on top of it.
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjCommon(name, text);
  }

string Px(const double p) { return DoubleToString(p, _Digits); }

//+------------------------------------------------------------------+
//| Draw all levels, boxes, zones and news for the last InpDays days.|
//+------------------------------------------------------------------+
void DrawMap()
  {
   ObjectsDeleteAll(0, GSM_PREFIX);
   const datetime now = TimeCurrent();
   const int days = InpDays < 1 ? 1 : InpDays;
   datetime oldest = now;

   for(int d = 0; d < days; d++)
     {
      const datetime dayStart = iTime(_Symbol, PERIOD_D1, d);
      if(dayStart == 0)
         break;
      oldest = dayStart;
      const datetime dayEnd = dayStart + 86400;
      const string ds = TimeToString(dayStart, TIME_DATE);

      //--- Kill zones (drawn first: they sit behind everything)
      if(InpShowKillZones)
        {
         datetime ls = g_sess.ServerAt(dayStart, g_sess.LondonStartMin());
         datetime le = g_sess.ServerAt(dayStart, g_sess.LondonEndMin());
         if(le <= ls)
            le += 86400;
         datetime ns = g_sess.ServerAt(dayStart, g_sess.NYStartMin());
         datetime ne = g_sess.ServerAt(dayStart, g_sess.NYEndMin());
         if(ne <= ns)
            ne += 86400;
         Area(GSM_PREFIX + "KZL_" + ds, ls, le, 0.0, 1000000.0, InpClrLondon,
              "London kill zone " + TimeToString(ls, TIME_MINUTES) + "-" + TimeToString(le, TIME_MINUTES) + " server");
         Area(GSM_PREFIX + "KZN_" + ds, ns, ne, 0.0, 1000000.0, InpClrNY,
              "New York kill zone " + TimeToString(ns, TIME_MINUTES) + "-" + TimeToString(ne, TIME_MINUTES) + " server");
        }

      //--- Asia range
      if(InpShowAsia)
        {
         const datetime as = g_sess.ServerAt(dayStart, g_sess.AsiaStartMin());
         datetime ae = g_sess.ServerAt(dayStart, g_sess.AsiaEndMin());
         if(ae <= as)
            ae += 86400;
         double ah = 0.0, al = 0.0;
         if(as < now && CLevels::RangeHL(_Symbol, as, ae < now ? ae : now + 1, ah, al))
           {
            const bool done = now >= ae;
            Area(GSM_PREFIX + "ASIA_" + ds, as, ae, al, ah, InpClrAsiaFill,
                 "Asia range " + Px(al) + " - " + Px(ah) + (done ? "" : " (forming)"));
            if(done)
              {
               Segment(GSM_PREFIX + "AH_" + ds, ae, dayEnd, ah, InpClrAsia, STYLE_DOT, 1, "Asia high " + Px(ah));
               Segment(GSM_PREFIX + "AL_" + ds, ae, dayEnd, al, InpClrAsia, STYLE_DOT, 1, "Asia low " + Px(al));
              }
            Label(GSM_PREFIX + "AHt_" + ds, as, ah, "Asia H " + Px(ah), InpClrAsia, ANCHOR_LEFT_LOWER);
            Label(GSM_PREFIX + "ALt_" + ds, as, al, "Asia L " + Px(al), InpClrAsia, ANCHOR_LEFT_UPPER);
           }
        }

      //--- PDH / PDL
      if(InpShowPDHL)
        {
         double ph = 0.0, pl = 0.0;
         if(CLevels::PrevDayHL(_Symbol, dayStart, ph, pl))
           {
            Segment(GSM_PREFIX + "PDH_" + ds, dayStart, dayEnd, ph, InpClrPD, STYLE_DASH, 1, "PDH " + Px(ph));
            Segment(GSM_PREFIX + "PDL_" + ds, dayStart, dayEnd, pl, InpClrPD, STYLE_DASH, 1, "PDL " + Px(pl));
            Label(GSM_PREFIX + "PDHt_" + ds, dayStart, ph, "PDH " + Px(ph), InpClrPD, ANCHOR_LEFT_LOWER);
            Label(GSM_PREFIX + "PDLt_" + ds, dayStart, pl, "PDL " + Px(pl), InpClrPD, ANCHOR_LEFT_UPPER);
           }
        }
     }

   //--- High-impact USD news: line at the event, shaded blackout window
   if(InpShowNews)
     {
      g_news.Refresh(now);
      const datetime until = now + 2 * 86400;
      for(int i = 0; i < g_news.Count(); i++)
        {
         GsNewsEvent ev;
         if(!g_news.GetEvent(i, ev) || ev.time < oldest || ev.time > until)
            continue;
         const string id = IntegerToString((long)ev.time) + "_" + IntegerToString(i);
         Area(GSM_PREFIX + "NWB_" + id, ev.time - (datetime)(InpNewsBeforeMin * 60), ev.time + (datetime)(InpNewsAfterMin * 60),
              0.0, 1000000.0, InpClrNewsFill, "News blackout: " + ev.title);
         const string vl = GSM_PREFIX + "NW_" + id;
         if(ObjectCreate(0, vl, OBJ_VLINE, 0, ev.time, 0.0))
           {
            ObjectSetInteger(0, vl, OBJPROP_COLOR, InpClrNews);
            ObjectSetInteger(0, vl, OBJPROP_STYLE, STYLE_DOT);
            ObjectSetInteger(0, vl, OBJPROP_BACK, true);
            ObjectSetString(0, vl, OBJPROP_TEXT, ev.title);
            ObjCommon(vl, "USD news " + TimeToString(ev.time, TIME_DATE | TIME_MINUTES) + " server: " + ev.title);
           }
        }
     }
   ChartRedraw(0);
  }
//+------------------------------------------------------------------+
