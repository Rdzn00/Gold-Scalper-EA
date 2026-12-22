//+------------------------------------------------------------------+
//| RScore.mqh — bar-data scoring of setup signals (tester research) |
//| Gold Scalper Toolkit                                             |
//|                                                                  |
//| Each filled signal is followed on closed M5 bars until its SL or |
//| MaxBars (default 48), keeping the best excursion (in R) reached before the SL.|
//| A bar that touches the SL counts the SL first. From that one     |
//| path it scores fixed targets RR 1.0 / 1.5 / 2.0 / 2.5 / 3.0      |
//| after the spread at the signal, plus the RR 2 result split by    |
//| two pairs of categories (e.g. London / New York, Asia / PDH-PDL) |
//| and by calendar year (year the trade ends).                      |
//| A screening aid only: the real test is the tester with orders.   |
//+------------------------------------------------------------------+
#ifndef GS_RSCORE_MQH
#define GS_RSCORE_MQH

struct GsShadow
  {
   bool              isBuy;
   double            entry;
   double            dist;        // risk distance (price)
   double            costR;       // spread at the signal, in R
   double            mfe;         // best excursion in R before the SL
   int               bars;
   int               catA;        // 0 / 1, or -1 = not counted
   int               catB;        // 0 / 1, or -1 = not counted
  };

class CRScore
  {
private:
   GsShadow          m_sh[];
   int               m_n;
   double            m_sum[5];
   double            m_pos[5];
   double            m_neg[5];
   int               m_win[5];
   double            m_bSum[4];     // RR 2: catA 0 / 1, catB 0 / 1
   int               m_bN[4];
   string            m_names[4];
   int               m_maxBars;
   double            m_ySum[40];    // RR 2 by year 2000..2039
   int               m_yN[40];
   datetime          m_barTime;     // time of the bar being processed

   void              Finalize(const GsShadow &sh, const bool stopped, const double closeR);

public:
                     CRScore(void);
   void              SetNames(const string a0, const string a1, const string b0, const string b1);
   void              SetMaxBars(const int bars) { m_maxBars = bars > 0 ? bars : 48; }
   void              Add(const bool isBuy, const double entry, const double sl, const double spreadPrice,
                         const int catA, const int catB);
   void              OnBar(const MqlRates &bar);
   //--- A limit filled and stopped inside the same bar: a full loss now.
   void              AddStopped(const double entry, const double sl, const double spreadPrice,
                                const datetime when, const int catA, const int catB);
   int               Count(void) const { return m_n; }
   string            Report(void) const;
  };

//+------------------------------------------------------------------+
CRScore::CRScore(void) : m_n(0), m_maxBars(48), m_barTime(0)
  {
   ArrayInitialize(m_ySum, 0.0);
   ArrayInitialize(m_yN, 0);
   ArrayInitialize(m_sum, 0.0);
   ArrayInitialize(m_pos, 0.0);
   ArrayInitialize(m_neg, 0.0);
   ArrayInitialize(m_win, 0);
   ArrayInitialize(m_bSum, 0.0);
   ArrayInitialize(m_bN, 0);
   m_names[0] = "A0";
   m_names[1] = "A1";
   m_names[2] = "B0";
   m_names[3] = "B1";
  }

void CRScore::SetNames(const string a0, const string a1, const string b0, const string b1)
  {
   m_names[0] = a0;
   m_names[1] = a1;
   m_names[2] = b0;
   m_names[3] = b1;
  }

//+------------------------------------------------------------------+
void CRScore::Add(const bool isBuy, const double entry, const double sl, const double spreadPrice,
                  const int catA, const int catB)
  {
   const double dist = MathAbs(entry - sl);
   if(dist <= 0.0)
      return;
   GsShadow sh;
   sh.isBuy = isBuy;
   sh.entry = entry;
   sh.dist  = dist;
   sh.costR = spreadPrice / dist;
   sh.mfe   = 0.0;
   sh.bars  = 0;
   sh.catA  = catA;
   sh.catB  = catB;
   const int n = ArraySize(m_sh);
   ArrayResize(m_sh, n + 1, 16);
   m_sh[n] = sh;
  }

