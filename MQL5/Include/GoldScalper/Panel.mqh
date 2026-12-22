//+------------------------------------------------------------------+
//| Panel.mqh — EA panel v4: compact card + order drawer (CCanvas)  |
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
#include <GoldScalper/LogoData.mqh>

//--- Base layout in CSS pixels of the mock-up (artboard "EA panel v4").
#define GS_CARD_W    296   // main card
#define GS_TAB_W     24    // drawer tab on the card's right edge
#define GS_DRAWER_W  264   // order drawer
#define GS_DRAWER_GAP 8
#define GS_PH        320   // card height (canvas height)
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
   GS_PA_RISK_2  = 5,
   GS_PA_TOGGLE  = 6,   // drawer tab: open / close the order panel
   GS_PA_SETUP   = 7    // SEMI: take the pending setup signal
  };

struct GsPanelCell
  {
   string            label;          // "Kill zone"
   string            value;          // short: "NY", "26/35", "0.0%"
   ENUM_GS_CHECK     state;
   bool              highlight;      // OK value shown in light green (active kill zone)
  };

struct GsPanelData
  {
   //--- card
   string              mode;          // "ALERT ONLY"
   bool                debug;         // DebugForceState active
   string              symLine;       // "XAUUSD.m · M5 · 15:40"
   ENUM_GS_PANEL_STATE state;
   string              reason;
   int                 score;
   int                 scoreMax;
   GsPanelCell         cell[6];
   string              balance;       // "$2,031"
   string              pl;            // "+$30.54"
   bool                plNegative;
   string              risk;          // "$20.31"
   int                 trades;
   int                 maxTrades;
   int                 streak;
   int                 maxStreak;
   string              lossText;      // "$0/60"
   double              lossFrac;      // 0..1
   string              footLeft;      // "NY session in 41 min"
   string              footRight;     // "News: Phase 2"
   bool                footRightWarn; // yellow when a news event is near
   //--- order drawer
   double              riskPct;       // current effective risk %
   string              slLine;        // "Swing · ATR×1.5"
   string              tpLine;        // "RR 2.0"
   string              manageLine;    // "BE 1R · Partial 1R · Trail"
   string              buyLot;        // "0.03" or "-"
   string              buySub;        // "SL 5.58 · $16.74"
   string              sellLot;
   string              sellSub;
   string              note;          // line under the buttons
   bool                noteWarn;      // red (not CLEARED) or grey
   //--- SEMI: pending setup signal (button under BUY / SELL)
   bool                setupLive;
   string              setupTitle;    // "TAKE SETUP A · BUY 0.03"
   string              setupSub;      // "SL 4312.50 · TP 4330.10 · 8 min"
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
   bool              m_open;          // order drawer shown
   int               m_baseW;         // canvas width (base px) of the last layout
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
   int               BaseWidth(void) const;
   double            ComputeScale(void) const;
   bool              EnsureCanvas(void);

   void              Box(const int x, const int y, const int w, const int h, const int r, const uint fill, const uint border);
   void              Dot(const int cx, const int cy, const int r, const uint argb);
   void              DrawLogo(const int x, const int y, const int size);
   void              SetFont(const int kind, const int px, const int weight);
   void              Txt(const int x, const int y, const string s, const int kind, const int px, const int weight,
                         const uint argb, const uint align = TA_LEFT | TA_TOP);
   int               TextW(const string s, const int kind, const int px, const int weight);
   string            FitText(const string s, const int maxW, const int kind, const int px, const int weight);
   void              AddHit(const int x, const int y, const int w, const int h, const ENUM_GS_PANEL_ACTION a);
   void              Meter(const int x, const int y, const int w, const string label, const string value,
                           const double frac, const uint barClr, const uint valClr);
   void              DrawCard(const GsPanelData &d);
   void              DrawDrawer(const GsPanelData &d, const int x0);
   void              Draw(const GsPanelData &d);
   string            Serialize(const GsPanelData &d) const;

public:
                     CPanel(void);
                    ~CPanel(void) { Destroy(); }
   void              Init(const long chart, const ENUM_GS_PANEL_CORNER corner, const int offset,
                          const double zoom, const bool fitChart, const bool startOpen);
   void              Update(const GsPanelData &d, const bool force = false);
   void              OnChartChange(void);
   ENUM_GS_PANEL_ACTION HitTest(const string objName, const long x, const double y) const;
   void              Toggle(void)          { m_open = !m_open; m_lastHash = 0; }
   void              Open(void)            { if(!m_open) { m_open = true; m_lastHash = 0; } }
   bool              IsOpen(void) const    { return m_open; }
   void              Destroy(void);
   string            FontsInfo(void) const { return m_fontUi + " / " + m_fontMono + " / " + m_fontHead; }
  };

