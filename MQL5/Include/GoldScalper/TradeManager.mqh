//+------------------------------------------------------------------+
//| TradeManager.mqh — breakeven, partial close, ATR trailing        |
//| Gold Scalper Toolkit (SPEC §6)                                   |
//|                                                                  |
//| Manages positions on the symbol that carry the EA magic number.  |
//| 1R = the initial SL distance, stored per position in a global    |
//| variable when the EA opens it (falls back to |open - SL|).       |
//| - BE:      SL -> open price once profit >= BE_AtR * R            |
//| - Partial: close PartialPct % once profit >= TP1_R * R (once)    |
//| - Trail:   after TP1, SL follows price at TrailATR * ATR         |
//| SL is only ever moved in the protective direction.               |
//+------------------------------------------------------------------+
#ifndef GS_TRADEMANAGER_MQH
#define GS_TRADEMANAGER_MQH

#include <Trade/Trade.mqh>
#include <GoldScalper/Common.mqh>
#include <GoldScalper/Levels.mqh>

class CTradeManager
  {
private:
   string            m_symbol;
   long              m_magic;
   CTrade           *m_trade;
   CLevels          *m_levels;
   bool              m_useBE;
   double            m_beAtR;
   bool              m_usePartial;
   double            m_partialPct;
   double            m_tp1R;
   bool              m_useTrail;
   double            m_trailATR;
   double            m_trailStep;   // minimum SL improvement (price units) per trailing modify

   void              Manage(const ulong ticket);
   bool              MoveSL(const ulong ticket, const bool isBuy, const double newSL, const double curSL, const double tp);

public:
                     CTradeManager(void);
   void              Init(const string symbol, const long magic, CTrade *trade, CLevels *levels,
                          const bool useBE, const double beAtR, const bool usePartial, const double partialPct,
                          const double tp1R, const bool useTrail, const double trailATR,
                          const int trailStepPoints);
   void              OnTick(void);

   static void       RememberRisk(const long positionId, const double riskDistance, const double riskMoney);
   static double     RiskDistance(const long positionId);
   static double     RiskMoney(const long positionId);
   string            Describe(void) const;
  };

//+------------------------------------------------------------------+
CTradeManager::CTradeManager(void) : m_symbol(""), m_magic(0), m_trade(NULL), m_levels(NULL),
   m_useBE(true), m_beAtR(1.0), m_usePartial(true), m_partialPct(50.0), m_tp1R(1.0),
   m_useTrail(true), m_trailATR(1.5), m_trailStep(0.0)
  {
  }

//+------------------------------------------------------------------+
void CTradeManager::Init(const string symbol, const long magic, CTrade *trade, CLevels *levels,
                         const bool useBE, const double beAtR, const bool usePartial, const double partialPct,
                         const double tp1R, const bool useTrail, const double trailATR,
                         const int trailStepPoints)
  {
   m_symbol     = symbol;
   m_magic      = magic;
   m_trade      = trade;
   m_levels     = levels;
   m_useBE      = useBE;
   m_beAtR      = beAtR;
   m_usePartial = usePartial;
   m_partialPct = MathMax(0.0, MathMin(100.0, partialPct));
   m_tp1R       = tp1R;
   m_useTrail   = useTrail;
   m_trailATR   = trailATR;
   m_trailStep  = MathMax(0, trailStepPoints) * SymbolInfoDouble(symbol, SYMBOL_POINT);
  }

//+------------------------------------------------------------------+
void CTradeManager::RememberRisk(const long positionId, const double riskDistance, const double riskMoney)
  {
   GlobalVariableSet(GsGvKey("R", positionId), riskDistance);
   GlobalVariableSet(GsGvKey("RM", positionId), riskMoney);
  }

double CTradeManager::RiskDistance(const long positionId)
  {
   const string key = GsGvKey("R", positionId);
   return GlobalVariableCheck(key) ? GlobalVariableGet(key) : 0.0;
  }

double CTradeManager::RiskMoney(const long positionId)
  {
   const string key = GsGvKey("RM", positionId);
   return GlobalVariableCheck(key) ? GlobalVariableGet(key) : 0.0;
  }

//+------------------------------------------------------------------+
string CTradeManager::Describe(void) const
  {
   // Compact so it fits the panel row: "BE1.0R P50%@1.0R T1.5ATR/0.50"
   const string be = m_useBE ? "BE" + DoubleToString(m_beAtR, 1) + "R" : "BE-";
   const string pc = m_usePartial ? "P" + DoubleToString(m_partialPct, 0) + "%@" + DoubleToString(m_tp1R, 1) + "R" : "P-";
   const string tr = m_useTrail ? "T" + DoubleToString(m_trailATR, 1) + "ATR/" + DoubleToString(m_trailStep, 2) : "T-";
   return be + " " + pc + " " + tr;
  }

