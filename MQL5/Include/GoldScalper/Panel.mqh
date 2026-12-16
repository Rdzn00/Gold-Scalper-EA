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

//--- Base layout (design pixels at 96 DPI, zoom 1.0).
#define GS_PW        360
#define GS_PH        880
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
  };

struct GsPanelData
  {
   string              mode;          // "ALERT ONLY"
   bool                debug;         // DebugForceState active
   string              symLine;       // "XAUUSD.m · M5 · server 07:15"
   string              balance;       // "$2,005.18"
   string              pl;            // "+$5.18"
   bool                plNegative;
   string              risk;          // "$20.05"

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
   string              note;          // shown under the buttons when not CLEARED
   string              chip[3];

   string              dayName;       // "WEDNESDAY"
   int                 trades;
   int                 maxTrades;
   int                 streak;
   int                 maxStreak;
   string              lossText;      // "$0.00 / $60.15"
   double              lossFrac;      // 0..1
   string              targetText;    // "Off" or "$12.00 / $50.00"
   double              targetFrac;    // <0 = no bar

   string              footLeftLabel; // "Kill zone"
   string              footLeft;      // "London active · ends 18:00"
   string              footRightLabel;// "News"
   string              footRight;     // "Phase 2"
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
   double            m_scale;
   bool              m_created;
   uint              m_lastHash;
   string            m_fontUi;
   string            m_fontMono;
   string            m_fontHead;

   // hit rects in base (design) pixels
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
   void              SetFont(const int kind, const int px, const bool bold);
   void              Txt(const int x, const int y, const string s, const int kind, const int px, const bool bold,
                         const uint argb, const uint align = TA_LEFT | TA_TOP);
   int               TextW(const string s, const int kind, const int px, const bool bold);
   void              AddHit(const int x, const int y, const int w, const int h, const ENUM_GS_PANEL_ACTION a);
   void              SegBar(const int x, const int y, const int w, const int h, const int filled, const int total, const uint on);
   void              ProgBar(const int x, const int y, const int w, const int h, const double frac, const uint on);
   void              Draw(const GsPanelData &d);
   string            Serialize(const GsPanelData &d) const;

public:
                     CPanel(void);
                    ~CPanel(void) { Destroy(); }
   void              Init(const long chart, const ENUM_GS_PANEL_CORNER corner, const int offset, const double zoom);
   void              Update(const GsPanelData &d, const bool force = false);
   void              OnChartChange(void);
   ENUM_GS_PANEL_ACTION HitTest(const string objName, const long x, const double y) const;
   void              Destroy(void);
   string            FontsInfo(void) const { return m_fontUi + " / " + m_fontMono + " / " + m_fontHead; }
  };

//+------------------------------------------------------------------+
CPanel::CPanel(void) : m_chart(0), m_name(GS_OBJ_PREFIX + "panel_v2"), m_corner(GS_CORNER_LEFT), m_offset(10),
   m_zoom(1.0), m_scale(1.0), m_created(false), m_lastHash(0), m_fontUi("Tahoma"), m_fontMono("Courier New"),
   m_fontHead("Tahoma"), m_hitN(0), m_buttonsLive(true)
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
//| DPI scale x zoom; shrink (down to 0.6) if the chart is too short.|
//+------------------------------------------------------------------+
double CPanel::ComputeScale(void) const
  {
   double s = TerminalInfoInteger(TERMINAL_SCREEN_DPI) / 96.0 * m_zoom;
   if(s <= 0.0)
      s = 1.0;
   const long chartH = ChartGetInteger(m_chart, CHART_HEIGHT_IN_PIXELS, 0);
   if(chartH > 0)
     {
      const double fit = (double)(chartH - 2 * m_offset) / GS_PH;
      if(s > fit)
         s = MathMax(0.6, fit);
     }
   return s;
  }