//+------------------------------------------------------------------+
CPanel::CPanel(void) : m_chart(0), m_name(GS_OBJ_PREFIX + "panel_v2"), m_corner(GS_CORNER_LEFT), m_offset(10),
   m_zoom(1.0), m_fit(true), m_dpi(96.0), m_scale(1.0), m_created(false), m_open(false), m_baseW(0), m_lastHash(0),
   m_fontUi("Tahoma"), m_fontMono("Courier New"), m_fontHead("Tahoma"), m_hitN(0), m_buttonsLive(true)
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
//| Card + tab, plus the drawer when it is open.                     |
//+------------------------------------------------------------------+
int CPanel::BaseWidth(void) const
  {
   return GS_CARD_W + GS_TAB_W + (m_open ? GS_DRAWER_GAP + GS_DRAWER_W : 0);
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
                  const double zoom, const bool fitChart, const bool startOpen)
  {
   m_chart  = chart;
   m_corner = corner;
   m_offset = GsImax(0, offset);
   m_zoom   = zoom > 0.0 ? zoom : 1.0;
   m_fit    = fitChart;
   m_open   = startOpen;
   const int dpi = TerminalInfoInteger(TERMINAL_SCREEN_DPI);
   m_dpi    = dpi > 0 ? (double)dpi : 96.0;
   m_fontUi   = ResolveFont("Inter", "Tahoma");
   m_fontMono = ResolveFont("JetBrains Mono", "Courier New");
   m_fontHead = ResolveFont("Space Grotesk", "Tahoma");
  }