//+------------------------------------------------------------------+
void CTradeManager::OnTick(void)
  {
   if(m_trade == NULL)
      return;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      const ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != m_symbol || PositionGetInteger(POSITION_MAGIC) != m_magic)
         continue;
      Manage(ticket);
     }
  }

//+------------------------------------------------------------------+
bool CTradeManager::MoveSL(const ulong ticket, const bool isBuy, const double newSL, const double curSL, const double tp)
  {
   const double point = SymbolInfoDouble(m_symbol, SYMBOL_POINT);
   const double sl    = GsNormalizePrice(m_symbol, newSL);

   // Only tighten.
   if(isBuy && curSL > 0.0 && sl <= curSL + point / 2.0)
      return false;
   if(!isBuy && curSL > 0.0 && sl >= curSL - point / 2.0)
      return false;

   // Respect broker stops level.
   const double stops = (double)SymbolInfoInteger(m_symbol, SYMBOL_TRADE_STOPS_LEVEL) * point;
   const double bid   = SymbolInfoDouble(m_symbol, SYMBOL_BID);
   const double ask   = SymbolInfoDouble(m_symbol, SYMBOL_ASK);
   if(isBuy && sl > bid - stops)
      return false;
   if(!isBuy && sl < ask + stops)
      return false;

   if(!m_trade.PositionModify(ticket, sl, tp))
     {
      PrintFormat("TradeManager: modify SL failed #%I64u -> %.2f (%u %s)", ticket, sl,
                  m_trade.ResultRetcode(), m_trade.ResultRetcodeDescription());
      return false;
     }
   return true;
  }

//+------------------------------------------------------------------+
void CTradeManager::Manage(const ulong ticket)
  {
   if(!PositionSelectByTicket(ticket))
      return;
   const long   posId  = PositionGetInteger(POSITION_IDENTIFIER);
   const bool   isBuy  = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY;
   const double open   = PositionGetDouble(POSITION_PRICE_OPEN);
   const double curSL  = PositionGetDouble(POSITION_SL);
   const double tp     = PositionGetDouble(POSITION_TP);
   const double volume = PositionGetDouble(POSITION_VOLUME);

   double R = RiskDistance(posId);
   if(R <= 0.0 && curSL > 0.0 && !GsGvFlag("BE", posId))
     {
      R = MathAbs(open - curSL);
      RememberRisk(posId, R, 0.0);
     }
   if(R <= 0.0)
      return;

   const double price  = isBuy ? SymbolInfoDouble(m_symbol, SYMBOL_BID) : SymbolInfoDouble(m_symbol, SYMBOL_ASK);
   const double profit = isBuy ? price - open : open - price;
   double sl = curSL;

   //--- Breakeven
   if(m_useBE && !GsGvFlag("BE", posId) && profit >= m_beAtR * R)
     {
      if(MoveSL(ticket, isBuy, open, sl, tp))
        {
         GsGvSetFlag("BE", posId);
         sl = GsNormalizePrice(m_symbol, open);
         PrintFormat("TradeManager: #%I64u SL -> breakeven %.2f", ticket, sl);
        }
     }

   //--- Partial close at TP1 (once)
   if(m_usePartial && !GsGvFlag("P", posId) && profit >= m_tp1R * R)
     {
      const double step   = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_STEP);
      const double volMin = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MIN);
      double closeVol = MathFloor(volume * m_partialPct / 100.0 / step + 1e-9) * step;
      closeVol = NormalizeDouble(closeVol, GsStepDigits(step));
      if(closeVol >= volMin - 1e-9 && volume - closeVol >= volMin - 1e-9)
        {
         if(m_trade.PositionClosePartial(ticket, closeVol))
           {
            GsGvSetFlag("P", posId);
            PrintFormat("TradeManager: #%I64u partial close %.2f lot at TP1", ticket, closeVol);
           }
        }
      else
        {
         // Too small to split: mark TP1 as reached so trailing can start.
         GsGvSetFlag("P", posId);
         PrintFormat("TradeManager: #%I64u volume %.2f too small for partial close; TP1 marked", ticket, volume);
        }
     }

   //--- ATR trailing after TP1
   const bool tp1Reached = m_usePartial ? GsGvFlag("P", posId) : (profit >= m_tp1R * R);
   if(m_useTrail && tp1Reached && m_levels != NULL)
     {
      const double atr = m_levels.ATR(1);
      if(atr > 0.0)
        {
         const double target = isBuy ? price - m_trailATR * atr : price + m_trailATR * atr;
         if(PositionSelectByTicket(ticket))
            sl = PositionGetDouble(POSITION_SL);
         // Modify only when the SL improves by at least the step, so the broker
         // is not flooded with a modify request on every tick.
         const bool enough = (sl <= 0.0) ||
                             (isBuy ? target - sl >= m_trailStep : sl - target >= m_trailStep);
         if(enough)
            MoveSL(ticket, isBuy, target, sl, tp);
        }
     }
  }

#endif // GS_TRADEMANAGER_MQH
