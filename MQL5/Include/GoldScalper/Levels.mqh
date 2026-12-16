//+------------------------------------------------------------------+
//| Levels.mqh — ATR and swing points                                |
//| Gold Scalper Toolkit                                             |
//|                                                                  |
//| Phase 1 needs ATR and the nearest fractal swing for the manual   |
//| buttons and trailing. PDH/PDL and Asia high/low come in Phase 2. |
//+------------------------------------------------------------------+
#ifndef GS_LEVELS_MQH
#define GS_LEVELS_MQH

class CLevels
  {
private:
   string            m_symbol;
   ENUM_TIMEFRAMES   m_tf;
   int               m_atrHandle;
   int               m_swingLen;

public:
                     CLevels(void) : m_symbol(""), m_tf(PERIOD_M5), m_atrHandle(INVALID_HANDLE), m_swingLen(3) {}
                    ~CLevels(void) { Deinit(); }
   bool              Init(const string symbol, const ENUM_TIMEFRAMES tf, const int atrPeriod, const int swingLen);
   void              Deinit(void);

   double            ATR(const int shift = 1) const;
   //--- Most recent confirmed fractal low strictly below / high strictly above `price`.
   bool              NearestSwingLowBelow(const double price, const int lookback, double &swing) const;
   bool              NearestSwingHighAbove(const double price, const int lookback, double &swing) const;
  };

//+------------------------------------------------------------------+
bool CLevels::Init(const string symbol, const ENUM_TIMEFRAMES tf, const int atrPeriod, const int swingLen)
  {
   m_symbol   = symbol;
   m_tf       = tf;
   m_swingLen = MathMax(1, swingLen);
   m_atrHandle = iATR(m_symbol, m_tf, MathMax(1, atrPeriod));
   return m_atrHandle != INVALID_HANDLE;
  }

//+------------------------------------------------------------------+
void CLevels::Deinit(void)
  {
   if(m_atrHandle != INVALID_HANDLE)
     {
      IndicatorRelease(m_atrHandle);
      m_atrHandle = INVALID_HANDLE;
     }
  }

//+------------------------------------------------------------------+
double CLevels::ATR(const int shift) const
  {
   if(m_atrHandle == INVALID_HANDLE)
      return 0.0;
   double buf[];
   if(CopyBuffer(m_atrHandle, 0, shift, 1, buf) != 1)
      return 0.0;
   return buf[0];
  }

//+------------------------------------------------------------------+
bool CLevels::NearestSwingLowBelow(const double price, const int lookback, double &swing) const
  {
   swing = 0.0;
   double low[];
   ArraySetAsSeries(low, true);
   const int n = CopyLow(m_symbol, m_tf, 0, MathMax(lookback, 2 * m_swingLen + 3), low);
   if(n <= 2 * m_swingLen + 1)
      return false;
   // Bar 0 is still forming, so a fractal centre needs swingLen closed bars on each side.
   for(int i = m_swingLen + 1; i < n - m_swingLen; i++)
     {
      bool isLow = true;
      for(int k = 1; k <= m_swingLen && isLow; k++)
         if(low[i] >= low[i - k] || low[i] >= low[i + k])
            isLow = false;
      if(isLow && low[i] < price)
        {
         swing = low[i];
         return true;
        }
     }
   return false;
  }

//+------------------------------------------------------------------+
bool CLevels::NearestSwingHighAbove(const double price, const int lookback, double &swing) const
  {
   swing = 0.0;
   double high[];
   ArraySetAsSeries(high, true);
   const int n = CopyHigh(m_symbol, m_tf, 0, MathMax(lookback, 2 * m_swingLen + 3), high);
   if(n <= 2 * m_swingLen + 1)
      return false;
   for(int i = m_swingLen + 1; i < n - m_swingLen; i++)
     {
      bool isHigh = true;
      for(int k = 1; k <= m_swingLen && isHigh; k++)
         if(high[i] <= high[i - k] || high[i] <= high[i + k])
            isHigh = false;
      if(isHigh && high[i] > price)
        {
         swing = high[i];
         return true;
        }
     }
   return false;
  }

#endif // GS_LEVELS_MQH
