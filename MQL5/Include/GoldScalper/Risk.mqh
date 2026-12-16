//+------------------------------------------------------------------+
//| Risk.mqh — lot size from risk %, with hard caps (SPEC §6)        |
//| Gold Scalper Toolkit                                             |
//|                                                                  |
//| lot = (balance * risk% / 100) / (SL distance in ticks * tick     |
//|        value), rounded DOWN to the volume step.                  |
//| Hard caps in code: risk% <= GS_HARD_MAX_RISK_PCT (2%), lot <=    |
//| MaxLot and <= SYMBOL_VOLUME_MAX. Below min lot -> skip.          |
//+------------------------------------------------------------------+
#ifndef GS_RISK_MQH
#define GS_RISK_MQH

#include <GoldScalper/Common.mqh>

struct GsLotResult
  {
   double            lot;         // 0 when the trade must be skipped
   double            riskMoney;   // money lost if SL is hit with this lot
   double            riskPct;     // actual risk % of balance for the computed lot
   string            reason;      // why lot is 0 (empty when OK)
  };

class CRisk
  {
private:
   string            m_symbol;
   double            m_riskPct;
   double            m_maxLot;

public:
                     CRisk(void) : m_symbol(""), m_riskPct(1.0), m_maxLot(0.01) {}
   bool              Init(const string symbol, const double riskPct, const double maxLot, string &err);

   double            EffectiveRiskPct(void) const { return MathMin(m_riskPct, GS_HARD_MAX_RISK_PCT); }
   //--- Runtime change from the panel. The 2% hard cap still applies in
   //    EffectiveRiskPct() and CalcLotPure(), whatever is set here.
   bool              SetRiskPct(const double pct)  { if(pct <= 0.0) return false; m_riskPct = MathMin(pct, GS_HARD_MAX_RISK_PCT); return true; }
   double            MaxLot(void) const           { return m_maxLot; }
   static void       ResetResult(GsLotResult &r)  { r.lot = 0.0; r.riskMoney = 0.0; r.riskPct = 0.0; r.reason = ""; }

   //--- Pure calculation, no terminal state: used by GS_SelfTest.
   static double     CalcLotPure(const double balance, const double riskPct, const double slDistance,
                                 const double tickSize, const double tickValueLoss,
                                 const double volMin, const double volMax, const double volStep,
                                 const double maxLot, double &riskMoneyOut, string &reason);

   //--- Minimum allowed SL distance = max(kAtr * ATR, kSpread * spread).
   //    A multiplier <= 0 disables that part. Pure: used by GS_SelfTest.
   static double     MinSLDistance(const double atr, const double spread,
                                   const double kAtr, const double kSpread)
     {
      const double a = (kAtr > 0.0 && atr > 0.0) ? kAtr * atr : 0.0;
      const double b = (kSpread > 0.0 && spread > 0.0) ? kSpread * spread : 0.0;
      return MathMax(a, b);
     }

   bool              CalcLot(const double slDistance, GsLotResult &res) const;
   double            LossMoney(const double lot, const double slDistance) const;
   bool              CheckHardCap(const double lot, const double slDistance, string &reason) const;
  };

//+------------------------------------------------------------------+
bool CRisk::Init(const string symbol, const double riskPct, const double maxLot, string &err)
  {
   err = "";
   m_symbol = symbol;
   if(riskPct <= 0.0)
     {
      err = "RiskPercent must be > 0";
      return false;
     }
   if(maxLot <= 0.0)
     {
      err = "MaxLot must be > 0";
      return false;
     }
   m_riskPct = riskPct;
   if(riskPct > GS_HARD_MAX_RISK_PCT)
      PrintFormat("Risk: RiskPercent %.2f%% is above the hard cap, using %.2f%%", riskPct, GS_HARD_MAX_RISK_PCT);
   m_maxLot = maxLot;
   return true;
  }

//+------------------------------------------------------------------+
double CRisk::CalcLotPure(const double balance, const double riskPct, const double slDistance,
                          const double tickSize, const double tickValueLoss,
                          const double volMin, const double volMax, const double volStep,
                          const double maxLot, double &riskMoneyOut, string &reason)
  {
   reason = "";
   riskMoneyOut = 0.0;
   if(balance <= 0.0 || riskPct <= 0.0 || slDistance <= 0.0 || tickSize <= 0.0 ||
      tickValueLoss <= 0.0 || volStep <= 0.0 || volMin <= 0.0)
     {
      reason = "input tidak sah (baki/SL/spesifikasi simbol)";
      return 0.0;
     }

   const double pct        = MathMin(riskPct, GS_HARD_MAX_RISK_PCT);
   const double riskMoney  = balance * pct / 100.0;
   const double lossPerLot = slDistance / tickSize * tickValueLoss;

   double raw = riskMoney / lossPerLot;
   const double cap = MathMin(maxLot, volMax);
   if(raw > cap)
      raw = cap;

   // Round DOWN to the volume step (small epsilon only absorbs float noise).
   double lot = MathFloor(raw / volStep + 1e-9) * volStep;
   lot = NormalizeDouble(lot, GsStepDigits(volStep));

   if(lot < volMin - 1e-9)
     {
      reason = StringFormat("SL terlalu jauh untuk bajet risiko: perlu %.4f lot, minimum %.2f", raw, volMin);
      return 0.0;
     }
   riskMoneyOut = lot * lossPerLot;
   return lot;
  }

//+------------------------------------------------------------------+
bool CRisk::CalcLot(const double slDistance, GsLotResult &res) const
  {
   const double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   res.lot = CalcLotPure(balance, m_riskPct, slDistance,
                         SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_SIZE),
                         SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_VALUE_LOSS),
                         SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MIN),
                         SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MAX),
                         SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_STEP),
                         m_maxLot, res.riskMoney, res.reason);
   // Actual risk of the rounded/capped lot (can be below the input % when
   // the lot is floored to the step or capped by MaxLot).
   res.riskPct = balance > 0.0 ? res.riskMoney / balance * 100.0 : 0.0;
   return res.lot > 0.0;
  }

//+------------------------------------------------------------------+
double CRisk::LossMoney(const double lot, const double slDistance) const
  {
   const double tickSize = SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_SIZE);
   const double tickVal  = SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
   if(tickSize <= 0.0)
      return 0.0;
   return lot * slDistance / tickSize * tickVal;
  }

//+------------------------------------------------------------------+
//| Final guard right before an order is sent.                       |
//+------------------------------------------------------------------+
bool CRisk::CheckHardCap(const double lot, const double slDistance, string &reason) const
  {
   reason = "";
   if(slDistance <= 0.0)
     {
      reason = "tiada SL";
      return false;
     }
   if(lot <= 0.0 || lot > m_maxLot + 1e-9)
     {
      reason = StringFormat("lot %.2f melebihi MaxLot %.2f", lot, m_maxLot);
      return false;
     }
   const double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   const double maxRisk = balance * GS_HARD_MAX_RISK_PCT / 100.0;
   const double risk    = LossMoney(lot, slDistance);
   if(risk > maxRisk * (1.0 + 1e-6))
     {
      reason = StringFormat("risiko %.2f melebihi had keras %.1f%% (%.2f)", risk, GS_HARD_MAX_RISK_PCT, maxRisk);
      return false;
     }
   return true;
  }

#endif // GS_RISK_MQH
