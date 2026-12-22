//+------------------------------------------------------------------+
//| SetupDraw.mqh — chart drawing of setup signals                   |
//| Gold Scalper Toolkit                                             |
//|                                                                  |
//| Per Setup A signal (prefix GSS_<id>_): sweep arrow, swept level, |
//| FVG box, entry / SL / TP lines until expiry or the outcome, and  |
//| a label ("A BUY · Asia L · 2.0R", later "WIN +2.0R").            |
//| Display only.                                                    |
//+------------------------------------------------------------------+
#ifndef GS_SETUPDRAW_MQH
#define GS_SETUPDRAW_MQH

#include <GoldScalper/SetupSweep.mqh>

#define GSS_PREFIX "GSS_"

#define GSS_CLR_ENTRY  C'157,189,245'
#define GSS_CLR_SL     C'248,113,113'
#define GSS_CLR_TP     C'52,211,153'
#define GSS_CLR_SWEEP  C'224,180,76'
#define GSS_CLR_FVG    C'26,36,56'
#define GSS_CLR_TEXT   C'201,206,214'

void GssCommon(const string name, const string tip)
  {
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetString(0, name, OBJPROP_TOOLTIP, tip);
  }

void GssSeg(const string name, const datetime t1, const datetime t2, const double price, const color clr,
            const ENUM_LINE_STYLE style, const int width, const string tip)
  {
   ObjectDelete(0, name);
   if(!ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price))
      return;
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   GssCommon(name, tip);
  }

void GssText(const string name, const datetime t, const double price, const string text, const color clr,
             const ENUM_ANCHOR_POINT anchor)
  {
   ObjectDelete(0, name);
   if(!ObjectCreate(0, name, OBJ_TEXT, 0, t, price))
      return;
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, anchor);
   GssCommon(name, text);
  }

string GssName(const GsSweepSignal &s, const string part)
  {
   return GSS_PREFIX + IntegerToString(s.id) + "_" + part;
  }

double GssR(const GsSweepSignal &s)
  {
   const double risk = MathAbs(s.entry - s.sl);
   return risk > 0.0 ? MathAbs(s.tp - s.entry) / risk : 0.0;
  }

//+------------------------------------------------------------------+
//| New signal: draw everything up to the expiry.                    |
//+------------------------------------------------------------------+
void GssDrawSignal(const GsSweepSignal &s)
  {
   const string side = s.isBuy ? "BUY" : "SELL";
   const string dot  = " " + ShortToString(0xB7) + " ";
   const datetime t2 = s.entryMode == GS_ENTRY_LIMIT_FVG ? s.expiry : s.confirmTime + 12 * PeriodSeconds(PERIOD_M5);

   // swept level, from the sweep to the confirmation
   GssSeg(GssName(s, "LVL"), s.sweepTime, s.confirmTime, s.level, GSS_CLR_SWEEP, STYLE_DOT, 1,
          s.levelName + " " + DoubleToString(s.level, _Digits));
   // sweep arrow at the extreme
   const string arrow = GssName(s, "SWP");
   ObjectDelete(0, arrow);
   if(ObjectCreate(0, arrow, OBJ_ARROW, 0, s.sweepTime, s.extreme))
     {
      ObjectSetInteger(0, arrow, OBJPROP_ARROWCODE, s.isBuy ? 233 : 234);
      ObjectSetInteger(0, arrow, OBJPROP_COLOR, GSS_CLR_SWEEP);
      ObjectSetInteger(0, arrow, OBJPROP_ANCHOR, s.isBuy ? ANCHOR_TOP : ANCHOR_BOTTOM);
      ObjectSetInteger(0, arrow, OBJPROP_WIDTH, 2);
      GssCommon(arrow, "Sweep of " + s.levelName + " at " + DoubleToString(s.extreme, _Digits));
     }
   // FVG box
   if(s.fvgHi > s.fvgLo && s.fvgLo > 0.0)
     {
      const string box = GssName(s, "FVG");
      ObjectDelete(0, box);
      if(ObjectCreate(0, box, OBJ_RECTANGLE, 0, s.sweepTime, s.fvgLo, t2, s.fvgHi))
        {
         ObjectSetInteger(0, box, OBJPROP_COLOR, GSS_CLR_FVG);
         ObjectSetInteger(0, box, OBJPROP_FILL, true);
         GssCommon(box, (StringFind(s.levelName, "OB") == 0 ? "OB " : "FVG ") + DoubleToString(s.fvgLo, _Digits) + " - " + DoubleToString(s.fvgHi, _Digits));
        }
     }
   // entry / SL / TP
   GssSeg(GssName(s, "EN"), s.confirmTime, t2, s.entry, GSS_CLR_ENTRY, STYLE_SOLID, 2,
          "Entry " + DoubleToString(s.entry, _Digits));
   GssSeg(GssName(s, "SL"), s.confirmTime, t2, s.sl, GSS_CLR_SL, STYLE_SOLID, 1, "SL " + DoubleToString(s.sl, _Digits));
   GssSeg(GssName(s, "TP"), s.confirmTime, t2, s.tp, GSS_CLR_TP, STYLE_SOLID, 1, "TP " + DoubleToString(s.tp, _Digits));
   const string tag = StringFind(s.levelName, "ORB") == 0 ? "B " : (StringFind(s.levelName, "PB") == 0 ? "C " : (StringFind(s.levelName, "OB") == 0 ? "D " : (StringFind(s.levelName, "MR") == 0 ? "E " : "A ")));
   GssText(GssName(s, "LBL"), s.confirmTime, s.tp, tag + side + dot + s.levelName + dot +
           DoubleToString(GssR(s), 1) + "R", GSS_CLR_TEXT, s.isBuy ? ANCHOR_LEFT_LOWER : ANCHOR_LEFT_UPPER);
  }

//+------------------------------------------------------------------+
//| Outcome: cut the lines at the outcome bar and label the result.  |
//+------------------------------------------------------------------+
void GssDrawOutcome(const GsSweepSignal &s)
  {
   const datetime t = s.outcomeTime + PeriodSeconds(PERIOD_M5);
   string txt = "";
   color  clr = GSS_CLR_TEXT;
   switch(s.outcome)
     {
      case GS_OUT_WIN:      txt = "WIN +" + DoubleToString(GssR(s), 1) + "R"; clr = GSS_CLR_TP; break;
      case GS_OUT_LOSS:     txt = "LOSS -1R";                                 clr = GSS_CLR_SL; break;
      case GS_OUT_EXPIRED:  txt = "EXPIRED";                                  break;
      case GS_OUT_SL_FIRST: txt = "CANCELLED (SL first)";                     break;
      default:              return;
     }
   string parts[3] = {"EN", "SL", "TP"};
   for(int i = 0; i < 3; i++)
     {
      const string n = GssName(s, parts[i]);
      if(ObjectFind(0, n) >= 0)
         ObjectMove(0, n, 1, t, ObjectGetDouble(0, n, OBJPROP_PRICE, 1));
     }
   const string fvg = GssName(s, "FVG");
   if(ObjectFind(0, fvg) >= 0 && s.outcome != GS_OUT_WIN && s.outcome != GS_OUT_LOSS)
      ObjectMove(0, fvg, 1, t, ObjectGetDouble(0, fvg, OBJPROP_PRICE, 1));
   GssText(GssName(s, "OUT"), t, s.entry, txt, clr, ANCHOR_LEFT);
  }

void GssDeleteAll(void)
  {
   ObjectsDeleteAll(0, GSS_PREFIX);
  }

#endif // GS_SETUPDRAW_MQH
