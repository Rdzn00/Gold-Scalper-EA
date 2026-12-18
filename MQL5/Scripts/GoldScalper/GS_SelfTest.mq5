//+------------------------------------------------------------------+
//| GS_SelfTest.mq5                                                  |
//| Unit checks for Risk (lot calculation) and Sessions (GMT, DST,   |
//| kill zones). Read-only: no orders. Result in the Experts tab.    |
//+------------------------------------------------------------------+
#property copyright   "Gold Scalper EA"
#property version     "1.00"
#property description "Self-test for Gold Scalper Risk and Sessions modules (no trading)."
#property strict

#include <GoldScalper/Risk.mqh>
#include <GoldScalper/Sessions.mqh>
#include <GoldScalper/NewsFilter.mqh>
#include <GoldScalper/SetupORB.mqh>

int g_pass = 0;
int g_fail = 0;

void Check(const string name, const bool ok, const string detail = "")
  {
   if(ok)
      g_pass++;
   else
      g_fail++;
   PrintFormat("%s  %s %s", ok ? "PASS" : "FAIL", name, detail);
  }

//--- Gold on JustMarkets: tick 0.01, tick value 1.00 per lot, lot 0.01..100 step 0.01.
void CheckLot(const string name, const double balance, const double riskPct, const double sl,
              const double maxLot, const double expectLot)
  {
   double riskMoney = 0.0;
   string reason = "";
   const double lot = CRisk::CalcLotPure(balance, riskPct, sl, 0.01, 1.0, 0.01, 100.0, 0.01, maxLot, riskMoney, reason);
   Check(name, MathAbs(lot - expectLot) < 1e-9,
         StringFormat("-> lot %.2f (expect %.2f) risk %.2f %s", lot, expectLot, riskMoney, reason));
   if(lot > 0.0)
      Check(name + " within 2% cap", riskMoney <= balance * GS_HARD_MAX_RISK_PCT / 100.0 + 1e-9,
            StringFormat("risk %.2f of %.2f", riskMoney, balance));
  }

datetime T(const string s) { return StringToTime(s); }