//+------------------------------------------------------------------+
void CPanel::Init(const long chart, const ENUM_GS_PANEL_CORNER corner, const int offset, const double zoom)
  {
   m_chart  = chart;
   m_corner = corner;
   m_offset = GsImax(0, offset);
   m_zoom   = zoom > 0.0 ? zoom : 1.0;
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
//+------------------------------------------------------------------+
void CPanel::SetFont(const int kind, const int px, const bool bold)
  {
   const string name = kind == 1 ? m_fontMono : (kind == 2 ? m_fontHead : m_fontUi);
   m_cv.FontSet(name, GsImax(6, S(px)), (uint)(bold ? FW_BOLD : FW_NORMAL));
  }

void CPanel::Txt(const int x, const int y, const string s, const int kind, const int px, const bool bold,
                 const uint argb, const uint align)
  {
   SetFont(kind, px, bold);
   m_cv.TextOut(S(x), S(y), s, argb, align);
  }

int CPanel::TextW(const string s, const int kind, const int px, const bool bold)
  {
   SetFont(kind, px, bold);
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
void CPanel::SegBar(const int x, const int y, const int w, const int h, const int filled, const int total, const uint on)
  {
   if(total <= 0 || total > 12)
     {
      ProgBar(x, y, w, h, total > 0 ? (double)filled / total : 0.0, on);
      return;
     }
   const int gap = 4;
   const int segW = (w - gap * (total - 1)) / total;
   for(int i = 0; i < total; i++)
      Box(x + i * (segW + gap), y, segW, h, h / 2, i < filled ? on : Argb(GS_RGB_EMPTY), 0);
  }

void CPanel::ProgBar(const int x, const int y, const int w, const int h, const double frac, const uint on)
  {
   Box(x, y, w, h, h / 2, Argb(GS_RGB_EMPTY), 0);
   const double f = MathMax(0.0, MathMin(1.0, frac));
   const int fw = (int)MathRound(w * f);
   if(fw > 0)
      Box(x, y, GsImax(fw, h), h, h / 2, on, 0);
  }

//+------------------------------------------------------------------+
string CPanel::Serialize(const GsPanelData &d) const
  {
   string s = d.mode + "|" + (d.debug ? "D" : "") + "|" + d.symLine + "|" + d.balance + "|" + d.pl + "|" + d.risk + "|" +
              IntegerToString((int)d.state) + "|" + d.reason + "|" + IntegerToString(d.score) + "|" +
              DoubleToString(d.riskPct, 2) + "|" + d.slLine + "|" + d.tpLine + "|" + d.buyLot + "|" + d.buySub + "|" +
              d.sellLot + "|" + d.sellSub + "|" + d.note + "|" + d.dayName + "|" + IntegerToString(d.trades) + "/" +
              IntegerToString(d.maxTrades) + "|" + IntegerToString(d.streak) + "/" + IntegerToString(d.maxStreak) + "|" +
              d.lossText + "|" + d.targetText + "|" + d.footLeft + "|" + d.footRight + "|" + DoubleToString(m_scale, 3);
   for(int i = 0; i < 6; i++)
      s += "|" + d.cell[i].label + "=" + d.cell[i].value + ":" + IntegerToString((int)d.cell[i].state);
   for(int i = 0; i < 3; i++)
      s += "|" + d.chip[i];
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
void CPanel::Draw(const GsPanelData &d)
  {
   m_hitN = 0;
   m_cv.Erase(0);

   const string dot = " " + ShortToString(0xB7) + " ";
   const int    inner = GS_PW - 2 * GS_PAD;           // 332
   uint   accent = Argb(GS_RGB_WARN);
   uint   stBg   = Argb(0x2A2210);
   uint   stBrd  = Argb(0x6B5320);
   string title = "STANDBY";
   double btnOpacity = 0.55;
   switch(d.state)
     {
      case GS_PS_CLEARED:
         accent = Argb(GS_RGB_OK);   stBg = Argb(0x0E2A20); stBrd = Argb(0x1F6B4C); title = "CLEARED TO TRADE"; btnOpacity = 1.0;  break;
      case GS_PS_LOCKED:
         accent = Argb(GS_RGB_FAIL); stBg = Argb(0x2A1215); stBrd = Argb(0x7F1D1D); title = "LOCKED";           btnOpacity = 0.25; break;
      default:
         accent = Argb(GS_RGB_WARN); stBg = Argb(0x2A2210); stBrd = Argb(0x6B5320); title = "STANDBY";          btnOpacity = 0.55; break;
     }
   m_buttonsLive = d.state != GS_PS_LOCKED;

   //--- Panel background
   Box(0, 0, GS_PW, GS_PH, 12, Argb(GS_RGB_BG), Argb(GS_RGB_BG_BRD));

   //--- 1. Header
   int y = GS_PAD;
   Txt(GS_PAD, y, "GOLD SCALPER", 2, 16, true, Argb(GS_RGB_GOLD));
   Txt(GS_PAD, y + 23, d.symLine, 0, 11, false, Argb(GS_RGB_LABEL));
   const int pillW = TextW(d.mode, 1, 10, true) + 16;
   const int pillX = GS_PW - GS_PAD - pillW;
   uint pFg  = Argb(GS_RGB_OK);
   uint pBg  = Argb(0x0E2A20);
   uint pBrd = Argb(0x1F6B4C);
   if(d.mode == "SEMI")
     { pFg = Argb(GS_RGB_WARN); pBg = Argb(0x2A2210); pBrd = Argb(0x6B5320); }
   else if(d.mode == "AUTO")
     { pFg = Argb(GS_RGB_FAIL); pBg = Argb(0x2A1215); pBrd = Argb(0x7F1D1D); }
   Box(pillX, y + 1, pillW, 22, 11, pBg, pBrd);
   Txt(pillX + pillW / 2, y + 12, d.mode, 1, 10, true, pFg, TA_CENTER | TA_VCENTER);
   if(d.debug)
     {
      const int dw = TextW("DEBUG", 1, 9, true) + 12;
      Box(pillX - dw - 6, y + 3, dw, 18, 9, Argb(0x2A2210), Argb(0x6B5320));
      Txt(pillX - dw / 2 - 6, y + 12, "DEBUG", 1, 9, true, Argb(GS_RGB_WARN), TA_CENTER | TA_VCENTER);
     }
   y += 44;

   //--- 2. Three stats
   const int statW = (inner - 2 * 8) / 3;
   string sl[3] = {"Balance", "Today P/L", "Risk"};
   string sv[3];
   sv[0] = d.balance;
   sv[1] = d.pl;
   sv[2] = d.risk;
   for(int i = 0; i < 3; i++)
     {
      const int sx = GS_PAD + i * (statW + 8);
      Box(sx, y, statW, 52, 8, Argb(GS_RGB_CARD), Argb(GS_RGB_CARD_BRD));
      Txt(sx + 10, y + 9, sl[i], 0, 10, false, Argb(GS_RGB_LABEL));
      uint vc = Argb(GS_RGB_TEXT);
      if(i == 1)
         vc = d.plNegative ? Argb(GS_RGB_FAIL) : Argb(GS_RGB_OK);
      if(i == 2)
         vc = Argb(GS_RGB_GOLD);
      Txt(sx + 10, y + 26, sv[i], 1, 13, true, vc);
     }
   y += 52 + GS_GAP;

   //--- 3. Status card
   const int stH = 212;
   Box(GS_PAD, y, inner, stH, 10, stBg, stBrd);
   Txt(GS_PAD + 14, y + 12, title, 2, 22, true, accent);
   Txt(GS_PAD + 14, y + 42, d.reason, 0, 12, false, Argb(GS_RGB_TEXT2));
   Txt(GS_PW - GS_PAD - 14, y + 14, IntegerToString(d.score) + "/" + IntegerToString(d.scoreMax), 1, 16, true,
       accent, TA_RIGHT | TA_TOP);
   const int cellW = (inner - 24 - 8) / 2;
   for(int i = 0; i < 6; i++)
     {
      const int cx = GS_PAD + 12 + (i % 2) * (cellW + 8);
      const int cy = y + 70 + (i / 2) * 44;
      Box(cx, cy, cellW, 38, 7, Argb(0x000000, 70), 0);
      uint dc = Argb(GS_RGB_OK);
      if(d.cell[i].state == GS_CHECK_FAIL)
         dc = Argb(GS_RGB_FAIL);
      else if(d.cell[i].state == GS_CHECK_WARN)
         dc = Argb(GS_RGB_WARN);
      Dot(cx + 12, cy + 12, 4, dc);
      Txt(cx + 22, cy + 5, d.cell[i].label, 0, 11, false, Argb(GS_RGB_LABEL));
      Txt(cx + 22, cy + 20, d.cell[i].value, 1, 11, false, Argb(GS_RGB_TEXT));
     }
   y += stH + GS_GAP;

   //--- 4. ORDER card
   const int orH = 196;
   Box(GS_PAD, y, inner, orH, 10, Argb(GS_RGB_CARD), Argb(GS_RGB_CARD_BRD));
   Txt(GS_PAD + 14, y + 16, "ORDER", 0, 11, true, Argb(GS_RGB_LABEL));
   // Risk segmented control: 0.5% | 1% | 2%
   const int segW = 48;
   const int segH = 26;
   const int segX = GS_PW - GS_PAD - 12 - 3 * segW;
   const int segY = y + 10;
   Box(segX, segY, 3 * segW, segH, 7, Argb(GS_RGB_BG), Argb(GS_RGB_EMPTY));
   string segT[3] = {"0.5%", "1%", "2%"};
   double segV[3] = {0.5, 1.0, 2.0};
   ENUM_GS_PANEL_ACTION segA[3] = {GS_PA_RISK_05, GS_PA_RISK_1, GS_PA_RISK_2};
   for(int i = 0; i < 3; i++)
     {
      const int bx = segX + i * segW;
      const bool sel = MathAbs(d.riskPct - segV[i]) < 1e-6;
      if(sel)
         Box(bx + 2, segY + 2, segW - 4, segH - 4, 5, Argb(GS_RGB_GOLD), 0);
      Txt(bx + segW / 2, segY + segH / 2, segT[i], 1, 11, sel, sel ? Argb(GS_RGB_BG) : Argb(GS_RGB_TEXT2),
          TA_CENTER | TA_VCENTER);
      AddHit(bx, segY, segW, segH, segA[i]);
     }
   // SL / TP line
   const int ly = y + 46;
   Txt(GS_PAD + 14, ly, "SL", 0, 11, false, Argb(GS_RGB_LABEL));
   Txt(GS_PAD + 34, ly, d.slLine, 1, 11, false, Argb(GS_RGB_TEXT2));
   Txt(GS_PW - GS_PAD - 14, ly, d.tpLine, 1, 11, false, Argb(GS_RGB_TEXT2), TA_RIGHT | TA_TOP);
   Txt(GS_PW - GS_PAD - 14 - TextW(d.tpLine, 1, 11, false) - 6, ly, "TP", 0, 11, false, Argb(GS_RGB_LABEL), TA_RIGHT | TA_TOP);
   // BUY / SELL buttons, 68 px high
   const int btnY = y + 68;
   const int btnW = (inner - 24 - 8) / 2;
   const int btnH = 68;
   for(int i = 0; i < 2; i++)
     {
      const bool buy = i == 0;
      const int bx = GS_PAD + 12 + i * (btnW + 8);
      Box(bx, btnY, btnW, btnH, 10, Fade(Argb(buy ? GS_RGB_BUY : GS_RGB_SELL), btnOpacity), 0);
      const uint fg  = Fade(Argb(0xFFFFFF), btnOpacity);
      const uint fg2 = Fade(Argb(0xFFFFFF, 200), btnOpacity);
      Txt(bx + btnW / 2, btnY + 24, (buy ? "BUY " : "SELL ") + (buy ? d.buyLot : d.sellLot), 2, 18, true, fg,
          TA_CENTER | TA_VCENTER);
      Txt(bx + btnW / 2, btnY + 49, buy ? d.buySub : d.sellSub, 1, 10, false, fg2, TA_CENTER | TA_VCENTER);
      AddHit(bx, btnY, btnW, btnH, buy ? GS_PA_BUY : GS_PA_SELL);
     }
   // Note (only when not CLEARED)
   if(d.note != "")
      Txt(GS_PW / 2, btnY + btnH + 13, d.note, 0, 11, false, accent, TA_CENTER | TA_VCENTER);
   // Chips
   int chx = GS_PAD + 12;
   const int chy = y + orH - 12 - 22;
   for(int i = 0; i < 3; i++)
     {
      if(d.chip[i] == "")
         continue;
      const int cw = TextW(d.chip[i], 1, 10, false) + 16;
      Box(chx, chy, cw, 22, 11, Argb(0x1A212C), Argb(GS_RGB_EMPTY));
      Txt(chx + cw / 2, chy + 11, d.chip[i], 1, 10, false, Argb(GS_RGB_TEXT2), TA_CENTER | TA_VCENTER);
      chx += cw + 6;
     }
   y += orH + GS_GAP;

   //--- 5. SESSION card
   const int seH = 180;
   Box(GS_PAD, y, inner, seH, 10, Argb(GS_RGB_CARD), Argb(GS_RGB_CARD_BRD));
   Txt(GS_PAD + 14, y + 14, "SESSION" + dot + d.dayName, 0, 11, true, Argb(GS_RGB_LABEL));
   const int rx = GS_PAD + 14;
   const int rw = inner - 28;
   int ry = y + 38;
   // Trades
   Txt(rx, ry, "Trades", 0, 12, false, Argb(GS_RGB_TEXT2));
   Txt(rx + rw, ry, IntegerToString(d.trades) + " / " + IntegerToString(d.maxTrades), 1, 12, false, Argb(GS_RGB_TEXT),
       TA_RIGHT | TA_TOP);
   SegBar(rx, ry + 19, rw, 6, d.trades, d.maxTrades, d.trades >= d.maxTrades ? Argb(GS_RGB_FAIL) : Argb(GS_RGB_GOLD));
   ry += 34;
   // Loss streak
   Txt(rx, ry, "Loss streak", 0, 12, false, Argb(GS_RGB_TEXT2));
   Txt(rx + rw, ry, IntegerToString(d.streak) + " / " + (d.maxStreak > 0 ? IntegerToString(d.maxStreak) : "Off"), 1, 12,
       false, Argb(GS_RGB_TEXT), TA_RIGHT | TA_TOP);
   if(d.maxStreak > 0)
      SegBar(rx, ry + 19, rw, 6, d.streak, d.maxStreak, Argb(GS_RGB_FAIL));
   else
      ProgBar(rx, ry + 19, rw, 6, 0.0, Argb(GS_RGB_FAIL));
   ry += 34;
   // Daily loss limit
   Txt(rx, ry, "Daily loss limit", 0, 12, false, Argb(GS_RGB_TEXT2));
   Txt(rx + rw, ry, d.lossText, 1, 12, false, Argb(GS_RGB_TEXT), TA_RIGHT | TA_TOP);
   ProgBar(rx, ry + 19, rw, 6, d.lossFrac, d.lossFrac >= 1.0 ? Argb(GS_RGB_FAIL) : Argb(GS_RGB_WARN));
   ry += 34;
   // Daily target
   Txt(rx, ry, "Daily target", 0, 12, false, Argb(GS_RGB_TEXT2));
   Txt(rx + rw, ry, d.targetText, 1, 12, false, Argb(GS_RGB_TEXT), TA_RIGHT | TA_TOP);
   if(d.targetFrac >= 0.0)
      ProgBar(rx, ry + 19, rw, 6, d.targetFrac, Argb(GS_RGB_OK));

   //--- 6. Footer, stuck to the bottom
   const int fy = GS_PH - GS_PAD - 34;
   Box(GS_PAD, fy - 8, inner, 1, 0, Argb(GS_RGB_BG_BRD), 0);
   Txt(GS_PAD, fy, d.footLeftLabel, 0, 10, false, Argb(GS_RGB_LABEL));
   Txt(GS_PAD, fy + 15, d.footLeft, 1, 11, false, Argb(GS_RGB_TEXT2));
   Txt(GS_PW - GS_PAD, fy, d.footRightLabel, 0, 10, false, Argb(GS_RGB_LABEL), TA_RIGHT | TA_TOP);
   Txt(GS_PW - GS_PAD, fy + 15, d.footRight, 1, 11, false, Argb(GS_RGB_TEXT2), TA_RIGHT | TA_TOP);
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
