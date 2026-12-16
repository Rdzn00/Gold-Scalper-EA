//+------------------------------------------------------------------+
//| Panel.mqh — EA panel v2, drawn on one CCanvas bitmap (PANEL_V2)  |
//| Gold Scalper Toolkit                                             |
//|                                                                  |
//| Pure display. The EA fills GsPanelData each refresh and calls    |
//| Update(); the canvas is redrawn only when the data changed.      |
//| Clicks: the EA passes CHARTEVENT_OBJECT_CLICK coordinates to     |
//| HitTest(), which returns the action under the cursor.            |
//| No Gatekeeper / Risk / TradeManager logic lives here.            |
//+------------------------------------------------------------------+
#ifndef GS_PANEL_MQH
#define GS_PANEL_MQH

#include <Canvas/Canvas.mqh>
#include <GoldScalper/Common.mqh>

//--- Base layout in CSS pixels of the mock-up (artboard "EA panel v2").
#define GS_PW        360
#define GS_PH        760   // 880 in PANEL_V2; content needs 760 (no empty band)
#define GS_PAD       14
#define GS_GAP       10
#define GS_MAX_HITS  8

//--- Palette (PANEL_V2 §3), 0xRRGGBB.
#define GS_RGB_BG        0x0B0F15
#define GS_RGB_BG_BRD    0x222A36
#define GS_RGB_CARD      0x131922
#define GS_RGB_CARD_BRD  0x1F2733
#define GS_RGB_TEXT      0xE6E8EC
#define GS_RGB_TEXT2     0xC9CED6
#define GS_RGB_LABEL     0x8B93A1
#define GS_RGB_GOLD      0xE0B44C
#define GS_RGB_BUY       0x2563EB
#define GS_RGB_SELL      0xD97706
#define GS_RGB_OK        0x34D399
#define GS_RGB_WARN      0xFBBF24
#define GS_RGB_FAIL      0xF87171
#define GS_RGB_EMPTY     0x2A3240

//--- Panel state shown in the status card.
enum ENUM_GS_PANEL_STATE
  {
   GS_PS_STANDBY = 0,
   GS_PS_CLEARED = 1,
   GS_PS_LOCKED  = 2
  };

//--- Input: force a state for screenshots / testing (display only).
enum ENUM_GS_FORCE_STATE
  {
   GS_FORCE_NONE    = 0, // NONE (real state)
   GS_FORCE_STANDBY = 1, // STANDBY
   GS_FORCE_CLEARED = 2, // CLEARED
   GS_FORCE_LOCKED  = 3  // LOCKED
  };

//--- Input: which top corner the panel sits in.
enum ENUM_GS_PANEL_CORNER
  {
   GS_CORNER_LEFT  = 0, // Left
   GS_CORNER_RIGHT = 1  // Right
  };

//--- What a click hit.
enum ENUM_GS_PANEL_ACTION
  {
   GS_PA_NONE    = 0,
   GS_PA_BUY     = 1,
   GS_PA_SELL    = 2,
   GS_PA_RISK_05 = 3,
   GS_PA_RISK_1  = 4,
   GS_PA_RISK_2  = 5
  };

struct GsPanelCell
  {
   string            label;
   string            value;
   ENUM_GS_CHECK     state;
   bool              highlight;      // OK value shown in light green (e.g. "NY active")
  };

struct GsPanelData
  {
   string              mode;          // "ALERT ONLY"
   bool                debug;         // DebugForceState active
   string              symLine;       // "XAUUSD.m · M5 · server 11:50"
   string              balance;       // "$2,030.54"
   string              pl;            // "+$30.54"
   bool                plNegative;
   string              risk;          // "$20.31"

   ENUM_GS_PANEL_STATE state;
   string              reason;
   int                 score;
   int                 scoreMax;
   GsPanelCell         cell[6];

   double              riskPct;       // current effective risk %
   string              slLine;        // "Swing · ATR×1.5"
   string              tpLine;        // "RR 2.0"
   string              buyLot;        // "0.03" or "-"
   string              buySub;        // "SL 5.58 · $16.74"
   string              sellLot;
   string              sellSub;
   string              note;          // under the buttons when not CLEARED ("" = none)
   string              chipK[3];      // "BE", "Partial", "Trail"
   string              chipV[3];      // "1.0R", "@1R", "1.5 ATR"

   string              dayShort;      // "WED"
   string              targetText;    // "Daily target: Off"
   int                 trades;
   int                 maxTrades;
   int                 streak;
   int                 maxStreak;
   string              lossText;      // "$0.00 / $60.00"
   double              lossFrac;      // 0..1

   string              footLeft;      // "NY session in 41 min"
   string              footRight;     // "News: Phase 2"
   bool                footRightWarn; // yellow when a news event is near
  };