//+------------------------------------------------------------------+
void CRScore::AddStopped(const double entry, const double sl, const double spreadPrice,
                         const datetime when, const int catA, const int catB)
  {
   const double dist = MathAbs(entry - sl);
   if(dist <= 0.0)
      return;
   GsShadow sh;
   sh.isBuy = sl < entry;
   sh.entry = entry;
   sh.dist  = dist;
   sh.costR = spreadPrice / dist;
   sh.mfe   = 0.0;
   sh.bars  = 0;
   sh.catA  = catA;
   sh.catB  = catB;
   const datetime keep = m_barTime;
   m_barTime = when;
   Finalize(sh, true, -1.0);
   m_barTime = keep;
  }

//+------------------------------------------------------------------+
void CRScore::OnBar(const MqlRates &bar)
  {
   m_barTime = bar.time;
   for(int i = ArraySize(m_sh) - 1; i >= 0; i--)
     {
      const bool buy = m_sh[i].isBuy;
      const double sl = buy ? m_sh[i].entry - m_sh[i].dist : m_sh[i].entry + m_sh[i].dist;
      if(buy ? bar.low <= sl : bar.high >= sl)
        {
         Finalize(m_sh[i], true, -1.0);
         ArrayRemove(m_sh, i, 1);
         continue;
        }
      const double best = buy ? (bar.high - m_sh[i].entry) / m_sh[i].dist : (m_sh[i].entry - bar.low) / m_sh[i].dist;
      if(best > m_sh[i].mfe)
         m_sh[i].mfe = best;
      m_sh[i].bars++;
      if(m_sh[i].bars >= m_maxBars)
        {
         const double closeR = buy ? (bar.close - m_sh[i].entry) / m_sh[i].dist : (m_sh[i].entry - bar.close) / m_sh[i].dist;
         Finalize(m_sh[i], false, closeR);
         ArrayRemove(m_sh, i, 1);
        }
     }
  }

//+------------------------------------------------------------------+
void CRScore::Finalize(const GsShadow &sh, const bool stopped, const double closeR)
  {
   double rrs[5] = {1.0, 1.5, 2.0, 2.5, 3.0};
   m_n++;
   for(int k = 0; k < 5; k++)
     {
      double res = sh.mfe >= rrs[k] ? rrs[k] : (stopped ? -1.0 : closeR);
      res -= sh.costR;
      m_sum[k] += res;
      if(res > 0.0)
         m_pos[k] += res;
      else
         m_neg[k] -= res;
      if(sh.mfe >= rrs[k])
         m_win[k]++;
      if(k == 2)
        {
         MqlDateTime t;
         TimeToStruct(m_barTime, t);
         const int yi = t.year - 2000;
         if(yi >= 0 && yi < 40)
           {
            m_ySum[yi] += res;
            m_yN[yi]++;
           }
         if(sh.catA == 0 || sh.catA == 1)
           {
            m_bSum[sh.catA] += res;
            m_bN[sh.catA]++;
           }
         if(sh.catB == 0 || sh.catB == 1)
           {
            m_bSum[2 + sh.catB] += res;
            m_bN[2 + sh.catB]++;
           }
        }
     }
  }

//+------------------------------------------------------------------+
string CRScore::Report(void) const
  {
   if(m_n == 0)
      return "no trades scored";
   double rrs[5] = {1.0, 1.5, 2.0, 2.5, 3.0};
   string s = StringFormat("%d trades, after spread (SL or %d bars) |", m_n, m_maxBars);
   for(int k = 0; k < 5; k++)
      s += StringFormat(" RR%.1f: %+.1fR, %+.3fR/tr, PF %s, win %.0f%% |", rrs[k], m_sum[k], m_sum[k] / m_n,
                        m_neg[k] > 0.0 ? DoubleToString(m_pos[k] / m_neg[k], 2) : "inf", 100.0 * m_win[k] / m_n);
   s += " RR2 split:";
   for(int b = 0; b < 4; b++)
      s += StringFormat(" %s %d tr %+.3fR/tr;", m_names[b], m_bN[b], m_bN[b] > 0 ? m_bSum[b] / m_bN[b] : 0.0);
   s += " | RR2 by year:";
   for(int y = 0; y < 40; y++)
      if(m_yN[y] > 0)
         s += StringFormat(" %d %d tr %+.2fR/tr;", 2000 + y, m_yN[y], m_ySum[y] / m_yN[y]);
   return s;
  }

#endif // GS_RSCORE_MQH