void OnStart()
  {
   Print("==== GS_SelfTest: Risk ====");
   CheckLot("2000, 1%, SL 5.00",            2000.0, 1.0, 5.00, 0.10, 0.04);
   CheckLot("2000, 1%, SL 7.30 (round dn)", 2000.0, 1.0, 7.30, 0.10, 0.02);
   CheckLot("100, 1%, SL 5.00 -> skip",      100.0, 1.0, 5.00, 0.10, 0.00);
   CheckLot("2000, 5% capped to 2%",        2000.0, 5.0, 5.00, 0.10, 0.08);
   CheckLot("10000, 1%, MaxLot 0.05",      10000.0, 1.0, 5.00, 0.05, 0.05);
   CheckLot("2000, 1%, SL 0 -> invalid",    2000.0, 1.0, 0.00, 0.10, 0.00);

   Print("==== GS_SelfTest: Sessions ====");
   // Minimum SL distance = max(kAtr*ATR, kSpread*spread)
   Check("MinSL ATR wins (3.5,0.28)",   MathAbs(CRisk::MinSLDistance(3.5, 0.28, 0.5, 3.0) - 1.75) < 1e-9);
   Check("MinSL spread wins (1.0,0.50)", MathAbs(CRisk::MinSLDistance(1.0, 0.50, 0.5, 3.0) - 1.50) < 1e-9);
   Check("MinSL ATR off",               MathAbs(CRisk::MinSLDistance(3.5, 0.28, 0.0, 3.0) - 0.84) < 1e-9);
   Check("MinSL both off",              CRisk::MinSLDistance(3.5, 0.28, 0.0, 0.0) == 0.0);

   Check("ParseHHMM 07:30", CSessions::ParseHHMM("07:30") == 450);
   Check("ParseHHMM 00:00", CSessions::ParseHHMM("00:00") == 0);
   Check("ParseHHMM 25:00 invalid", CSessions::ParseHHMM("25:00") == -1);
   Check("ParseHHMM abc invalid", CSessions::ParseHHMM("abc") == -1);
   Check("ParseHHMM 7:5 invalid", CSessions::ParseHHMM("7:5") == -1);

   // 2026: DST from Sun 8 Mar 07:00 UTC to Sun 1 Nov 06:00 UTC.
   Check("US DST off 2026.03.08 06:59 UTC", !CSessions::IsUsDst(T("2026.03.08 06:59")));
   Check("US DST on  2026.03.08 07:00 UTC",  CSessions::IsUsDst(T("2026.03.08 07:00")));
   Check("US DST on  2026.11.01 05:59 UTC",  CSessions::IsUsDst(T("2026.11.01 05:59")));
   Check("US DST off 2026.11.01 06:00 UTC", !CSessions::IsUsDst(T("2026.11.01 06:00")));
   Check("US DST on  2026.07.01", CSessions::IsUsDst(T("2026.07.01 12:00")));
   Check("US DST off 2026.12.16", !CSessions::IsUsDst(T("2026.12.16 12:00")));

   // UK: BST from Sun 29 Mar 2026 01:00 UTC to Sun 25 Oct 2026 01:00 UTC (2025: 30 Mar - 26 Oct).
   Check("UK DST off 2026.03.29 00:59 UTC", !CSessions::IsUkDst(T("2026.03.29 00:59")));
   Check("UK DST on  2026.03.29 01:00 UTC",  CSessions::IsUkDst(T("2026.03.29 01:00")));
   Check("UK DST on  2026.10.25 00:59 UTC",  CSessions::IsUkDst(T("2026.10.25 00:59")));
   Check("UK DST off 2026.10.25 01:00 UTC", !CSessions::IsUkDst(T("2026.10.25 01:00")));
   Check("UK DST on  2025.03.30 12:00", CSessions::IsUkDst(T("2025.03.30 12:00")));
   Check("UK DST off 2025.10.26 12:00", !CSessions::IsUkDst(T("2025.10.26 12:00")));

   // ORB start: NY 09:30 = 13:30 GMT in summer, 14:30 GMT in winter; London 08:00 = 07:00 / 08:00 GMT.
   Check("ORB NY 09:30 July = 13:30 GMT",
         CSetupORB::StartGmtMinute(GS_ORB_NEWYORK, 570, T("2025.07.01 00:00")) == 810);
   Check("ORB NY 09:30 Jan = 14:30 GMT",
         CSetupORB::StartGmtMinute(GS_ORB_NEWYORK, 570, T("2026.01.15 00:00")) == 870);
   Check("ORB London 08:00 July = 07:00 GMT",
         CSetupORB::StartGmtMinute(GS_ORB_LONDON, 480, T("2025.07.01 00:00")) == 420);
   Check("ORB London 08:00 Jan = 08:00 GMT",
         CSetupORB::StartGmtMinute(GS_ORB_LONDON, 480, T("2026.01.15 00:00")) == 480);

   CSessions s;
   string err = "";
   const bool init = s.Init(2, true, "00:00", "06:00", "07:00", "10:00", "12:30", "15:30", err);
   Check("Sessions init", init, err);

   // Matches GS_BrokerInfo on JustMarkets-Demo6: server 05:09 = GMT 03:09 in December.
   Check("Offset winter = 2", s.OffsetHours(T("2026.12.16 05:09")) == 2);
   Check("Offset summer = 3", s.OffsetHours(T("2026.07.01 10:00")) == 3);
   Check("ToGMT winter", s.ToGMT(T("2026.12.16 05:09")) == T("2026.12.16 03:09"));
   Check("DayStart", s.DayStart(T("2026.12.16 17:45")) == T("2026.12.16 00:00"));

   string kz = "";
   Check("London KZ: server 09:30 winter (07:30 GMT)", s.InKillZone(T("2026.12.16 09:30"), kz) && kz == "London", kz);
   Check("No KZ: server 14:00 winter (12:00 GMT)", !s.InKillZone(T("2026.12.16 14:00"), kz), kz);
   Check("NY KZ: server 15:45 summer (12:45 GMT)", s.InKillZone(T("2026.07.01 15:45"), kz) && kz == "New York", kz);
   Check("NY KZ end exclusive: server 17:30 winter", !s.InKillZone(T("2026.12.16 17:30"), kz), kz);
   Check("Asia: server 05:00 winter (03:00 GMT)", s.InAsia(T("2026.12.16 05:00")));

   // Phase 2: GMT -> server, session windows on a server day
   Check("FromGMT winter", s.FromGMT(T("2026.12.18 13:30")) == T("2026.12.18 15:30"));
   Check("FromGMT summer", s.FromGMT(T("2026.07.02 12:30")) == T("2026.07.02 15:30"));
   Check("Asia start winter = server 02:00", s.ServerAt(T("2026.12.16 00:00"), s.AsiaStartMin()) == T("2026.12.16 02:00"));
   Check("Asia end summer = server 09:00", s.ServerAt(T("2026.07.01 00:00"), s.AsiaEndMin()) == T("2026.07.01 09:00"));
   Check("NY start winter = server 14:30", s.ServerAt(T("2026.12.16 00:00"), s.NYStartMin()) == T("2026.12.16 14:30"));

   // Phase 2: news.csv lines and the blackout window
   datetime ng = 0;
   string nc = "", ni = "", nt = "";
   Check("CSV line parsed", CNewsFilter::ParseCsvLine("2026.12.18 13:30,USD,High,Retail Sales m/m", ng, nc, ni, nt) &&
         ng == T("2026.12.18 13:30") && nc == "USD" && ni == "High" && nt == "Retail Sales m/m", nt);
   Check("CSV title with comma", CNewsFilter::ParseCsvLine("2026-12-18 13:30,USD,High,CPI, core m/m", ng, nc, ni, nt) &&
         nt == "CPI, core m/m", nt);
   Check("CSV header skipped", !CNewsFilter::ParseCsvLine("datetime_gmt,currency,impact,title", ng, nc, ni, nt));
   Check("CSV comment skipped", !CNewsFilter::ParseCsvLine("# note", ng, nc, ni, nt));
   const datetime ev = T("2026.12.18 15:30");
   Check("News window: 30 min before", CNewsFilter::InWindow(ev, T("2026.12.18 15:00"), 30, 30));
   Check("News window: 31 min before = clear", !CNewsFilter::InWindow(ev, T("2026.12.18 14:59"), 30, 30));
   Check("News window: 30 min after", CNewsFilter::InWindow(ev, T("2026.12.18 16:00"), 30, 30));
   Check("News window: 31 min after = clear", !CNewsFilter::InWindow(ev, T("2026.12.18 16:01"), 30, 30));

   PrintFormat("==== GS_SelfTest: %d PASS, %d FAIL ====", g_pass, g_fail);
   if(g_fail > 0)
      Alert("GS_SelfTest: " + IntegerToString(g_fail) + " FAIL - tengok tab Experts");
  }
//+------------------------------------------------------------------+