//--- Integer min / max without double conversion.
int GsImin(const int a, const int b) { return a < b ? a : b; }
int GsImax(const int a, const int b) { return a > b ? a : b; }

//+------------------------------------------------------------------+
//| CCanvas with anti-aliased rounded rectangles and alpha blending. |
//+------------------------------------------------------------------+
class CGsCanvas : public CCanvas
  {
public:
   void              BlendPx(const int x, const int y, const uint argb, const double cov);
   void              FillRR(const int x, const int y, const int w, const int h, const int radius, const uint argb);
  };

//+------------------------------------------------------------------+
//| "Over" compositing of a non-premultiplied ARGB colour.           |
//+------------------------------------------------------------------+
void CGsCanvas::BlendPx(const int x, const int y, const uint argb, const double cov)
  {
   if(x < 0 || y < 0 || x >= m_width || y >= m_height || cov <= 0.0)
      return;
   const double sa = ((argb >> 24) & 0xFF) / 255.0 * MathMin(cov, 1.0);
   if(sa <= 0.0)
      return;
   const int    idx = y * m_width + x;
   const uint   dst = m_pixels[idx];
   const double da  = ((dst >> 24) & 0xFF) / 255.0;
   const double oa  = sa + da * (1.0 - sa);
   if(oa <= 0.0)
      return;
   const double sr = (double)((argb >> 16) & 0xFF);
   const double sg = (double)((argb >> 8) & 0xFF);
   const double sb = (double)(argb & 0xFF);
   const double dr = (double)((dst >> 16) & 0xFF);
   const double dg = (double)((dst >> 8) & 0xFF);
   const double db = (double)(dst & 0xFF);
   const uint r = (uint)MathRound((sr * sa + dr * da * (1.0 - sa)) / oa);
   const uint g = (uint)MathRound((sg * sa + dg * da * (1.0 - sa)) / oa);
   const uint b = (uint)MathRound((sb * sa + db * da * (1.0 - sa)) / oa);
   const uint a = (uint)MathRound(oa * 255.0);
   m_pixels[idx] = (a << 24) | ((r & 0xFF) << 16) | ((g & 0xFF) << 8) | (b & 0xFF);
  }

//+------------------------------------------------------------------+
//| Filled rounded rectangle, 1 px anti-aliased corners.             |
//+------------------------------------------------------------------+
void CGsCanvas::FillRR(const int x, const int y, const int w, const int h, const int radius, const uint argb)
  {
   if(w <= 0 || h <= 0)
      return;
   const int r = GsImax(0, GsImin(radius, GsImin(w, h) / 2));
   const bool opaque = ((argb >> 24) & 0xFF) == 0xFF;
   const int  x0 = GsImax(x, 0);
   const int  x1 = GsImin(x + w, m_width);     // exclusive
   if(x1 <= x0)
      return;

   const int y1 = GsImin(y + h, m_height);
   for(int yy = GsImax(y, 0); yy < y1; yy++)
     {
      const bool topBand = yy < y + r;
      const bool botBand = yy >= y + h - r;
      if(!topBand && !botBand && opaque)
        {
         ArrayFill(m_pixels, yy * m_width + x0, x1 - x0, argb);
         continue;
        }
      const double cy = topBand ? (double)(y + r) : (double)(y + h - r);
      for(int xx = x0; xx < x1; xx++)
        {
         double cov = 1.0;
         const bool leftBand  = xx < x + r;
         const bool rightBand = xx >= x + w - r;
         if((topBand || botBand) && (leftBand || rightBand))
           {
            const double cx = leftBand ? (double)(x + r) : (double)(x + w - r);
            const double dx = (xx + 0.5) - cx;
            const double dy = (yy + 0.5) - cy;
            cov = MathMax(0.0, MathMin(1.0, r + 0.5 - MathSqrt(dx * dx + dy * dy)));
           }
         if(cov >= 1.0 && opaque)
            m_pixels[yy * m_width + xx] = argb;
         else
            BlendPx(xx, yy, argb, cov);
        }
     }
  }