//+------------------------------------------------------------------+
bool CPanel::EnsureCanvas(void)
  {
   const double s  = ComputeScale();
   const int    bw = BaseWidth();
   const int    w  = (int)MathRound(bw * s);
   const int    h  = (int)MathRound(GS_PH * s);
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
      m_baseW = bw;
      m_lastHash = 0;
     }
   else if(MathAbs(s - m_scale) > 1e-6 || bw != m_baseW)
     {
      if(!m_cv.Resize(w, h))
         return false;
      m_scale = s;
      m_baseW = bw;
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
//| Logo (LogoData.mqh, 64 x 64) scaled to size x size base px with  |
//| an area average in premultiplied alpha, then blended.            |
//+------------------------------------------------------------------+
void CPanel::DrawLogo(const int x, const int y, const int size)
  {
   const int n  = GsImax(1, S(size));
   const int X0 = S(x);
   const int Y0 = S(y);
   for(int ty = 0; ty < n; ty++)
     {
      const int sy0 = ty * GS_LOGO_SIZE / n;
      const int sy1 = GsImax(sy0 + 1, (ty + 1) * GS_LOGO_SIZE / n);
      for(int tx = 0; tx < n; tx++)
        {
         const int sx0 = tx * GS_LOGO_SIZE / n;
         const int sx1 = GsImax(sx0 + 1, (tx + 1) * GS_LOGO_SIZE / n);
         double a = 0.0, r = 0.0, g = 0.0, b = 0.0;
         int cnt = 0;
         for(int sy = sy0; sy < sy1 && sy < GS_LOGO_SIZE; sy++)
            for(int sx = sx0; sx < sx1 && sx < GS_LOGO_SIZE; sx++)
              {
               const uint   p  = GS_LOGO_PIXELS[sy * GS_LOGO_SIZE + sx];
               const double pa = ((p >> 24) & 0xFF) / 255.0;
               a += pa;
               r += ((p >> 16) & 0xFF) * pa;
               g += ((p >> 8) & 0xFF) * pa;
               b += (p & 0xFF) * pa;
               cnt++;
              }
         if(cnt == 0 || a <= 0.0)
            continue;
         const uint R = (uint)MathRound(r / a);
         const uint G = (uint)MathRound(g / a);
         const uint B = (uint)MathRound(b / a);
         m_cv.BlendPx(X0 + tx, Y0 + ty, 0xFF000000 | ((R & 0xFF) << 16) | ((G & 0xFF) << 8) | (B & 0xFF), a / cnt);
        }
     }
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
//| Cut `s` (with an ellipsis) until it fits maxW base px.           |
//+------------------------------------------------------------------+
string CPanel::FitText(const string s, const int maxW, const int kind, const int px, const int weight)
  {
   if(TextW(s, kind, px, weight) <= maxW)
      return s;
   const string ell = ShortToString(0x2026);
   for(int n = StringLen(s) - 1; n > 0; n--)
     {
      string t = StringSubstr(s, 0, n);
      StringTrimRight(t);
      t += ell;
      if(TextW(t, kind, px, weight) <= maxW)
         return t;
     }
   return "";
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
//| Label + value on one line, thin 4 px bar under it (22 high).     |
//+------------------------------------------------------------------+
void CPanel::Meter(const int x, const int y, const int w, const string label, const string value,
                   const double frac, const uint barClr, const uint valClr)
  {
   Txt(x, y, label, 0, 11, FW_NORMAL, Argb(GS_RGB_LABEL));
   Txt(x + w, y, value, 1, 11, FW_NORMAL, valClr, TA_RIGHT | TA_TOP);
   Box(x, y + 18, w, 4, 2, Argb(GS_RGB_EMPTY), 0);
   const int fw = (int)MathRound(w * MathMax(0.0, MathMin(1.0, frac)));
   if(fw > 0)
      Box(x, y + 18, GsImax(fw, 4), 4, 2, barClr, 0);
  }

//+------------------------------------------------------------------+
string CPanel::Serialize(const GsPanelData &d) const
  {
   string s = d.mode + "|" + (d.debug ? "D" : "") + "|" + d.symLine + "|" + IntegerToString((int)d.state) + "|" +
              d.reason + "|" + IntegerToString(d.score) + "|" + d.balance + "|" + d.pl + "|" + d.risk + "|" +
              IntegerToString(d.trades) + "/" + IntegerToString(d.maxTrades) + "|" +
              IntegerToString(d.streak) + "/" + IntegerToString(d.maxStreak) + "|" + d.lossText + "|" +
              DoubleToString(d.lossFrac, 3) + "|" + d.footLeft + "|" + d.footRight + (d.footRightWarn ? "!" : "") + "|" +
              (m_open ? "open|" + DoubleToString(d.riskPct, 2) + "|" + d.slLine + "|" + d.tpLine + "|" + d.manageLine + "|" +
               d.buyLot + "|" + d.buySub + "|" + d.sellLot + "|" + d.sellSub + "|" + d.note + (d.noteWarn ? "!" : "") +
               (d.setupLive ? "|S|" + d.setupTitle + "|" + d.setupSub : "")
               : "closed") + "|" + DoubleToString(m_scale, 3);
   for(int i = 0; i < 6; i++)
      s += "|" + d.cell[i].label + "=" + d.cell[i].value + ":" + IntegerToString((int)d.cell[i].state) +
           (d.cell[i].highlight ? "h" : "");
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
//| Layout follows the mock-up artboard "EA panel v4" (CSS px).      |
//+------------------------------------------------------------------+
void CPanel::Draw(const GsPanelData &d)
  {
   m_hitN = 0;
   m_buttonsLive = d.state != GS_PS_LOCKED;
   m_cv.Erase(0);

   //--- Drawer tab (drawn first; the card covers its left part)
   const int tabY = (GS_PH - 64) / 2;
   const uint tabBg = m_open ? Argb(GS_RGB_GOLD) : Argb(GS_RGB_CARD);
   Box(GS_CARD_W - 12, tabY, GS_TAB_W + 12, 64, 8, tabBg, m_open ? (uint)0 : Argb(GS_RGB_BG_BRD));
   Txt(GS_CARD_W + GS_TAB_W / 2, tabY + 31, ShortToString((ushort)(m_open ? 0x2039 : 0x203A)), 0, 20, FW_BOLD,
       m_open ? Argb(0x1A1206) : Argb(GS_RGB_GOLD), TA_CENTER | TA_VCENTER);
   AddHit(GS_CARD_W, tabY, GS_TAB_W, 64, GS_PA_TOGGLE);

   DrawCard(d);
   if(m_open)
      DrawDrawer(d, GS_CARD_W + GS_TAB_W + GS_DRAWER_GAP);
  }

//+------------------------------------------------------------------+
//| Main card: 296 x 320.                                            |
//+------------------------------------------------------------------+
void CPanel::DrawCard(const GsPanelData &d)
  {
   const uint cText  = Argb(GS_RGB_TEXT);
   const uint cText2 = Argb(GS_RGB_TEXT2);
   const uint cLabel = Argb(GS_RGB_LABEL);
   const int  x0 = 15;
   const int  xR = GS_CARD_W - 15;
   const int  cw = xR - x0;                      // 266

   uint   accent = Argb(GS_RGB_WARN);
   uint   stBg   = Argb(0x211B0D);
   uint   stBrd  = Argb(0x4A3B18);
   string title  = "STANDBY";
   if(d.state == GS_PS_CLEARED)
     {
      accent = Argb(GS_RGB_OK);
      stBg = Argb(0x0C2219);
      stBrd = Argb(0x1A5A40);
      title = "CLEARED TO TRADE";
     }
   else if(d.state == GS_PS_LOCKED)
     {
      accent = Argb(GS_RGB_FAIL);
      stBg = Argb(0x231013);
      stBrd = Argb(0x5E1A1F);
      title = "LOCKED";
     }

   Box(0, 0, GS_CARD_W, GS_PH, 12, Argb(GS_RGB_BG), Argb(GS_RGB_BG_BRD));

   //--- Header: logo + name
   DrawLogo(x0 - 2, 14, 32);
   Txt(x0 + 38, 15, "GOLD SCALPER", 2, 13, FW_BOLD, Argb(GS_RGB_GOLD));
   Txt(x0 + 38, 33, d.symLine, 1, 11, FW_NORMAL, cLabel);
   uint pFg = Argb(0x9DBDF5);
   uint pBg = Argb(0x1A2333);
   if(d.mode == "SEMI")
     {
      pFg = Argb(GS_RGB_WARN);
      pBg = Argb(0x2A2210);
     }
   else if(d.mode == "AUTO")
     {
      pFg = Argb(GS_RGB_FAIL);
      pBg = Argb(0x2A1215);
     }
   const int pillW = TextW(d.mode, 0, 10, FW_SEMIBOLD) + 16;
   Box(xR - pillW, 15, pillW, 18, 5, pBg, 0);
   Txt(xR - pillW / 2, 24, d.mode, 0, 10, FW_SEMIBOLD, pFg, TA_CENTER | TA_VCENTER);
   if(d.debug)
     {
      const int dw = TextW("DEBUG", 0, 10, FW_SEMIBOLD) + 12;
      Box(xR - dw, 37, dw, 16, 5, Argb(0x2A2210), 0);
      Txt(xR - dw / 2, 45, "DEBUG", 0, 10, FW_SEMIBOLD, Argb(GS_RGB_WARN), TA_CENTER | TA_VCENTER);
     }

   //--- Status block (59 high)
   int y = 58;
   Box(x0, y, cw, 59, 9, stBg, stBrd);
   Dot(x0 + 16, y + 20, 4, accent);
   Txt(x0 + 28, y + 20, title, 2, 16, FW_BOLD, accent, TA_LEFT | TA_VCENTER);
   Txt(xR - 12, y + 20, IntegerToString(d.score) + "/" + IntegerToString(d.scoreMax), 1, 13, FW_SEMIBOLD, accent,
       TA_RIGHT | TA_VCENTER);
   Txt(x0 + 28, y + 33, d.reason, 0, 12, FW_NORMAL, cText2);

   //--- Checks: 2 columns x 3 rows (15 high, gap 7)
   y = 129;
   const int colW = (cw - 16) / 2;
   for(int i = 0; i < 6; i++)
     {
      const int cx = x0 + (i % 2) * (colW + 16);
      const int cy = y + (i / 2) * 22 + 7;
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
      Dot(cx + 3, cy, 3, dc);
      Txt(cx + 12, cy, d.cell[i].label, 0, 12, FW_NORMAL, cLabel, TA_LEFT | TA_VCENTER);
      Txt(cx + colW, cy, d.cell[i].value, 1, 11, FW_NORMAL, vc, TA_RIGHT | TA_VCENTER);
     }

   //--- Divider
   Box(x0, 200, cw, 1, 0, Argb(0x1C232E), 0);

   //--- Balance / Today / Risk
   y = 213;
   const int sW = (cw - 16) / 3;
   string sk[3] = {"Balance", "Today", "Risk"};
   string sv[3];
   sv[0] = d.balance;
   sv[1] = d.pl;
   sv[2] = d.risk;
   for(int i = 0; i < 3; i++)
     {
      const int sx = x0 + i * (sW + 8);
      Txt(sx, y, sk[i], 0, 11, FW_NORMAL, cLabel);
      uint vc = cText;
      if(i == 1)
         vc = d.plNegative ? Argb(GS_RGB_FAIL) : Argb(GS_RGB_OK);
      Txt(sx, y + 15, sv[i], 1, 13, FW_SEMIBOLD, vc);
     }

   //--- Meters: Trades / Streak / Loss
   y = 257;
   const bool locked = d.state == GS_PS_LOCKED;
   const bool streakHit = d.maxStreak > 0 && d.streak >= d.maxStreak;
   Meter(x0, y, sW, "Trades", IntegerToString(d.trades) + "/" + IntegerToString(d.maxTrades),
         d.maxTrades > 0 ? (double)d.trades / d.maxTrades : 0.0, locked ? Argb(GS_RGB_FAIL) : Argb(GS_RGB_GOLD), cText2);
   Meter(x0 + sW + 8, y, sW, "Streak",
         IntegerToString(d.streak) + "/" + (d.maxStreak > 0 ? IntegerToString(d.maxStreak) : "Off"),
         d.maxStreak > 0 ? (double)d.streak / d.maxStreak : 0.0, Argb(GS_RGB_FAIL), streakHit ? Argb(0xFCA5A5) : cText2);
   Meter(x0 + 2 * (sW + 8), y, sW, "Loss", d.lossText, d.lossFrac, Argb(GS_RGB_FAIL),
         d.lossFrac >= 1.0 ? Argb(0xFCA5A5) : cText2);

   //--- Footer: the right text (news) is cut to the room the left one leaves.
   Txt(x0, 291, d.footLeft, 0, 11, FW_NORMAL, Argb(0x9DBDF5));
   const int room = cw - TextW(d.footLeft, 0, 11, FW_NORMAL) - 12;
   Txt(xR, 291, FitText(d.footRight, room, 0, 11, FW_NORMAL), 0, 11, FW_NORMAL,
       d.footRightWarn ? Argb(0xFCD34D) : cLabel, TA_RIGHT | TA_TOP);
  }

//+------------------------------------------------------------------+
//| Order drawer: 264 x 218 (280 with a SEMI setup), right of tab.   |
//+------------------------------------------------------------------+
void CPanel::DrawDrawer(const GsPanelData &d, const int x0)
  {
   const uint cText  = Argb(GS_RGB_TEXT);
   const uint cText2 = Argb(GS_RGB_TEXT2);
   const uint cLabel = Argb(GS_RGB_LABEL);
   const int  cx = x0 + 15;
   const int  cR = x0 + GS_DRAWER_W - 15;
   const int  cw = cR - cx;                      // 234
   const double op = d.state == GS_PS_CLEARED ? 1.0 : (d.state == GS_PS_LOCKED ? 0.25 : 0.55);

   Box(x0, 0, GS_DRAWER_W, d.setupLive ? 280 : 218, 12, Argb(GS_RGB_BG), Argb(GS_RGB_BG_BRD));

   //--- Header: NEW ORDER + risk pills
   Txt(cx, 27, "NEW ORDER", 0, 12, FW_SEMIBOLD, cLabel, TA_LEFT | TA_VCENTER);
   string segT[3] = {"0.5%", "1%", "2%"};
   double segV[3] = {0.5, 1.0, 2.0};
   ENUM_GS_PANEL_ACTION segA[3] = {GS_PA_RISK_05, GS_PA_RISK_1, GS_PA_RISK_2};
   int segW[3];
   int total = 2 + 2 * 2 + 2;
   for(int i = 0; i < 3; i++)
     {
      segW[i] = TextW(segT[i], 0, 12, FW_SEMIBOLD) + 18;
      total += segW[i];
     }
   int bx = cR - total;
   Box(bx, 13, total, 28, 6, Argb(GS_RGB_CARD), 0);
   bx += 2;
   for(int i = 0; i < 3; i++)
     {
      const bool sel = MathAbs(d.riskPct - segV[i]) < 1e-6;
      if(sel)
         Box(bx, 15, segW[i], 24, 4, Argb(GS_RGB_GOLD), 0);
      Txt(bx + segW[i] / 2, 27, segT[i], 0, 12, FW_SEMIBOLD, sel ? Argb(0x1A1206) : cText2, TA_CENTER | TA_VCENTER);
      AddHit(bx, 15, segW[i], 24, segA[i]);
      bx += segW[i] + 2;
     }

   //--- Stop loss / Take profit / Manage
   string rk[3] = {"Stop loss", "Take profit", "Manage"};
   string rv[3];
   rv[0] = d.slLine;
   rv[1] = d.tpLine;
   rv[2] = d.manageLine;
   for(int i = 0; i < 3; i++)
     {
      const int ry = 51 + i * 20;
      Txt(cx, ry, rk[i], 0, 12, FW_NORMAL, cLabel);
      Txt(cR, ry, rv[i], 0, 12, FW_SEMIBOLD, cText, TA_RIGHT | TA_TOP);
     }

   //--- BUY / SELL (60 high)
   const int by = 118;
   const int bw = (cw - 8) / 2;
   for(int i = 0; i < 2; i++)
     {
      const bool buy = i == 0;
      const int  x = cx + i * (bw + 8);
      Box(x, by, bw, 60, 9, Fade(Argb(buy ? GS_RGB_BUY : GS_RGB_SELL), op), 0);
      Txt(x + bw / 2, by + 24, (buy ? "BUY " + d.buyLot : "SELL " + d.sellLot), 0, 15, FW_BOLD,
          Fade(Argb(0xFFFFFF), op), TA_CENTER | TA_VCENTER);
      Txt(x + bw / 2, by + 43, buy ? d.buySub : d.sellSub, 1, 10, FW_NORMAL,
          Fade(Argb(buy ? 0xDCE7FD : 0xFEF3C7), op), TA_CENTER | TA_VCENTER);
      AddHit(x, by, bw, 60, buy ? GS_PA_BUY : GS_PA_SELL);
     }

   //--- Note
   if(d.note != "")
      Txt((cx + cR) / 2, 196, d.note, 0, 11, FW_NORMAL, d.noteWarn ? Argb(0xFCA5A5) : cLabel, TA_CENTER | TA_VCENTER);

   //--- SEMI: take the pending setup (gold, full width)
   if(d.setupLive)
     {
      const int sy = 212;
      Box(cx, sy, cw, 54, 9, Fade(Argb(GS_RGB_GOLD), op), 0);
      Txt(cx + cw / 2, sy + 20, FitText(d.setupTitle, cw - 12, 0, 14, FW_BOLD), 0, 14, FW_BOLD,
          Fade(Argb(0x1A1206), op), TA_CENTER | TA_VCENTER);
      Txt(cx + cw / 2, sy + 38, FitText(d.setupSub, cw - 12, 1, 10, FW_NORMAL), 1, 10, FW_NORMAL,
          Fade(Argb(0x3A2A08), op), TA_CENTER | TA_VCENTER);
      AddHit(cx, sy, cw, 54, GS_PA_SETUP);
     }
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
         if((m_hitA[i] == GS_PA_BUY || m_hitA[i] == GS_PA_SELL || m_hitA[i] == GS_PA_SETUP) && !m_buttonsLive)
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