//+------------------------------------------------------------------+
//| Panel                                                            |
//+------------------------------------------------------------------+
class CPanel
  {
private:
   CGsCanvas         m_cv;
   long              m_chart;
   string            m_name;
   ENUM_GS_PANEL_CORNER m_corner;
   int               m_offset;
   double            m_zoom;
   bool              m_fit;
   double            m_dpi;
   double            m_scale;
   bool              m_created;
   uint              m_lastHash;
   string            m_fontUi;
   string            m_fontMono;
   string            m_fontHead;

   // hit rects in base (mock-up) pixels
   int               m_hitN;
   int               m_hitX[GS_MAX_HITS];
   int               m_hitY[GS_MAX_HITS];
   int               m_hitW[GS_MAX_HITS];
   int               m_hitH[GS_MAX_HITS];
   ENUM_GS_PANEL_ACTION m_hitA[GS_MAX_HITS];
   bool              m_buttonsLive;

   int               S(const double v) const { return (int)MathRound(v * m_scale); }
   static uint       Argb(const uint rgb, const uint alpha = 255) { return ((alpha & 0xFF) << 24) | (rgb & 0xFFFFFF); }
   static uint       Fade(const uint argb, const double opacity);
   static string     ResolveFont(const string want, const string fallback);
   static uint       HashString(const string s);
   double            ComputeScale(void) const;
   bool              EnsureCanvas(void);

   void              Box(const int x, const int y, const int w, const int h, const int r, const uint fill, const uint border);
   void              Dot(const int cx, const int cy, const int r, const uint argb);
   void              SetFont(const int kind, const int px, const int weight);
   void              Txt(const int x, const int y, const string s, const int kind, const int px, const int weight,
                         const uint argb, const uint align = TA_LEFT | TA_TOP);
   int               TextW(const string s, const int kind, const int px, const int weight);
   void              AddHit(const int x, const int y, const int w, const int h, const ENUM_GS_PANEL_ACTION a);
   void              Bars(const int right, const int cy, const int filled, const int total, const uint on);
   void              Draw(const GsPanelData &d);
   string            Serialize(const GsPanelData &d) const;

public:
                     CPanel(void);
                    ~CPanel(void) { Destroy(); }
   void              Init(const long chart, const ENUM_GS_PANEL_CORNER corner, const int offset,
                          const double zoom, const bool fitChart);
   void              Update(const GsPanelData &d, const bool force = false);
   void              OnChartChange(void);
   ENUM_GS_PANEL_ACTION HitTest(const string objName, const long x, const double y) const;
   void              Destroy(void);
   string            FontsInfo(void) const { return m_fontUi + " / " + m_fontMono + " / " + m_fontHead; }
   double            Scale(void) const     { return m_scale; }
  };

//+------------------------------------------------------------------+
CPanel::CPanel(void) : m_chart(0), m_name(GS_OBJ_PREFIX + "panel_v2"), m_corner(GS_CORNER_LEFT), m_offset(10),
   m_zoom(1.0), m_fit(true), m_dpi(96.0), m_scale(1.0), m_created(false), m_lastHash(0), m_fontUi("Tahoma"),
   m_fontMono("Courier New"), m_fontHead("Tahoma"), m_hitN(0), m_buttonsLive(true)
  {
  }

//+------------------------------------------------------------------+
uint CPanel::Fade(const uint argb, const double opacity)
  {
   const double a = ((argb >> 24) & 0xFF) * MathMax(0.0, MathMin(1.0, opacity));
   return (((uint)MathRound(a) & 0xFF) << 24) | (argb & 0xFFFFFF);
  }

//+------------------------------------------------------------------+
//| A missing font is silently substituted by the system, so compare |
//| its metrics with a name that surely does not exist.              |
//+------------------------------------------------------------------+
string CPanel::ResolveFont(const string want, const string fallback)
  {
   const string probe = "AaBbGgMmWw0123456789%$";
   uint w1 = 0, h1 = 0, w2 = 0, h2 = 0;
   if(!TextSetFont(want, -200))
      return fallback;
   if(!TextGetSize(probe, w1, h1))
      return fallback;
   if(!TextSetFont("GsNoSuchFont_Zq9x", -200))
      return want;
   if(!TextGetSize(probe, w2, h2))
      return want;
   return (w1 == w2 && h1 == h2) ? fallback : want;
  }

//+------------------------------------------------------------------+
uint CPanel::HashString(const string s)
  {
   uint h = (uint)0x811C9DC5;   // FNV-1a
   const int n = StringLen(s);
   for(int i = 0; i < n; i++)
     {
      h ^= (uint)StringGetCharacter(s, i);
      h *= (uint)16777619;
     }
   return h;
  }

//+------------------------------------------------------------------+
//| DPI scale x zoom. With "fit", shrink (not below 0.75) when the   |
//| chart is shorter than the panel.                                 |
//+------------------------------------------------------------------+
double CPanel::ComputeScale(void) const
  {
   double s = m_dpi / 96.0 * m_zoom;
   if(s <= 0.0)
      s = 1.0;
   if(m_fit)
     {
      const long chartH = ChartGetInteger(m_chart, CHART_HEIGHT_IN_PIXELS, 0);
      if(chartH > 0)
        {
         const double fit = (double)(chartH - 2 * m_offset) / GS_PH;
         if(s > fit)
            s = MathMax(0.75, fit);
        }
     }
   return s;
  }

//+------------------------------------------------------------------+
void CPanel::Init(const long chart, const ENUM_GS_PANEL_CORNER corner, const int offset,
                  const double zoom, const bool fitChart)
  {
   m_chart  = chart;
   m_corner = corner;
   m_offset = GsImax(0, offset);
   m_zoom   = zoom > 0.0 ? zoom : 1.0;
   m_fit    = fitChart;
   const int dpi = TerminalInfoInteger(TERMINAL_SCREEN_DPI);
   m_dpi    = dpi > 0 ? (double)dpi : 96.0;
   m_fontUi   = ResolveFont("Inter", "Tahoma");
   m_fontMono = ResolveFont("JetBrains Mono", "Courier New");
   m_fontHead = ResolveFont("Space Grotesk", "Tahoma");
  }

//+------------------------------------------------------------------+
bool CPanel::EnsureCanvas(void)
  {
   const double s = ComputeScale();
   const int w = (int)MathRound(GS_PW * s);
   const int h = (int)MathRound(GS_PH * s);
   if(!m_created)
     {
      if(!m_cv.CreateBitmapLabel(m_chart, 0, m_name, m_offset, m_offset, w, h, COLOR_FORMAT_ARGB_NORMALIZE))
        {
         Print("GoldScalper panel: cannot create canvas (", GetLastError(), ")");
         return false;
        }
      ObjectSetInteger(m_chart, m_name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(m_chart, m_name, OBJPROP_HIDDEN, true);
      ObjectSetInteger(m_chart, m_name, OBJPROP_BACK, false);
      m_created = true;
      m_scale = s;
      m_lastHash = 0;
     }
   else if(MathAbs(s - m_scale) > 1e-6)
     {
      if(!m_cv.Resize(w, h))
         return false;
      m_scale = s;
      m_lastHash = 0;
     }
   const bool right = m_corner == GS_CORNER_RIGHT;
   ObjectSetInteger(m_chart, m_name, OBJPROP_CORNER, right ? CORNER_RIGHT_UPPER : CORNER_LEFT_UPPER);
   ObjectSetInteger(m_chart, m_name, OBJPROP_ANCHOR, right ? ANCHOR_RIGHT_UPPER : ANCHOR_LEFT_UPPER);
   ObjectSetInteger(m_chart, m_name, OBJPROP_XDISTANCE, m_offset);
   ObjectSetInteger(m_chart, m_name, OBJPROP_YDISTANCE, m_offset);
   return true;
  }

//+------------------------------------------------------------------+
void CPanel::OnChartChange(void)
  {
   if(m_created && MathAbs(ComputeScale() - m_scale) > 1e-6)
      m_lastHash = 0;   // force a redraw at the new size on the next Update()
  }

//+------------------------------------------------------------------+
void CPanel::Box(const int x, const int y, const int w, const int h, const int r, const uint fill, const uint border)
  {
   const int X = S(x);
   const int Y = S(y);
   const int W = S(x + w) - S(x);
   const int H = S(y + h) - S(y);
   const int R = S(r);
   if(((border >> 24) & 0xFF) != 0)
     {
      m_cv.FillRR(X, Y, W, H, R, border);
      m_cv.FillRR(X + 1, Y + 1, W - 2, H - 2, GsImax(0, R - 1), fill);
     }
   else
      m_cv.FillRR(X, Y, W, H, R, fill);
  }

//+------------------------------------------------------------------+
void CPanel::Dot(const int cx, const int cy, const int r, const uint argb)
  {
   const int R = GsImax(1, S(r));
   m_cv.FillRR(S(cx) - R, S(cy) - R, 2 * R, 2 * R, R, argb);
  }

//+------------------------------------------------------------------+
//| kind: 0 = UI (Inter), 1 = numbers (JetBrains Mono), 2 = headings |
//| px is the CSS font-size (em height) of the mock-up. The canvas   |
//| takes tenths of a point, so convert with the screen DPI.         |
//+------------------------------------------------------------------+
void CPanel::SetFont(const int kind, const int px, const int weight)
  {
   const string name = kind == 1 ? m_fontMono : (kind == 2 ? m_fontHead : m_fontUi);
   int size = -(int)MathRound(px * m_scale * 72.0 / m_dpi * 10.0);
   if(size > -60)
      size = -60;   // never below 6 pt
   m_cv.FontSet(name, size, (uint)weight);
  }

void CPanel::Txt(const int x, const int y, const string s, const int kind, const int px, const int weight,
                 const uint argb, const uint align)
  {
   SetFont(kind, px, weight);
   m_cv.TextOut(S(x), S(y), s, argb, align);
  }

int CPanel::TextW(const string s, const int kind, const int px, const int weight)
  {
   SetFont(kind, px, weight);
   return (int)MathCeil(m_cv.TextWidth(s) / m_scale);
  }

//+------------------------------------------------------------------+
void CPanel::AddHit(const int x, const int y, const int w, const int h, const ENUM_GS_PANEL_ACTION a)
  {
   if(m_hitN >= GS_MAX_HITS)
      return;
   m_hitX[m_hitN] = x;
   m_hitY[m_hitN] = y;
   m_hitW[m_hitN] = w;
   m_hitH[m_hitN] = h;
   m_hitA[m_hitN] = a;
   m_hitN++;
  }

//+------------------------------------------------------------------+
//| Row of small bars (18 x 6, gap 5) ending at x = right.           |
//+------------------------------------------------------------------+
void CPanel::Bars(const int right, const int cy, const int filled, const int total, const uint on)
  {
   const int n = GsImin(total, 10);
   if(n <= 0)
      return;
   int bx = right - (n * 18 + (n - 1) * 5);
   for(int i = 0; i < n; i++)
     {
      Box(bx, cy - 3, 18, 6, 3, i < filled ? on : Argb(GS_RGB_EMPTY), 0);
      bx += 23;
     }
  }

//+------------------------------------------------------------------+
string CPanel::Serialize(const GsPanelData &d) const
  {
   string s = d.mode + "|" + (d.debug ? "D" : "") + "|" + d.symLine + "|" + d.balance + "|" + d.pl + "|" + d.risk + "|" +
              IntegerToString((int)d.state) + "|" + d.reason + "|" + IntegerToString(d.score) + "|" +
              DoubleToString(d.riskPct, 2) + "|" + d.slLine + "|" + d.tpLine + "|" + d.buyLot + "|" + d.buySub + "|" +
              d.sellLot + "|" + d.sellSub + "|" + d.note + "|" + d.dayShort + "|" + d.targetText + "|" +
              IntegerToString(d.trades) + "/" + IntegerToString(d.maxTrades) + "|" +
              IntegerToString(d.streak) + "/" + IntegerToString(d.maxStreak) + "|" + d.lossText + "|" +
              d.footLeft + "|" + d.footRight + (d.footRightWarn ? "!" : "") + "|" + DoubleToString(m_scale, 3);
   for(int i = 0; i < 6; i++)
      s += "|" + d.cell[i].label + "=" + d.cell[i].value + ":" + IntegerToString((int)d.cell[i].state) +
           (d.cell[i].highlight ? "h" : "");
   for(int i = 0; i < 3; i++)
      s += "|" + d.chipK[i] + d.chipV[i];
   return s;
  }

//+------------------------------------------------------------------+
void CPanel::Update(const GsPanelData &d, const bool force)
  {
   if(!EnsureCanvas())
      return;
   const uint h = HashString(Serialize(d));
   if(!force && h == m_lastHash)
      return;
   m_lastHash = h;
   Draw(d);
   m_cv.Update(true);
  }

//+------------------------------------------------------------------+
//| Layout follows the mock-up artboard "EA panel v2" (CSS px):      |
//| padding 14, gap 10, cards with 1 px border + 12 px padding.      |
//+------------------------------------------------------------------+
void CPanel::Draw(const GsPanelData &d)
  {
   m_hitN = 0;
   m_cv.Erase(0);

   const int  inner = GS_PW - 2 * GS_PAD;      // 332
   const int  rEdge = GS_PW - GS_PAD - 13;     // right edge of card content
   const uint cText  = Argb(GS_RGB_TEXT);
   const uint cText2 = Argb(GS_RGB_TEXT2);
   const uint cLabel = Argb(GS_RGB_LABEL);
   const uint cCard  = Argb(GS_RGB_CARD);
   const uint cCardB = Argb(GS_RGB_CARD_BRD);
   const uint cDeep  = Argb(GS_RGB_BG);

   uint   accent = Argb(GS_RGB_WARN);
   uint   stBg   = Argb(0x2A2210);
   uint   stBrd  = Argb(0x6B5320);
   string title  = "STANDBY";
   double btnOp  = 0.55;
   if(d.state == GS_PS_CLEARED)
     {
      accent = Argb(GS_RGB_OK);
      stBg = Argb(0x0E2A20);
      stBrd = Argb(0x1F6B4C);
      title = "CLEARED TO TRADE";
      btnOp = 1.0;
     }
   else if(d.state == GS_PS_LOCKED)
     {
      accent = Argb(GS_RGB_FAIL);
      stBg = Argb(0x2A1215);
      stBrd = Argb(0x7F1D1D);
      title = "LOCKED";
      btnOp = 0.25;
     }
   m_buttonsLive = d.state != GS_PS_LOCKED;

   //--- Panel background (square, 1 px border)
   Box(0, 0, GS_PW, GS_PH, 0, cDeep, Argb(GS_RGB_BG_BRD));

   //--- 1. Header (34 high)
   int y = GS_PAD;
   Txt(GS_PAD, y, "GOLD SCALPER", 2, 16, FW_BOLD, Argb(GS_RGB_GOLD));
   Txt(GS_PAD, y + 21, d.symLine, 1, 11, FW_NORMAL, cLabel);
   uint pFg  = Argb(0x9DBDF5);
   uint pBg  = Argb(0x1A2333);
   uint pBrd = Argb(0x2B3A55);
   if(d.mode == "SEMI")
     {
      pFg = Argb(GS_RGB_WARN);
      pBg = Argb(0x2A2210);
      pBrd = Argb(0x6B5320);
     }
   else if(d.mode == "AUTO")
     {
      pFg = Argb(GS_RGB_FAIL);
      pBg = Argb(0x2A1215);
      pBrd = Argb(0x7F1D1D);
     }
   const int pillW = TextW(d.mode, 0, 11, FW_SEMIBOLD) + 22;
   const int pillX = GS_PW - GS_PAD - pillW;
   Box(pillX, y + 5, pillW, 24, 6, pBg, pBrd);
   Txt(pillX + pillW / 2, y + 17, d.mode, 0, 11, FW_SEMIBOLD, pFg, TA_CENTER | TA_VCENTER);
   if(d.debug)
     {
      const int dw = TextW("DEBUG", 0, 10, FW_SEMIBOLD) + 14;
      Box(pillX - dw - 6, y + 7, dw, 20, 6, Argb(0x2A2210), Argb(0x6B5320));
      Txt(pillX - 6 - dw / 2, y + 17, "DEBUG", 0, 10, FW_SEMIBOLD, Argb(GS_RGB_WARN), TA_CENTER | TA_VCENTER);
     }
   y += 34 + GS_GAP;

   //--- 2. Three stats (48 high, gap 6)
   const int statW = (inner - 12) / 3;
   string statK[3] = {"Balance", "Today P/L", "Risk"};
   string statV[3];
   statV[0] = d.balance;
   statV[1] = d.pl;
   statV[2] = d.risk;
   for(int i = 0; i < 3; i++)
     {
      const int sx = GS_PAD + i * (statW + 6);
      Box(sx, y, statW, 48, 8, cCard, cCardB);
      Txt(sx + 11, y + 9, statK[i], 0, 11, FW_NORMAL, cLabel);
      uint vc = cText;
      if(i == 1)
         vc = d.plNegative ? Argb(GS_RGB_FAIL) : Argb(GS_RGB_OK);
      Txt(sx + 11, y + 23, statV[i], 1, 14, FW_SEMIBOLD, vc);
     }
   y += 48 + GS_GAP;

   //--- 3. Status card (224 high)
   const int stH = 224;
   const int cx0 = GS_PAD + 13;
   Box(GS_PAD, y, inner, stH, 10, stBg, stBrd);
   Txt(cx0, y + 13, title, 2, 22, FW_BOLD, accent);
   Txt(cx0, y + 42, d.reason, 0, 12, FW_NORMAL, cText2);
   Txt(rEdge, y + 35, IntegerToString(d.score) + "/" + IntegerToString(d.scoreMax), 1, 18, FW_SEMIBOLD, accent,
       TA_RIGHT | TA_VCENTER);
   const int cellW = (inner - 26 - 6) / 2;
   const int gy = y + 67;
   for(int i = 0; i < 6; i++)
     {
      const int cx = cx0 + (i % 2) * (cellW + 6);
      const int cy = gy + (i / 2) * 50;
      Box(cx, cy, cellW, 44, 7, cDeep, 0);
      uint dc = Argb(GS_RGB_OK);
      uint vc = cText2;
      if(d.cell[i].state == GS_CHECK_FAIL)
        {
         dc = Argb(GS_RGB_FAIL);
         vc = Argb(0xFCA5A5);
        }
      else if(d.cell[i].state == GS_CHECK_WARN)
        {
         dc = Argb(GS_RGB_WARN);
         vc = Argb(0xFDE68A);
        }
      else if(d.cell[i].highlight)
         vc = Argb(0xA7F3D0);
      Dot(cx + 13, cy + 15, 4, dc);
      Txt(cx + 23, cy + 8, d.cell[i].label, 0, 12, FW_SEMIBOLD, cText);
      Txt(cx + 9, cy + 25, d.cell[i].value, 1, 11, FW_NORMAL, vc);
     }
   y += stH + GS_GAP;

   //--- 4. ORDER card
   const bool noteShown = d.note != "";
   const int  orH = noteShown ? 219 : 196;
   Box(GS_PAD, y, inner, orH, 10, cCard, cCardB);
   int oy = y + 13;
   Txt(cx0, oy + 16, "ORDER", 0, 11, FW_SEMIBOLD, cLabel, TA_LEFT | TA_VCENTER);
   // Risk segmented control 0.5% | 1% | 2%
   string segT[3] = {"0.5%", "1%", "2%"};
   double segV[3] = {0.5, 1.0, 2.0};
   ENUM_GS_PANEL_ACTION segA[3] = {GS_PA_RISK_05, GS_PA_RISK_1, GS_PA_RISK_2};
   int segW[3];
   int segTotal = 6 + 2 * 4;
   for(int i = 0; i < 3; i++)
     {
      segW[i] = TextW(segT[i], 0, 12, FW_SEMIBOLD) + 20;
      segTotal += segW[i];
     }
   const int segX = rEdge - segTotal;
   Box(segX, oy, segTotal, 32, 7, cDeep, 0);
   int bx = segX + 3;
   for(int i = 0; i < 3; i++)
     {
      const bool sel = MathAbs(d.riskPct - segV[i]) < 1e-6;
      if(sel)
         Box(bx, oy + 3, segW[i], 26, 5, Argb(GS_RGB_GOLD), 0);
      Txt(bx + segW[i] / 2, oy + 16, segT[i], 0, 12, FW_SEMIBOLD, sel ? Argb(0x1A1206) : cText2, TA_CENTER | TA_VCENTER);
      AddHit(bx, oy + 3, segW[i], 26, segA[i]);
      bx += segW[i] + 4;
     }
   oy += 32 + 10;
   // SL / TP line
   Txt(cx0, oy, "SL ", 0, 12, FW_NORMAL, cText2);
   Txt(cx0 + TextW("SL ", 0, 12, FW_NORMAL), oy, d.slLine, 0, 12, FW_SEMIBOLD, cText);
   const int tpW = TextW(d.tpLine, 0, 12, FW_SEMIBOLD);
   Txt(rEdge, oy, d.tpLine, 0, 12, FW_SEMIBOLD, cText, TA_RIGHT | TA_TOP);
   Txt(rEdge - tpW, oy, "TP ", 0, 12, FW_NORMAL, cText2, TA_RIGHT | TA_TOP);
   oy += 15 + 10;
   // BUY / SELL, 68 high
   const int btnW = (inner - 26 - 8) / 2;
   for(int i = 0; i < 2; i++)
     {
      const bool buy = i == 0;
      const int  x = cx0 + i * (btnW + 8);
      Box(x, oy, btnW, 68, 9, Fade(Argb(buy ? GS_RGB_BUY : GS_RGB_SELL), btnOp), 0);
      Txt(x + btnW / 2, oy + 25, (buy ? "BUY " + d.buyLot : "SELL " + d.sellLot), 0, 16, FW_BOLD,
          Fade(Argb(0xFFFFFF), btnOp), TA_CENTER | TA_VCENTER);
      Txt(x + btnW / 2, oy + 46, buy ? d.buySub : d.sellSub, 1, 11, FW_NORMAL,
          Fade(Argb(buy ? 0xDCE7FD : 0xFEF3C7), btnOp), TA_CENTER | TA_VCENTER);
      AddHit(x, oy, btnW, 68, buy ? GS_PA_BUY : GS_PA_SELL);
     }
   oy += 68 + 10;
   if(noteShown)
     {
      Txt(GS_PW / 2, oy + 6, d.note, 0, 11, FW_NORMAL, Argb(0xFCA5A5), TA_CENTER | TA_VCENTER);
      oy += 13 + 10;
     }
   // Chips (equal width)
   const int chipW = (inner - 26 - 12) / 3;
   for(int i = 0; i < 3; i++)
     {
      const int x = cx0 + i * (chipW + 6);
      Box(x, oy, chipW, 25, 6, cDeep, 0);
      const string k = d.chipK[i] + " ";
      const int kw = TextW(k, 0, 11, FW_NORMAL);
      const int vw = TextW(d.chipV[i], 0, 11, FW_BOLD);
      const int sx = x + (chipW - kw - vw) / 2;
      Txt(sx, oy + 12, k, 0, 11, FW_NORMAL, cText2, TA_LEFT | TA_VCENTER);
      Txt(sx + kw, oy + 12, d.chipV[i], 0, 11, FW_BOLD, cText, TA_LEFT | TA_VCENTER);
     }
   y += orH + GS_GAP;

   //--- 5. SESSION card (125 high)
   Box(GS_PAD, y, inner, 125, 10, cCard, cCardB);
   int sy = y + 13;
   Txt(cx0, sy, "SESSION " + ShortToString(0xB7) + " " + d.dayShort, 0, 11, FW_SEMIBOLD, cLabel);
   Txt(rEdge, sy, d.targetText, 0, 11, FW_NORMAL, cLabel, TA_RIGHT | TA_TOP);
   sy += 13 + 10;
   // Trades
   const string tTxt = IntegerToString(d.trades) + "/" + IntegerToString(d.maxTrades);
   Txt(cx0, sy + 7, "Trades", 0, 12, FW_NORMAL, cText, TA_LEFT | TA_VCENTER);
   Txt(rEdge, sy + 7, tTxt, 1, 12, FW_NORMAL, cText2, TA_RIGHT | TA_VCENTER);
   Bars(rEdge - TextW(tTxt, 1, 12, FW_NORMAL) - 4, sy + 7, d.trades, d.maxTrades,
        d.state == GS_PS_LOCKED ? Argb(GS_RGB_FAIL) : Argb(GS_RGB_OK));
   sy += 15 + 10;
   // Loss streak
   const bool   hit  = d.maxStreak > 0 && d.streak >= d.maxStreak;
   const string lTxt = IntegerToString(d.streak) + "/" + (d.maxStreak > 0 ? IntegerToString(d.maxStreak) : "Off");
   Txt(cx0, sy + 7, "Loss streak", 0, 12, FW_NORMAL, cText, TA_LEFT | TA_VCENTER);
   Txt(rEdge, sy + 7, lTxt, 1, 12, FW_NORMAL, hit ? Argb(0xFCA5A5) : cText2, TA_RIGHT | TA_VCENTER);
   Bars(rEdge - TextW(lTxt, 1, 12, FW_NORMAL) - 4, sy + 7, d.streak, d.maxStreak, Argb(GS_RGB_FAIL));
   sy += 15 + 10;
   // Daily loss limit + bar
   Txt(cx0, sy, "Daily loss limit", 0, 12, FW_NORMAL, cText);
   Txt(rEdge, sy, d.lossText, 1, 12, FW_NORMAL, cText2, TA_RIGHT | TA_TOP);
   const int barW = inner - 26;
   Box(cx0, sy + 20, barW, 6, 3, Argb(GS_RGB_EMPTY), 0);
   const int fillW = (int)MathRound(barW * MathMax(0.0, MathMin(1.0, d.lossFrac)));
   if(fillW > 0)
      Box(cx0, sy + 20, GsImax(fillW, 6), 6, 3, Argb(GS_RGB_FAIL), 0);

   //--- 6. Footer card, pinned to the bottom (31 high)
   const int fy = GS_PH - GS_PAD - 31;
   Box(GS_PAD, fy, inner, 31, 8, cCard, cCardB);
   Txt(GS_PAD + 11, fy + 15, d.footLeft, 0, 11, FW_NORMAL, Argb(0x9DBDF5), TA_LEFT | TA_VCENTER);
   Txt(GS_PW - GS_PAD - 11, fy + 15, d.footRight, 0, 11, FW_NORMAL,
       d.footRightWarn ? Argb(0xFCD34D) : cText2, TA_RIGHT | TA_VCENTER);
  }

//+------------------------------------------------------------------+
//| x, y: click position in chart pixels (CHARTEVENT_OBJECT_CLICK).  |
//| BUY / SELL are ignored while the panel shows LOCKED.             |
//+------------------------------------------------------------------+
ENUM_GS_PANEL_ACTION CPanel::HitTest(const string objName, const long x, const double y) const
  {
   if(!m_created || objName != m_name || m_scale <= 0.0)
      return GS_PA_NONE;
   const int w = m_cv.Width();
   int left = m_offset;
   if(m_corner == GS_CORNER_RIGHT)
      left = (int)ChartGetInteger(m_chart, CHART_WIDTH_IN_PIXELS) - m_offset - w;
   const double px = ((double)x - left) / m_scale;
   const double py = (y - m_offset) / m_scale;
   for(int i = 0; i < m_hitN; i++)
     {
      if(px >= m_hitX[i] && px < m_hitX[i] + m_hitW[i] && py >= m_hitY[i] && py < m_hitY[i] + m_hitH[i])
        {
         if((m_hitA[i] == GS_PA_BUY || m_hitA[i] == GS_PA_SELL) && !m_buttonsLive)
            return GS_PA_NONE;
         return m_hitA[i];
        }
     }
   return GS_PA_NONE;
  }

//+------------------------------------------------------------------+
void CPanel::Destroy(void)
  {
   if(!m_created)
      return;
   m_cv.Destroy();
   ObjectDelete(m_chart, m_name);
   m_created = false;
   ChartRedraw(m_chart);
  }

#endif // GS_PANEL_MQH
