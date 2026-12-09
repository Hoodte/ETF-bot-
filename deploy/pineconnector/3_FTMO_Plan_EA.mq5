//+------------------------------------------------------------------+
//|  FTMO_Plan_EA.mq5  v1.23                                         |
//|  Runs inside MT5 (same account as PineConnector):                |
//|   A) US/CA economic-news surprise strategy (6 instruments)       |
//|   B) Nasdaq lunch-RSI 1:3 strategy (replaces the Pine version)   |
//|   C) Account-wide FTMO safety: -2% daily stop, -8% overall brake,|
//|      half size below -5%                                         |
//|   + spread filter on news entries, trade log file, phone alerts  |
//|  The GOLD strategy stays on TradingView/PineConnector (it needs  |
//|  dollar-index, TIP and COT data that MT5 does not provide).      |
//+------------------------------------------------------------------+
//  NEWS RULES (frozen research, ETF-bot rounds 10b/11)
//   High-importance US/CA releases with actual + forecast. z = (actual - forecast) / std of that
//   event's past surprises (>= 10); sign flipped for "Unemployment Rate"/"Jobless Claims";
//   energy inventories ignored. |z| > 0.5 -> 5 min after release trade the surprise:
//   USD good: sell EURUSD, GBPUSD, AUDUSD, XAUUSD; buy USDJPY, USDCAD.  CAD good: sell USDCAD.
//   Same-minute releases are netted. Size: 1 daily-vol move = InpRiskPerUnit % equity per unit.
//   Stop 0.4 daily-vol, break-even at +1R, close after 60 min.
//  NASDAQ RULES (backtest-bot nas100_m15 pattern + round-11 exit)
//   M15 bar that STARTS 11:30-13:29 New York closes with RSI(14) > 70 -> buy at market.
//   Stop 1 x ATR(14), target 3 x ATR(14) of the signal bar. One trade per NY day. Flat at 15:55 NY.
//   Risk InpNasRiskPct % of equity per trade.
//  v1.13 SHADOW MODE: logs what 3 candidate exit ideas would have done.
//  v1.14 GOLD macro composite runs inside the EA (replaces the TradingView/PineConnector gold alerts),
//        Nasdaq improvements behind InpNasImprove (default OFF), optional stop at challenge target.
//        Safety fix: equity 0 while (re)connecting is ignored (it used to trigger the brake + zero divide);
//        brake / gold / weekly memory is kept per account login.
//  v1.15 START-OF-MONTH NASDAQ (strategy E, research 2026-12-06): during the first 5 New York trading days
//        of each month, an H1 bar that closes with RSI(14) > 65 -> buy US100 at market. Stop 2 x ATR(14),
//        target 4 x ATR(14) of that H1 bar, risk InpSomRiskPct (0.5%). One position at a time; it may be held past
//        the 5-day window until stop or target. Half-size rule now starts at -4% (was -5%).
//  v1.16 BRENT TREND (G): long UKOIL while its daily close is above the 100-day average; size = InpOilMult x
//        (10% / 60-day volatility) of equity, capped at 3x. Checked once a day; exits when the close drops below.
//        S&P PRE-HOLIDAY (H): buy US500 at 15:50 NY on the trading day before the last session ahead of a US market
//        holiday, sell at 15:50 NY (12:50 on half days) on that last session. Size = InpPreHolMult x equity (notional).
//  v1.17 NASDAQ AFTERNOON (I): M15 bar starting 13:30-15:29 New York closes with RSI(14) > 65 -> buy US100.
//        Stop 1.5 x ATR(14), target 3 x ATR(14), risk InpAftRiskPct (0.5%). One trade per NY day. NOT closed at the
//        end of the day: held (overnight/weekend if needed) until stop or target - the edge needs the overnight hold.
//  v1.18 JAPAN DIP-BUY (J): daily closes taken at the Tokyo cash close (15:00 JST = H1 bar 05:00 UTC). If the last
//        close is above its 100-day average and RSI(3) < 15 -> buy JP225 at the next Tokyo open (~09:00 JST), size
//        InpJpMult x equity notional. Exit at the next Tokyo open after a close above the 5-day average, or after 10 sessions.
//  v1.19 BIG-TECH REGIME (K): at 15:50 NY, count how many of AAPL/MSFT/GOOG/AMZN/META trade above their close
//        20 sessions ago. 4 or 5 -> hold US100 long (InpTechMult x equity notional), otherwise flat. Re-checked daily.
//        If the stock symbols are missing on the account, this part switches itself off (the rest keeps running).
//        DIP-BUY GERMANY + GOLD (L): same rule family as Japan: last session close above its 100-day average and
//        RSI(2) < 20 -> buy at the next session open (GER40 09:00 Berlin, gold at the new daily bar), size
//        InpDipMult x equity notional; exit at the next open after a close above the 5-day average or after 10 sessions.
//  v1.20 VIX BRAKE: every new trade is sized at half when yesterday's VIX close was above InpVixHigh (30).
//        BITCOIN DIP-BUY (M): last daily close above its 50-day average and RSI(2) < 10 -> buy BTCUSD at the new
//        daily bar, InpBtcMult x equity notional; exit at the next daily open after a close above the 5-day average or
//        after 10 days.
//  v1.21 GOLD TURN-OF-MONTH (N): at the start of the daily bar of the last weekday of each month, buy XAUUSD
//        (InpGoldTomMult x equity notional) and hold through the first 5 weekdays of the new month; close at the start
//        of the 6th weekday's daily bar.
//  v1.22 BIG-TECH STOCKS (O), checked at 15:50 NY on stock CFDs (AAPL MSFT GOOG AMZN META NVDA AMD INTC TSLA NFLX):
//        EARNINGS DRIFT: today's open gapped > InpDriftGap % from yesterday's close on > InpDriftVolMult x the 20-day
//        average (tick) volume -> trade in the direction of today's move (buy if up, sell if down), InpDriftMult x
//        equity notional, close after InpDriftHold sessions. Max InpDriftMax open.
//        STOCK DIPS: close above the 200-day average and RSI(2) < InpStkDipRsi -> buy InpStkDipMult x equity notional;
//        close when price is above the 5-day average or after 10 sessions. Max InpStkDipMax open.
//        Both share a cap on total stock exposure (InpStockCapPct % of equity) because stock CFDs use 1:1 margin on a
//        Swing account. MARGIN CHECK: every notional-sized trade (all dip/trend/regime parts) is shrunk or skipped so
//        free margin stays above InpMinFreeMarginPct % of equity. Missing stock symbols are skipped (warning in log).
//  v1.23 SIZE SCALE: InpSizeScale multiplies EVERY trade's size (0.75 = 3/4 size for a challenge, 1.0 once funded).
//        Defaults switched to the 7 strongest parts (Nasdaq lunch + afternoon, news, gold macro, big-tech regime,
//        big-tech stocks, Bitcoin dips). The other 7 are OFF by default and can be switched back on in Inputs.
//  DATA: live/demo = MT5 economic calendar; Strategy Tester = news_events.csv (MQL5\Files).
//+------------------------------------------------------------------+
#property copyright "ETF-bot research"
#property version   "1.23"
#property tester_file "news_events.csv"
#include <Trade\Trade.mqh>

input group "Symbols (FTMO names)"
input string InpEURUSD = "EURUSD";
input string InpGBPUSD = "GBPUSD";
input string InpAUDUSD = "AUDUSD";
input string InpUSDJPY = "USDJPY";
input string InpUSDCAD = "USDCAD";
input string InpXAUUSD = "XAUUSD";        // leave blank to stop news trades on gold
input string InpUS100  = "US100.cash";
input string InpUKOIL  = "UKOIL.cash";
input string InpUS500  = "US500.cash";
input string InpJP225  = "JP225.cash";
input string InpGER40  = "GER40.cash";
input string InpBTC    = "BTCUSD";

input group "A) News strategy"
input bool   InpTradeNews     = true;
input double InpRiskPerUnit   = 0.15;     // % of equity lost on a 1-daily-vol move, per unit
input double InpZThreshold    = 0.5;
input int    InpDelayMinutes  = 5;
input int    InpHoldMinutes   = 60;
input double InpStopDvol      = 0.4;      // stop distance in daily-vol units (break-even at +1R)
input int    InpMinHistory    = 10;
input double InpMaxSpreadMult = 2.5;      // skip a news trade if spread > this x normal spread
input bool   InpUseCsv        = false;    // force CSV events (always used in the Strategy Tester)
input string InpCsvFile       = "news_events.csv";
input int    InpCalCheckDays  = 14;       // at start-up, list the last N days of releases the EA can see (0 = off)
input bool   InpPushReleases  = true;     // phone notification for every release the EA reads (traded or not)
input bool   InpUseTVCalendar = true;     // read TradingView's calendar (same source as the backtest). Allow WebRequest for https://economic-calendar.tradingview.com
input long   InpMagicNews     = 26110510;

input group "B) Nasdaq lunch-RSI (do NOT also run the Pine Nasdaq script)"
input bool   InpTradeNasdaq   = true;
input double InpNasRiskPct    = 1.1;      // % of equity risked per trade (stop hit)
input double InpNasStopAtr    = 1.0;
input double InpNasTgtAtr     = 3.0;
input double InpNasRsiLevel   = 70.0;
input long   InpMagicNas      = 26110511;

input group "C) FTMO safety (whole account)"
input bool   InpGuardOn       = true;
input double InpDayStopPct    = 2.0;      // close everything after this daily loss %
input double InpBrakePct      = 8.0;      // stop ALL trading if equity falls this % below start balance
input double InpHalfBelowPct  = 4.0;       // half size when equity is this % below start balance
input double InpStartBalance  = 100000;
input double InpSizeScale     = 0.75;     // v1.23: x every trade size (0.75 for a challenge, 1.0 when funded)
input bool   InpGuardAll      = true;     // guard closes ALL positions (incl. PineConnector gold)
input bool   InpResetBrake    = false;    // set true once to clear a triggered brake
input bool   InpSkipGoldIfNetting = true;

input group "D) Gold macro composite (do NOT also run the TradingView/PineConnector gold alerts)"
input bool   InpTradeGold     = true;     // needs WebRequest for https://query1.finance.yahoo.com and https://publicreporting.cftc.gov
input double InpGoldMult      = 0.75;     // plan size multiplier (as in the research plan)
input double InpGoldTgtVol    = 0.10;     // target volatility
input double InpGoldCap       = 1.5;      // max volatility scale
input double InpGoldStopPct   = 5.0;      // stop % below entry
input double InpGoldTrailPct  = 10.0;     // trailing stop % below the highest price since entry (0 = off)
input bool   InpGoldStatusPush = true;    // daily phone message with the 3 votes (compare with TradingView)
input long   InpMagicGold     = 26110512;

input group "F) Start-of-month Nasdaq (v1.15)"
input bool   InpTradeSom      = false;
input double InpSomRiskPct    = 0.5;      // % of equity risked per trade (stop hit)
input double InpSomRsiLevel   = 65.0;
input int    InpSomDays       = 5;        // first N New York trading days of the month
input double InpSomStopAtr    = 2.0;
input double InpSomTgtAtr     = 4.0;
input long   InpMagicSom      = 26110513;

input group "G) Brent trend (v1.16)"
input bool   InpTradeOil      = false;
input double InpOilMult       = 0.3;      // plan size multiplier on a 10%-volatility position
input int    InpOilSma        = 100;
input long   InpMagicOil      = 26110514;

input group "H) S&P pre-holiday (v1.16)"
input bool   InpTradePreHol   = false;
input double InpPreHolMult    = 1.0;      // position notional as a multiple of equity
input long   InpMagicPreHol   = 26110515;

input group "I) Nasdaq afternoon (v1.17)"
input bool   InpTradeAft      = true;
input double InpAftRiskPct    = 0.5;      // % of equity risked per trade (stop hit)
input double InpAftRsiLevel   = 65.0;
input double InpAftStopAtr    = 1.5;
input double InpAftTgtAtr     = 3.0;
input long   InpMagicAft      = 26110516;

input group "J) Japan 225 dip-buy (v1.18)"
input bool   InpTradeJp       = false;
input double InpJpMult        = 1.0;      // position notional as a multiple of equity
input int    InpJpSma         = 100;
input int    InpJpRsiLen      = 3;
input double InpJpRsiBelow    = 15.0;
input int    InpJpMaxSessions = 10;
input long   InpMagicJp       = 26110517;

input group "K) Big-tech regime on US100 (v1.19)"
input bool   InpTradeTech     = true;
input double InpTechMult      = 0.5;      // US100 notional as a multiple of equity while 4+/5 stocks are up
input string InpTechStocks    = "AAPL,MSFT,GOOG,AMZN,META";   // FTMO stock CFD names (check Market Watch)
input int    InpTechLookback  = 20;
input int    InpTechNeed      = 4;
input long   InpMagicTech     = 26110518;

input group "L) Dip-buy Germany 40 + gold (v1.19)"
input bool   InpTradeDipGer   = false;
input bool   InpTradeDipGold  = false;
input double InpDipMult       = 0.5;      // notional as a multiple of equity
input long   InpMagicDipGer   = 26110519;
input long   InpMagicDipGold  = 26110520;

input group "M) VIX brake + Bitcoin dip-buy (v1.20)"
input bool   InpVixBrake      = true;
input double InpVixHigh       = 30.0;     // halve new trades when yesterday's VIX close is above this
input bool   InpTradeBtc      = true;
input double InpBtcMult       = 0.25;     // notional as a multiple of equity
input long   InpMagicBtc      = 26110521;

input group "N) Gold turn-of-month (v1.21)"
input bool   InpTradeGoldTom  = false;
input double InpGoldTomMult   = 0.5;      // notional as a multiple of equity
input int    InpGoldTomDays   = 5;        // weekdays held into the new month
input long   InpMagicGoldTom  = 26110522;

input group "O) Big-tech stocks: earnings drift + dips (v1.22)"
input string InpStockSyms     = "AAPL,MSFT,GOOG,AMZN,META,NVDA,AMD,INTC,TSLA,NFLX";   // FTMO stock CFD names
input bool   InpTradeDrift    = true;
input double InpDriftMult     = 0.15;     // notional per trade as a multiple of equity
input double InpDriftGap      = 4.0;      // % gap from yesterday's close to today's open
input double InpDriftVolMult  = 2.5;      // today's volume vs 20-day average
input int    InpDriftHold     = 20;       // sessions held
input int    InpDriftMax      = 3;        // max open drift trades
input bool   InpTradeStkDip   = true;
input double InpStkDipMult    = 0.10;     // notional per trade as a multiple of equity
input double InpStkDipRsi     = 10.0;     // RSI(2) below this
input int    InpStkDipSma     = 200;      // and close above this daily average
input int    InpStkDipMax     = 3;        // max open stock-dip trades
input double InpStockCapPct   = 40.0;     // max total stock exposure, % of equity (stock CFDs are 1:1 margin on Swing)
input double InpMinFreeMarginPct = 20.0;  // never let a new notional-sized trade leave free margin below this % of equity
input long   InpMagicDrift    = 26110523;
input long   InpMagicStkDip   = 26110524;

input group "E) Improvements"
input bool   InpNasImprove    = false;    // Nasdaq: smart exit + weak-trade trail + weekly +2R stop (OFF until shadow results confirm)
input bool   InpStopAtTarget  = false;    // challenge: stop all trading once equity reaches the target
input double InpTargetPct     = 10.0;     // challenge target % above start balance

input group "Alerts & log"
input bool   InpPush          = true;     // MT5 push notifications (set your MetaQuotes ID in MT5 options)
input string InpLogFile       = "ftmo_plan_log.csv";
input bool   InpShadow        = true;     // v1.13: record what the candidate exit ideas would have done (no trading effect)
input string InpShadowFile    = "ftmo_shadow.csv";

input group "Time"
input int    InpServerGMT     = -100;     // -100 = auto (GMT+2, +3 in US summer time, FTMO style)

CTrade trade;
string g_syms[6];
int    g_orient[6];
bool   g_skip[6];
double g_spreadEma[6];
datetime g_dayStart = 0;
double g_dayStartEq = 0;
bool   g_locked = false;
bool   g_brake = false;
string BRAKE_GV = "FTMOPLAN_BRAKE";
string   GOLD_EVAL_GV = "FTMOPLAN_GOLD_EVAL", GOLD_ARMED_GV = "FTMOPLAN_GOLD_ARMED";
int    g_hRsiH1 = INVALID_HANDLE, g_hAtrH1 = INVALID_HANDLE;
datetime g_lastSomBar = 0;
int g_oilDay = 0, g_preHolDay = 0, g_aftTradedDay = 0;
datetime g_lastAftBar = 0;
int g_jpDay = 0, g_techDay = 0, g_gerDay = 0, g_xauDipDay = 0;
bool g_techOk = true, g_vixHigh = false;
datetime g_vixChecked = 0;
int g_btcDay = 0, g_gtomDay = 0;
string g_techSyms[];
string g_stkSyms[];
int g_stkDay = 0;
int NYSE_HOL[] = {20260101,20260119,20260216,20260403,20260525,20260619,20260703,20260907,20261126,20261225,20270101,20270118,20270215,20270326,20270531,20270618,20270705,20270906,20271125,20271224,20280117,20280221,20280414,20280529,20280619,20280704,20280904,20281123,20281225,20290101,20290115,20290219,20290330,20290528,20290619,20290704,20290903,20291122,20291225,20300101,20300121,20300218,20300419,20300527,20300619,20300704,20300902,20301128,20301225};
string NAS_WK_GV = "FTMOPLAN_NAS_WEEK", NAS_WR_GV = "FTMOPLAN_NAS_WEEKR";

struct NewsPos { ulong ticket; string sym; datetime opened; double entry; double risk; int dir; bool be; };
NewsPos g_pos[];
datetime g_evTime[]; string g_evCur[]; double g_evZ[]; int g_evNext = 0;
datetime g_done[];
datetime g_tvDone[]; datetime g_tvLastPoll = 0; bool g_tvWarned = false;
// v1.12: surprise scale per release = std of (actual - forecast) over TradingView history 2015-2026 (same as the backtest)
string g_sdKey[] = {
   "CA|GDP Growth Rate Annualized",
   "CA|Inflation Rate YoY",
   "CA|Interest Rate",
   "CA|Ivey PMI s.a",
   "CA|Unemployment Rate",
   "US|Building Permits Prel",
   "US|Core Inflation Rate MoM",
   "US|Core Inflation Rate YoY",
   "US|Core PCE Price Index MoM",
   "US|Durable Goods Orders MoM",
   "US|Existing Home Sales",
   "US|GDP Growth Rate QoQ 2nd Est",
   "US|GDP Growth Rate QoQ Adv",
   "US|GDP Growth Rate QoQ Final",
   "US|Housing Starts",
   "US|ISM Manufacturing PMI",
   "US|ISM Services PMI",
   "US|Inflation Rate MoM",
   "US|Inflation Rate YoY",
   "US|JOLTs Job Openings",
   "US|Michigan Consumer Sentiment Prel",
   "US|Non Farm Payrolls",
   "US|PPI MoM",
   "US|Personal Income MoM",
   "US|Personal Spending MoM",
   "US|Retail Sales MoM",
   "US|Unemployment Rate"
};
double g_sdVal[] = { 2.28602, 0.197584, 0.083595, 5.58455, 0.434832, 0.0658545, 0.118319, 0.145804, 0.0680259, 2.05706, 0.143428, 0.255469, 0.887378, 0.21857, 0.0851814, 1.43448, 2.0732, 0.119649, 0.139459, 0.48094, 3.57679, 1670.4, 0.261461, 1.57016, 0.343479, 1.3097, 0.734341 };


int g_hRsi = INVALID_HANDLE, g_hAtr = INVALID_HANDLE;
datetime g_lastNasBar = 0;
int g_nasTradedDay = -1;
bool   g_nasSmartClose = false;   // v1.14 improvements: set by the shadow model, acted on in NasdaqStep
double g_nasNewSL = 0;

//+------------------------------------------------------------------+
//  time helpers
datetime NthSunday(int y, int m, int n)
  {
   datetime first = StringToTime(StringFormat("%04d.%02d.01 00:00", y, m));
   MqlDateTime d; TimeToStruct(first, d);
   int day = 1 + (7 - d.day_of_week) % 7 + 7 * (n - 1);
   return StringToTime(StringFormat("%04d.%02d.%02d 00:00", y, m, day));
  }
bool IsUSDST(datetime utc)
  {
   MqlDateTime d; TimeToStruct(utc, d);
   datetime s = NthSunday(d.year, 3, 2) + 7 * 3600;
   datetime e = NthSunday(d.year, 11, 1) + 6 * 3600;
   return (utc >= s && utc < e);
  }
int ServerOffsetHours(datetime utc)
  {
   if(InpServerGMT != -100) return InpServerGMT;
   return 2 + (IsUSDST(utc) ? 1 : 0);
  }
datetime ServerToUTC(datetime srv) { return srv - ServerOffsetHours(srv - 2 * 3600) * 3600; }
datetime UTCToNY(datetime utc)     { return utc - (IsUSDST(utc) ? 4 : 5) * 3600; }
int NYMinutes(datetime srv)  { MqlDateTime d; TimeToStruct(UTCToNY(ServerToUTC(srv)), d); return d.hour * 60 + d.min; }
int NYDayKey(datetime srv)   { MqlDateTime d; TimeToStruct(UTCToNY(ServerToUTC(srv)), d); return d.year * 10000 + d.mon * 100 + d.day; }

//+------------------------------------------------------------------+
//  log + alerts
void LogLine(string line)
  {
   int h = FileOpen(InpLogFile, FILE_READ | FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_SHARE_READ);
   if(h == INVALID_HANDLE) return;
   if(FileSize(h) == 0) FileWriteString(h, "server_time,event,strategy,symbol,dir,lots,intended_price,fill_price,spread_points,detail\r\n");
   FileSeek(h, 0, SEEK_END);
   FileWriteString(h, TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS) + "," + line + "\r\n");
   FileClose(h);
  }
void Notify(string msg)
  {
   Print(msg);
   if(InpPush && !(bool)MQLInfoInteger(MQL_TESTER)) SendNotification("FTMO plan: " + msg);
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   g_syms[0] = InpEURUSD; g_orient[0] = -1;
   g_syms[1] = InpGBPUSD; g_orient[1] = -1;
   g_syms[2] = InpAUDUSD; g_orient[2] = -1;
   g_syms[3] = InpUSDJPY; g_orient[3] = +1;
   g_syms[4] = InpUSDCAD; g_orient[4] = +1;
   g_syms[5] = InpXAUUSD; g_orient[5] = -1;
   bool netting = (AccountInfoInteger(ACCOUNT_MARGIN_MODE) != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);
   for(int i = 0; i < 6; i++)
     {
      g_skip[i] = (g_syms[i] == "");
      if(!g_skip[i] && !SymbolSelect(g_syms[i], true))
        { PrintFormat("WARNING: symbol %s not found - skipped", g_syms[i]); g_skip[i] = true; }
      g_spreadEma[i] = g_skip[i] ? 0 : (double)SymbolInfoInteger(g_syms[i], SYMBOL_SPREAD);
     }
   if(netting)
     {
      Print("WARNING: NETTING account - positions on the same symbol merge. Use a HEDGING account for this plan.");
      if(InpSkipGoldIfNetting) { g_skip[5] = true; Print("Gold news trades disabled so they can't merge with the gold strategy."); }
     }
   if(InpTradeNasdaq)
     {
      if(!SymbolSelect(InpUS100, true)) { PrintFormat("ERROR: %s not found", InpUS100); return INIT_FAILED; }
      g_hRsi = iRSI(InpUS100, PERIOD_M15, 14, PRICE_CLOSE);
      g_hAtr = iATR(InpUS100, PERIOD_M15, 14);
      if(g_hRsi == INVALID_HANDLE || g_hAtr == INVALID_HANDLE) { Print("ERROR: indicator handles"); return INIT_FAILED; }
     }
   if(InpTradeAft && !InpTradeNasdaq)
     {
      if(!SymbolSelect(InpUS100, true)) { PrintFormat("ERROR: %s not found", InpUS100); return INIT_FAILED; }
      g_hRsi = iRSI(InpUS100, PERIOD_M15, 14, PRICE_CLOSE);
      g_hAtr = iATR(InpUS100, PERIOD_M15, 14);
      if(g_hRsi == INVALID_HANDLE || g_hAtr == INVALID_HANDLE) { Print("ERROR: indicator handles"); return INIT_FAILED; }
     }
   if(InpTradeSom)
     {
      if(!SymbolSelect(InpUS100, true)) { PrintFormat("ERROR: %s not found", InpUS100); return INIT_FAILED; }
      g_hRsiH1 = iRSI(InpUS100, PERIOD_H1, 14, PRICE_CLOSE);
      g_hAtrH1 = iATR(InpUS100, PERIOD_H1, 14);
      if(g_hRsiH1 == INVALID_HANDLE || g_hAtrH1 == INVALID_HANDLE) { Print("ERROR: H1 indicator handles"); return INIT_FAILED; }
     }
   if(InpTradeOil && !SymbolSelect(InpUKOIL, true)) { PrintFormat("ERROR: %s not found (set InpUKOIL or turn InpTradeOil off)", InpUKOIL); return INIT_FAILED; }
   if(InpTradeTech)
     {
      int k = StringSplit(InpTechStocks, ',', g_techSyms);
      for(int i = 0; i < k; i++)
        {
         StringTrimLeft(g_techSyms[i]); StringTrimRight(g_techSyms[i]);
         if(!SymbolSelect(g_techSyms[i], true)) { g_techOk = false; PrintFormat("WARNING: stock %s not found - big-tech regime part switched OFF (fix InpTechStocks)", g_techSyms[i]); }
        }
      if(k != 5) { g_techOk = false; Print("WARNING: InpTechStocks needs 5 symbols - big-tech regime part switched OFF"); }
      if(g_techOk && !SymbolSelect(InpUS100, true)) g_techOk = false;
     }
   if(InpTradeDrift || InpTradeStkDip)
     {
      string raw[]; int k = StringSplit(InpStockSyms, ',', raw);
      for(int i = 0; i < k; i++)
        {
         StringTrimLeft(raw[i]); StringTrimRight(raw[i]);
         if(StringLen(raw[i]) == 0) continue;
         if(!SymbolSelect(raw[i], true)) { PrintFormat("WARNING: stock %s not found - skipped by drift/dips (fix InpStockSyms)", raw[i]); continue; }
         int n = ArraySize(g_stkSyms); ArrayResize(g_stkSyms, n + 1); g_stkSyms[n] = raw[i];
        }
      PrintFormat("Big-tech stocks (drift + dips): %d symbols ready", ArraySize(g_stkSyms));
     }
   if(InpTradeBtc && !SymbolSelect(InpBTC, true)) { PrintFormat("ERROR: %s not found (set InpBTC or turn InpTradeBtc off)", InpBTC); return INIT_FAILED; }
   if(InpTradeDipGer && !SymbolSelect(InpGER40, true)) { PrintFormat("ERROR: %s not found (set InpGER40 or turn InpTradeDipGer off)", InpGER40); return INIT_FAILED; }
   if(InpTradeJp && !SymbolSelect(InpJP225, true)) { PrintFormat("ERROR: %s not found (set InpJP225 or turn InpTradeJp off)", InpJP225); return INIT_FAILED; }
   if(InpTradePreHol && !SymbolSelect(InpUS500, true)) { PrintFormat("ERROR: %s not found (set InpUS500 or turn InpTradePreHol off)", InpUS500); return INIT_FAILED; }
   if(InpTradeGold && !SymbolSelect(InpXAUUSD, true)) { PrintFormat("ERROR: %s not found", InpXAUUSD); return INIT_FAILED; }
   string acct = IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN));
   BRAKE_GV = "FTMOPLAN_BRAKE_" + acct;
   GOLD_EVAL_GV = "FTMOPLAN_GOLD_EVAL_" + acct; GOLD_ARMED_GV = "FTMOPLAN_GOLD_ARMED_" + acct;
   NAS_WK_GV = "FTMOPLAN_NAS_WEEK_" + acct;     NAS_WR_GV = "FTMOPLAN_NAS_WEEKR_" + acct;
   if(InpResetBrake) GlobalVariableDel(BRAKE_GV);
   g_brake = GlobalVariableCheck(BRAKE_GV) && !(bool)MQLInfoInteger(MQL_TESTER);
   if(g_brake) Notify("overall loss brake is ACTIVE - no trading (set InpResetBrake=true to clear)");
   if(InpTradeNews && UseCsv() && !LoadCsv())
     {
      Print("ERROR: could not read ", InpCsvFile, " (put it in MQL5\\Files)");
      return INIT_FAILED;
     }
   EventSetTimer(5);
   ResetDay();
   Notify(StringFormat("EA v1.23 started. size x%.2f, start %.0f. news=%s nasdaq=%s gold=%s improve=%s guard=%s account=%s", InpSizeScale, InpStartBalance, InpTradeNews ? "on" : "off",
                       InpTradeNasdaq ? "on" : "off", InpTradeGold ? "on" : "off", InpNasImprove ? "ON" : "off",
                       InpGuardOn ? "on" : "off", netting ? "NETTING" : "hedging"));
   if(InpTradeGold) GoldEvaluate(false);      // show today's 3 votes (no trading at start-up)
   if(InpTradeNews && !UseCsv() && InpCalCheckDays > 0)
     {
      CalendarReport(InpCalCheckDays);
      if(InpUseTVCalendar) TVReport(InpCalCheckDays);
     }
   return INIT_SUCCEEDED;
  }
// v1.12 diagnostic: list recent high-impact USD/CAD releases with MT5's actual, forecast and our z-score
void CalendarReport(int days)
  {
   datetime now = TimeTradeServer(); string curs[2] = {"USD", "CAD"};
   int seen = 0, big = 0; string summary = "";
   for(int c = 0; c < 2; c++)
     {
      MqlCalendarValue vals[];
      int n = CalendarValueHistory(vals, now - days * 86400, now, NULL, curs[c]);
      if(n < 0) { PrintFormat("CALCHECK: CalendarValueHistory failed for %s, error %d", curs[c], GetLastError()); continue; }
      for(int i = 0; i < n; i++)
        {
         MqlCalendarEvent ev;
         if(!CalendarEventById(vals[i].event_id, ev)) continue;
         if(ev.importance != CALENDAR_IMPORTANCE_HIGH || Excluded(ev.name)) continue;
         bool ha = vals[i].HasActualValue(), hf = vals[i].HasForecastValue();
         double z = (ha && hf) ? SurpriseZ(vals[i], ev) : 0.0;
         seen++; if(MathAbs(z) > InpZThreshold) big++;
         PrintFormat("CALCHECK %s %s | %s | actual=%s forecast=%s z=%.2f%s", curs[c], TimeToString(vals[i].time), ev.name,
                     ha ? DoubleToString(vals[i].GetActualValue(), 3) : "none", hf ? DoubleToString(vals[i].GetForecastValue(), 3) : "none",
                     z, MathAbs(z) > InpZThreshold ? "  <-- would trade" : "");
         if(StringFind(ev.name, "CPI") >= 0 && StringLen(summary) < 150)
            summary += StringFormat(" %s a%s f%s z%.1f;", ev.name, ha ? DoubleToString(vals[i].GetActualValue(), 1) : "-",
                                    hf ? DoubleToString(vals[i].GetForecastValue(), 1) : "-", z);
        }
     }
   Notify(StringFormat("Calendar check %dd: %d high-impact releases seen, %d above z %.1f.%s", days, seen, big, InpZThreshold, summary));
  }
void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(g_hRsi != INVALID_HANDLE) IndicatorRelease(g_hRsi);
   if(g_hAtr != INVALID_HANDLE) IndicatorRelease(g_hAtr);
  }
bool UseCsv() { return (InpUseCsv || (bool)MQLInfoInteger(MQL_TESTER)); }

bool LoadCsv()
  {
   int h = FileOpen(InpCsvFile, FILE_READ | FILE_CSV | FILE_ANSI, ',');
   if(h == INVALID_HANDLE) return false;
   int n = 0;
   for(int k = 0; k < 4 && !FileIsEnding(h); k++) FileReadString(h);
   while(!FileIsEnding(h))
     {
      string ts = FileReadString(h);
      if(ts == "") break;
      string cur = FileReadString(h);
      double z = StringToDouble(FileReadString(h));
      FileReadString(h);
      datetime utc = StringToTime(ts);
      ArrayResize(g_evTime, n + 1); ArrayResize(g_evCur, n + 1); ArrayResize(g_evZ, n + 1);
      g_evTime[n] = utc + ServerOffsetHours(utc) * 3600;
      g_evCur[n] = cur; g_evZ[n] = z; n++;
     }
   FileClose(h);
   PrintFormat("Loaded %d news events from %s", n, InpCsvFile);
   return (n > 0);
  }

//+------------------------------------------------------------------+
void OnTick()  { Step(); }
void OnTimer() { Step(); }

bool AccountReady()
  {
   return TerminalInfoInteger(TERMINAL_CONNECTED) && AccountInfoDouble(ACCOUNT_EQUITY) > 0 && AccountInfoDouble(ACCOUNT_BALANCE) > 0;
  }
void Step()
  {
   if(!AccountReady()) return;                       // reconnecting: equity can read 0 - never act on that
   Guard();
   UpdateSpreads();
   ManagePositions();
   if(g_locked || g_brake) return;
   if(InpStopAtTarget && AccountInfoDouble(ACCOUNT_EQUITY) >= InpStartBalance * (1.0 + InpTargetPct / 100.0))
     {
      static bool told = false;
      CloseAll();
      if(!told) { Notify(StringFormat("CHALLENGE TARGET reached (+%.1f%%) - all positions closed, trading stopped", InpTargetPct)); told = true; }
      return;
     }
   if(InpTradeGold) GoldStep();
   if(InpTradeNews) { if(UseCsv()) ProcessCsv(); else if(InpUseTVCalendar) ProcessTV(); else ProcessCalendar(); }
   if(InpTradeNasdaq) NasdaqStep();
   if(InpTradeSom) SomStep();
   if(InpTradeOil) OilStep();
   if(InpTradePreHol) PreHolStep();
   if(InpTradeAft) AftStep();
   if(InpVixBrake) UpdateVix();
   if(InpTradeJp) JpStep();
   if(InpTradeTech && g_techOk) TechStep();
   if(InpTradeDipGer) GerDipStep();
   if(InpTradeDipGold) GoldDipStep();
   if(InpTradeBtc) BtcDipStep();
   if(InpTradeGoldTom) GoldTomStep();
   if((InpTradeDrift || InpTradeStkDip) && ArraySize(g_stkSyms) > 0) StocksStep();
  }

//+------------------------------------------------------------------+
//  C) safety
void ResetDay()
  {
   MqlDateTime d; TimeToStruct(TimeCurrent(), d);
   d.hour = 0; d.min = 0; d.sec = 0;
   g_dayStart = StructToTime(d);
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq > 0) g_dayStartEq = eq;
   g_locked = false;
  }
void Guard()
  {
   if(!InpGuardOn || !AccountReady()) return;
   if(TimeCurrent() >= g_dayStart + 86400 || g_dayStartEq <= 0) ResetDay();
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq <= 0 || g_dayStartEq <= 0) return;
   if(!g_brake && eq <= InpStartBalance * (1.0 - InpBrakePct / 100.0))
     {
      g_brake = true;
      if(!(bool)MQLInfoInteger(MQL_TESTER)) GlobalVariableSet(BRAKE_GV, 1);
      Notify(StringFormat("OVERALL BRAKE: equity %.0f is %.1f%% below start - all trading stopped", eq, InpBrakePct));
      LogLine("brake,ALL,,,,,,," + DoubleToString(eq, 2));
     }
   if(!g_locked && eq <= g_dayStartEq * (1.0 - InpDayStopPct / 100.0))
     {
      g_locked = true;
      Notify(StringFormat("DAILY STOP: day loss %.2f%% - closing all positions until tomorrow", (eq / g_dayStartEq - 1) * 100));
      LogLine("daily_stop,ALL,,,,,,," + DoubleToString(eq, 2));
     }
   if(g_locked || g_brake) CloseAll();
  }
void CloseAll()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      long mg = PositionGetInteger(POSITION_MAGIC);
      if(!InpGuardAll && mg != InpMagicNews && mg != InpMagicNas && mg != InpMagicGold && mg != InpMagicSom && mg != InpMagicOil && mg != InpMagicPreHol && mg != InpMagicAft && mg != InpMagicJp && mg != InpMagicTech && mg != InpMagicDipGer && mg != InpMagicDipGold && mg != InpMagicBtc && mg != InpMagicGoldTom && mg != InpMagicDrift && mg != InpMagicStkDip) continue;
      trade.PositionClose(t);
     }
   ArrayResize(g_pos, 0);
  }
double SizeMult()
  {
   double m = InpSizeScale * ((AccountInfoDouble(ACCOUNT_EQUITY) < InpStartBalance * (1.0 - InpHalfBelowPct / 100.0)) ? 0.5 : 1.0);
   if(InpVixBrake && g_vixHigh) m *= 0.5;
   return m;
  }

//+------------------------------------------------------------------+
//  spread tracking (normal spread = slow average, ignoring spikes)
void UpdateSpreads()
  {
   for(int i = 0; i < 6; i++)
     {
      if(g_skip[i]) continue;
      double s = (double)SymbolInfoInteger(g_syms[i], SYMBOL_SPREAD);
      if(s <= 0) continue;
      if(g_spreadEma[i] <= 0) { g_spreadEma[i] = s; continue; }
      if(s < 3.0 * g_spreadEma[i]) g_spreadEma[i] += (s - g_spreadEma[i]) / 2000.0;
     }
  }

//+------------------------------------------------------------------+
//  A) news
double DailyVol(string sym)
  {
   double c[];
   if(CopyClose(sym, PERIOD_D1, 1, 21, c) < 21) return 0.0;
   double r[20], m = 0;
   for(int i = 1; i < 21; i++) { r[i - 1] = c[i] / c[i - 1] - 1.0; m += r[i - 1]; }
   m /= 20.0;
   double v = 0;
   for(int i = 0; i < 20; i++) v += (r[i] - m) * (r[i] - m);
   return MathSqrt(v / 19.0);
  }
double NormLots(string sym, double lots)
  {
   double step = SymbolInfoDouble(sym, SYMBOL_VOLUME_STEP);
   double vmin = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
   double vmax = SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX);
   if(step <= 0) return 0.0;
   lots = MathFloor(lots / step) * step;
   if(lots < vmin) return 0.0;
   return MathMin(lots, vmax);
  }
double NewsLots(string sym, double dvol, double units)
  {
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   double price = SymbolInfoDouble(sym, SYMBOL_ASK);
   double tv = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   if(price <= 0 || tv <= 0 || ts <= 0 || dvol <= 0) return 0.0;
   double lossPerLot = (dvol * price / ts) * tv;
   return NormLots(sym, eq * InpRiskPerUnit / 100.0 * units * SizeMult() / lossPerLot);
  }
void OpenNews(int idx, int dir, double units, string tag)
  {
   string sym = g_syms[idx];
   double spread = (double)SymbolInfoInteger(sym, SYMBOL_SPREAD);
   if(g_spreadEma[idx] > 0 && spread > InpMaxSpreadMult * g_spreadEma[idx])
     {
      PrintFormat("skip %s: spread %.0f > %.1f x normal %.1f", sym, spread, InpMaxSpreadMult, g_spreadEma[idx]);
      LogLine(StringFormat("skip_spread,NEWS,%s,%d,,,,%.0f,normal %.1f", sym, dir, spread, g_spreadEma[idx]));
      return;
     }
   double dvol = DailyVol(sym);
   double lots = NewsLots(sym, dvol, units);
   if(lots <= 0) { PrintFormat("skip %s: size too small or no data", sym); return; }
   double price = (dir > 0) ? SymbolInfoDouble(sym, SYMBOL_ASK) : SymbolInfoDouble(sym, SYMBOL_BID);
   double risk = InpStopDvol * dvol * price;
   int digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
   double sl = NormalizeDouble(price - dir * risk, digits);
   trade.SetExpertMagicNumber(InpMagicNews);
   bool ok = (dir > 0) ? trade.Buy(lots, sym, 0, sl, 0, "NEWS") : trade.Sell(lots, sym, 0, sl, 0, "NEWS");
   if(!ok) { PrintFormat("order failed %s: %d", sym, trade.ResultRetcode()); return; }
   ulong t = trade.ResultOrder();
   if(!PositionSelectByTicket(t))
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong pt = PositionGetTicket(i);
         if(PositionGetString(POSITION_SYMBOL) == sym && PositionGetInteger(POSITION_MAGIC) == InpMagicNews) { t = pt; break; }
        }
   double fill = trade.ResultPrice() > 0 ? trade.ResultPrice() : price;
   int n = ArraySize(g_pos); ArrayResize(g_pos, n + 1);
   g_pos[n].ticket = t; g_pos[n].sym = sym; g_pos[n].opened = TimeCurrent();
   g_pos[n].entry = fill; g_pos[n].risk = risk; g_pos[n].dir = dir; g_pos[n].be = false;
   LogLine(StringFormat("open,NEWS,%s,%d,%.2f,%s,%s,%.0f,units %.0f dvol %.5f %s", sym, dir, lots,
                        DoubleToString(price, digits), DoubleToString(fill, digits), spread, units, dvol, tag));
   Notify(StringFormat("NEWS %s %s %.2f lots (%s)", dir > 0 ? "BUY" : "SELL", sym, lots, tag));
  }
void ManagePositions()
  {
   for(int i = ArraySize(g_pos) - 1; i >= 0; i--)
     {
      if(!PositionSelectByTicket(g_pos[i].ticket) || PositionGetInteger(POSITION_MAGIC) != InpMagicNews)
        { ArrayRemove(g_pos, i, 1); continue; }
      if(TimeCurrent() >= g_pos[i].opened + InpHoldMinutes * 60)
        { trade.PositionClose(g_pos[i].ticket); ArrayRemove(g_pos, i, 1); continue; }
      if(!g_pos[i].be)
        {
         double px = (g_pos[i].dir > 0) ? SymbolInfoDouble(g_pos[i].sym, SYMBOL_BID) : SymbolInfoDouble(g_pos[i].sym, SYMBOL_ASK);
         if(g_pos[i].dir * (px - g_pos[i].entry) >= g_pos[i].risk)
           {
            int digits = (int)SymbolInfoInteger(g_pos[i].sym, SYMBOL_DIGITS);
            if(trade.PositionModify(g_pos[i].ticket, NormalizeDouble(g_pos[i].entry, digits), 0)) g_pos[i].be = true;
           }
        }
     }
  }
void Execute(int kUsd, int kCad, string tag)
  {
   for(int i = 0; i < 6; i++)
     {
      int k = g_orient[i] * kUsd;
      if(i == 4) k = kUsd - kCad;
      if(k == 0 || g_skip[i]) continue;
      OpenNews(i, k > 0 ? 1 : -1, MathAbs(k), tag);
     }
  }
void ProcessCsv()
  {
   datetime now = TimeCurrent();
   while(g_evNext < ArraySize(g_evTime) && g_evTime[g_evNext] + InpDelayMinutes * 60 + 120 < now) g_evNext++;
   if(g_evNext >= ArraySize(g_evTime)) return;
   datetime t = g_evTime[g_evNext];
   if(now < t + InpDelayMinutes * 60) return;
   int kUsd = 0, kCad = 0;
   while(g_evNext < ArraySize(g_evTime) && g_evTime[g_evNext] == t)
     {
      if(MathAbs(g_evZ[g_evNext]) > InpZThreshold)
        {
         int s = (g_evZ[g_evNext] > 0) ? 1 : -1;
         if(g_evCur[g_evNext] == "USD") kUsd += s; else if(g_evCur[g_evNext] == "CAD") kCad += s;
        }
      g_evNext++;
     }
   if(kUsd != 0 || kCad != 0) Execute(kUsd, kCad, TimeToString(t, TIME_DATE | TIME_MINUTES));
  }

//+------------------------------------------------------------------+
//  v1.12 TradingView calendar (same data as the backtest)
double SdFor(string country, string title)
  {
   string k = country + "|" + title;
   for(int i = 0; i < ArraySize(g_sdKey); i++) if(g_sdKey[i] == k) return g_sdVal[i];
   return 0.0;
  }
string JVal(string obj, string key)
  {
   int p = StringFind(obj, "\"" + key + "\":");
   if(p < 0) return "";
   p += StringLen(key) + 3;
   if(StringGetCharacter(obj, p) == '"')
     { int e = StringFind(obj, "\"", p + 1); return (e < 0) ? "" : StringSubstr(obj, p + 1, e - p - 1); }
   int e1 = StringFind(obj, ",", p), e2 = StringFind(obj, "}", p);
   int e = (e1 < 0) ? e2 : ((e2 < 0) ? e1 : MathMin(e1, e2));
   string v = (e < 0) ? StringSubstr(obj, p) : StringSubstr(obj, p, e - p);
   StringTrimLeft(v); StringTrimRight(v);
   return (v == "null") ? "" : v;
  }
datetime IsoToTime(string s)
  {
   string t = StringSubstr(s, 0, 19);
   StringReplace(t, "-", "."); StringReplace(t, "T", " ");
   return StringToTime(t);
  }
string IsoUTC(datetime u)
  {
   string d = TimeToString(u, TIME_DATE); StringReplace(d, ".", "-");
   return d + "T" + TimeToString(u, TIME_SECONDS) + ".000Z";
  }
bool TVFetch(datetime fromU, datetime toU, string &js)
  {
   string url = "https://economic-calendar.tradingview.com/events?from=" + IsoUTC(fromU) + "&to=" + IsoUTC(toU) + "&countries=US,CA";
   char post[], res[]; string hdr;
   ResetLastError();
   int code = WebRequest("GET", url, "Origin: https://www.tradingview.com\r\nUser-Agent: Mozilla/5.0\r\n", 5000, post, res, hdr);
   if(code != 200)
     {
      if(!g_tvWarned)
        {
         Notify(StringFormat("TV calendar failed (code %d, err %d). Allow WebRequest for https://economic-calendar.tradingview.com. Using MT5 calendar.",
                             code, GetLastError()));
         g_tvWarned = true;
        }
      return false;
     }
   js = CharArrayToString(res, 0, WHOLE_ARRAY, CP_UTF8);
   return true;
  }
// read every usable release in the JSON; returns how many
int TVParse(string js, datetime &t[], string &cur[], string &name[], double &act[], double &fc[], double &z[])
  {
   int n = 0, p = StringFind(js, "\"id\":");
   while(p >= 0)
     {
      int q = StringFind(js, "\"id\":", p + 5);
      string o = (q < 0) ? StringSubstr(js, p) : StringSubstr(js, p, q - p);
      p = q;
      string imp = JVal(o, "importance"), ctry = JVal(o, "country"), title = JVal(o, "title");
      string a = JVal(o, "actual"), f = JVal(o, "forecast");
      if(imp != "1" || (ctry != "US" && ctry != "CA") || a == "" || f == "" || Excluded(title)) continue;
      StringReplace(title, ",", " ");
      double sd = SdFor(ctry, title);
      if(sd <= 0) { PrintFormat("TV release %s %s skipped: no history scale", ctry, title); continue; }
      double zz = (StringToDouble(a) - StringToDouble(f)) / sd;
      if(Inverse(title)) zz = -zz;
      ArrayResize(t, n + 1); ArrayResize(cur, n + 1); ArrayResize(name, n + 1); ArrayResize(act, n + 1); ArrayResize(fc, n + 1); ArrayResize(z, n + 1);
      t[n] = IsoToTime(JVal(o, "date")); cur[n] = (ctry == "US") ? "USD" : "CAD"; name[n] = title;
      act[n] = StringToDouble(a); fc[n] = StringToDouble(f); z[n] = zz; n++;
     }
   return n;
  }
bool TVIsDone(datetime t) { for(int i = 0; i < ArraySize(g_tvDone); i++) if(g_tvDone[i] == t) return true; return false; }
void ProcessTV()
  {
   datetime nowU = TimeGMT();
   MqlDateTime m; TimeToStruct(nowU, m);
   int mm = m.min % 15;
   if(mm < InpDelayMinutes || mm > InpDelayMinutes + 2) return;      // releases land on :00/:15/:30/:45
   if(nowU - g_tvLastPoll < 20) return;
   g_tvLastPoll = nowU;
   string js;
   if(!TVFetch(nowU - 45 * 60, nowU, js)) { ProcessCalendar(); return; }
   datetime t[]; string cur[], name[]; double act[], fc[], z[];
   int n = TVParse(js, t, cur, name, act, fc, z);
   datetime times[]; int kU[], kC[]; int nt = 0;
   for(int i = 0; i < n; i++)
     {
      if(nowU < t[i] + InpDelayMinutes * 60 || nowU > t[i] + InpDelayMinutes * 60 + 150 || TVIsDone(t[i])) continue;
      int j = -1;
      for(int q = 0; q < nt; q++) if(times[q] == t[i]) j = q;
      if(j < 0) { ArrayResize(times, nt + 1); ArrayResize(kU, nt + 1); ArrayResize(kC, nt + 1); times[nt] = t[i]; kU[nt] = 0; kC[nt] = 0; j = nt++; }
      PrintFormat("release (TV) %s %s actual=%.3f forecast=%.3f z=%.2f", cur[i], name[i], act[i], fc[i], z[i]);
      LogLine(StringFormat("release,NEWS,%s,,,,,,%s z=%.2f (TV)", cur[i], name[i], z[i]));
      if(InpPushReleases && !(bool)MQLInfoInteger(MQL_TESTER))
         SendNotification(StringFormat("FTMO plan: %s %s a=%.2f f=%.2f z=%.2f %s", cur[i], name[i], act[i], fc[i], z[i],
                          MathAbs(z[i]) > InpZThreshold ? "-> counts" : "-> too small, no trade"));
      if(MathAbs(z[i]) > InpZThreshold) { if(cur[i] == "USD") kU[j] += (z[i] > 0 ? 1 : -1); else kC[j] += (z[i] > 0 ? 1 : -1); }
     }
   for(int q = 0; q < nt; q++)
     {
      int d = ArraySize(g_tvDone); ArrayResize(g_tvDone, d + 1); g_tvDone[d] = times[q];
      if(kU[q] != 0 || kC[q] != 0) Execute(kU[q], kC[q], TimeToString(times[q], TIME_DATE | TIME_MINUTES) + " UTC (TV)");
     }
  }
void TVReport(int days)
  {
   string js;
   if(!TVFetch(TimeGMT() - days * 86400, TimeGMT(), js)) return;
   datetime t[]; string cur[], name[]; double act[], fc[], z[];
   int n = TVParse(js, t, cur, name, act, fc, z), big = 0; string summary = "";
   for(int i = 0; i < n; i++)
     {
      if(MathAbs(z[i]) > InpZThreshold) big++;
      PrintFormat("CALCHECK-TV %s %s UTC | %s | actual=%.3f forecast=%.3f z=%.2f%s", cur[i], TimeToString(t[i]), name[i], act[i], fc[i], z[i],
                  MathAbs(z[i]) > InpZThreshold ? "  <-- would trade" : "");
      if(StringFind(name[i], "Inflation Rate MoM") >= 0 && StringLen(summary) < 150)
         summary += StringFormat(" %s a%.1f f%.1f z%.1f;", name[i], act[i], fc[i], z[i]);
     }
   Notify(StringFormat("TradingView calendar OK: %d releases in %dd, %d above z %.1f.%s", n, days, big, InpZThreshold, summary));
  }

bool IsDone(datetime t) { for(int i = 0; i < ArraySize(g_done); i++) if(g_done[i] == t) return true; return false; }
bool Inverse(string name)  { return (StringFind(name, "Unemployment Rate") >= 0 || StringFind(name, "Jobless Claims") >= 0); }
bool Excluded(string name)
  {
   return (StringFind(name, "Crude") >= 0 || StringFind(name, "Gasoline") >= 0 ||
           StringFind(name, "Natural Gas") >= 0 || StringFind(name, "EIA") >= 0);
  }
double SurpriseZ(MqlCalendarValue &v, MqlCalendarEvent &ev)
  {
   MqlCalendarValue h[];
   if(!CalendarValueHistoryByEvent(v.event_id, h, v.time - 12 * 365 * 86400, v.time - 60)) return 0.0;
   double s[]; int n = 0;
   for(int i = 0; i < ArraySize(h); i++)
      if(h[i].HasActualValue() && h[i].HasForecastValue())
        { ArrayResize(s, n + 1); s[n++] = h[i].GetActualValue() - h[i].GetForecastValue(); }
   if(n < InpMinHistory) return 0.0;
   double m = 0; for(int i = 0; i < n; i++) m += s[i]; m /= n;
   double var = 0; for(int i = 0; i < n; i++) var += (s[i] - m) * (s[i] - m);
   double sd = MathSqrt(var / (n - 1));
   if(sd <= 0) return 0.0;
   double z = (v.GetActualValue() - v.GetForecastValue()) / sd;
   return Inverse(ev.name) ? -z : z;
  }
void ProcessCalendar()
  {
   datetime now = TimeTradeServer();
   string curs[2] = {"USD", "CAD"};
   datetime times[]; int kU[], kC[]; int nt = 0;
   for(int c = 0; c < 2; c++)
     {
      MqlCalendarValue vals[];
      int n = CalendarValueHistory(vals, now - 3 * 3600, now, NULL, curs[c]);
      for(int i = 0; i < n; i++)
        {
         datetime t = vals[i].time;
         if(now < t + InpDelayMinutes * 60 || now > t + InpDelayMinutes * 60 + 120 || IsDone(t)) continue;
         MqlCalendarEvent ev;
         if(!CalendarEventById(vals[i].event_id, ev)) continue;
         if(ev.importance != CALENDAR_IMPORTANCE_HIGH || Excluded(ev.name)) continue;
         if(!vals[i].HasActualValue() || !vals[i].HasForecastValue())
           { PrintFormat("release %s %s skipped: actual or forecast missing", curs[c], ev.name); continue; }
         double z = SurpriseZ(vals[i], ev);
         int j = -1;
         for(int q = 0; q < nt; q++) if(times[q] == t) j = q;
         if(j < 0) { ArrayResize(times, nt + 1); ArrayResize(kU, nt + 1); ArrayResize(kC, nt + 1); times[nt] = t; kU[nt] = 0; kC[nt] = 0; j = nt++; }
         PrintFormat("release %s %s actual=%.3f forecast=%.3f z=%.2f", curs[c], ev.name, vals[i].GetActualValue(), vals[i].GetForecastValue(), z);
         if(InpPushReleases && !(bool)MQLInfoInteger(MQL_TESTER))
            SendNotification(StringFormat("FTMO plan: %s %s a=%.2f f=%.2f z=%.2f %s", curs[c], ev.name, vals[i].GetActualValue(),
                             vals[i].GetForecastValue(), z, MathAbs(z) > InpZThreshold ? "-> counts" : "-> too small, no trade"));
         LogLine(StringFormat("release,NEWS,%s,,,,,,%s z=%.2f", curs[c], ev.name, z));
         if(MathAbs(z) > InpZThreshold) { if(c == 0) kU[j] += (z > 0 ? 1 : -1); else kC[j] += (z > 0 ? 1 : -1); }
        }
     }
   for(int q = 0; q < nt; q++)
     {
      int d = ArraySize(g_done); ArrayResize(g_done, d + 1); g_done[d] = times[q];
      if(kU[q] != 0 || kC[q] != 0) Execute(kU[q], kC[q], TimeToString(times[q], TIME_DATE | TIME_MINUTES));
     }
  }

//+------------------------------------------------------------------+
//  v1.13 SHADOW MODE - records what 3 candidate ideas WOULD have done.
//  It never opens, closes or changes a trade. One "SHADOW" line per Nasdaq trade in the Experts log
//  (+ raw numbers in InpShadowFile). Models trained on 2016-20 in results/daytrade/2026-11-14.
//   trail     : trail 1R below the high once +1.5R reached (completed M15 bars)
//   reassure  : entry model says weak -> use trail, strong -> hold as now
//   smart     : at the first +0.8R bar, logistic model; p < 0.5 -> close at +0.8R
//   weekstop  : skip the trade if this week's Nasdaq result is already >= +2R
struct NasShadow
  {
   bool     active;
   datetime entryBar, lastBar;
   double   e, s0, tg, R, riskMoney;
   double   rsiEntry, dayRet, preRet, vol20, stopPct;
   double   logitReassure; bool weak;
   bool     smartDone, hasDecision; double smartP;
   double   trailStop, hi; bool trailOut; double trailGross;
   int      nbars;
   bool     weekSkip;
   string   feat;
  };
NasShadow g_sh;

double RS_MEAN[6]  = {1.14132, 3.698082, 8.20021, 0.813434, 74.822492, 31.484099};
double RS_SCALE[6] = {0.318275, 1.13526, 10.789094, 5.237823, 4.351323, 29.723501};
double RS_COEF[6]  = {-0.190852, -0.340189, 0.046984, -0.133004, 0.279707, -0.120408};
double RS_ICPT = -1.420447;
double RS_THR  = -1.418716;
double SM_MEAN[9]  = {2.077381, 754.375, 0.188207, 74.781697, 0.694173, 0.374894, 0.114627, 0.077262, 1.112769};
double SM_SCALE[9] = {2.901143, 61.550375, 0.092982, 4.413004, 0.384638, 0.300764, 0.058109, 0.450247, 0.45687};
double SM_COEF[9]  = {-0.37655, 0.197862, 0.179035, 0.085431, 0.056815, -0.04748, 0.012537, 0.353262, -0.09367};
double SM_ICPT = 0.452823;
#define SH_WK "FTMO_SHADOW_WEEK"
#define SH_WR "FTMO_SHADOW_WEEKR"

int UTCWeekKey(datetime srv)
  {
   datetime u = ServerToUTC(srv);
   MqlDateTime d; TimeToStruct(u, d);
   datetime mon = u - ((d.day_of_week + 6) % 7) * 86400;
   TimeToStruct(mon, d);
   return d.year * 10000 + d.mon * 100 + d.day;
  }

void ShadowReset()
  {
   g_sh.active = false; g_sh.entryBar = 0; g_sh.lastBar = 0; g_sh.e = 0; g_sh.s0 = 0; g_sh.tg = 0; g_sh.R = 0; g_sh.riskMoney = 0;
   g_sh.rsiEntry = 0; g_sh.dayRet = 0; g_sh.preRet = 0; g_sh.vol20 = 0; g_sh.stopPct = 0;
   g_sh.logitReassure = 0; g_sh.weak = false; g_sh.smartDone = false; g_sh.hasDecision = false; g_sh.smartP = 0;
   g_sh.trailStop = 0; g_sh.hi = 0; g_sh.trailOut = false; g_sh.trailGross = 0; g_sh.nbars = 0; g_sh.weekSkip = false; g_sh.feat = "";
  }

// called right after a Nasdaq buy fills. fill = entry price, sl/tp as sent, rsiSig = signal-bar RSI
void ShadowOpen(double fill, double sl, double tp, double lots, double rsiSig)
  {
   ShadowReset();
   MqlRates r[]; ArraySetAsSeries(r, true);
   int n = CopyRates(InpUS100, PERIOD_M15, 0, 2200, r);        // r[0] = forming entry bar
   if(n < 600 || fill - sl <= 0) { Print("SHADOW: not enough history - this trade not recorded"); return; }
   double tv = SymbolInfoDouble(InpUS100, SYMBOL_TRADE_TICK_VALUE), ts = SymbolInfoDouble(InpUS100, SYMBOL_TRADE_TICK_SIZE);
   g_sh.e = fill; g_sh.s0 = sl; g_sh.tg = tp; g_sh.R = fill - sl;
   g_sh.riskMoney = lots * (g_sh.R / ts) * tv;
   g_sh.entryBar = r[0].time; g_sh.lastBar = 0; g_sh.nbars = 0;
   g_sh.trailStop = sl; g_sh.hi = -DBL_MAX;
   // range ratio: mean(H-L) of the 26 bars before entry / of the 520 bars before entry
   double a26 = 0, a520 = 0;
   for(int i = 1; i <= 520; i++) { double rg = r[i].high - r[i].low; a520 += rg; if(i <= 26) a26 += rg; }
   double volRatio = (a26 / 26) / (a520 / 520);
   // NY session: today's 09:30 open and each NY day's last close (bar starting 09:30-15:59)
   int today = NYDayKey(r[0].time);
   double open930 = 0; int dkeys[]; double dclose[]; int nd = 0;
   for(int i = 0; i < n; i++)
     {
      int m = NYMinutes(r[i].time), dk = NYDayKey(r[i].time);
      if(dk == today && m == 570) open930 = r[i].open;
      if(m >= 570 && m < 960)
        {
         if(nd == 0 || dkeys[nd - 1] != dk)
           { if(nd >= 8) break; ArrayResize(dkeys, nd + 1); ArrayResize(dclose, nd + 1); dkeys[nd] = dk; dclose[nd] = r[i].close; nd++; }
        }
     }
   // dkeys[0] = today (latest close so far), [1] = yesterday ... (newest first)
   if(open930 <= 0 || nd < 6 || dkeys[0] != today) { Print("SHADOW: session data missing - this trade not recorded"); return; }
   double R = g_sh.R;
   double x[6];
   x[0] = volRatio;
   x[1] = (fill - open930) / R;
   x[2] = (fill - dclose[5]) / R;
   x[3] = (dclose[1] - dclose[2]) / R;
   x[4] = rsiSig;
   x[5] = NYMinutes(r[0].time) - 690;
   double z = RS_ICPT;
   for(int k = 0; k < 6; k++) z += RS_COEF[k] * (x[k] - RS_MEAN[k]) / RS_SCALE[k];
   g_sh.logitReassure = z; g_sh.weak = (z < RS_THR);
   // smart-exit entry features
   g_sh.rsiEntry = rsiSig;
   g_sh.dayRet = (fill / open930 - 1) * 100;
   g_sh.preRet = (r[1].close / r[5].close - 1) * 100;
   double pc[20], mu = 0;
   for(int j = 0; j < 20; j++) { pc[j] = r[1 + j].close / r[2 + j].close - 1; mu += pc[j]; }
   mu /= 20; double v = 0; for(int j = 0; j < 20; j++) v += (pc[j] - mu) * (pc[j] - mu);
   g_sh.vol20 = MathSqrt(v / 19) * 100;
   g_sh.stopPct = R / fill * 100;
   // weekly stop: shadow week result so far
   int wk = UTCWeekKey(TimeCurrent());
   if(!GlobalVariableCheck(SH_WK) || (int)GlobalVariableGet(SH_WK) != wk) { GlobalVariableSet(SH_WK, wk); GlobalVariableSet(SH_WR, 0); }
   g_sh.weekSkip = (GlobalVariableGet(SH_WR) >= 2.0);
   g_sh.feat = StringFormat("volr %.3f daymv %.3f wk %.3f prev %.3f rsi %.2f mins %d", x[0], x[1], x[2], x[3], x[4], (int)x[5]);
   g_sh.active = true;
  }

// one bar of the trade (completed, or the forming bar at close time when partial=true)
void ShadowBar(datetime t, double o, double h, double l, double c, bool partial)
  {
   double e = g_sh.e, R = g_sh.R;
   if(!g_sh.trailOut)
     {
      if(l <= g_sh.trailStop) { g_sh.trailOut = true; g_sh.trailGross = ((t > g_sh.entryBar ? MathMin(o, g_sh.trailStop) : g_sh.trailStop) - e) / R; }
      else if(h >= g_sh.tg) { g_sh.trailOut = true; g_sh.trailGross = (g_sh.tg - e) / R; }
      else if(!partial)
        {
         g_sh.hi = MathMax(g_sh.hi, h);
         if(g_sh.hi >= e + 1.5 * R) g_sh.trailStop = MathMax(g_sh.trailStop, g_sh.hi - R);
         if(InpNasImprove && g_sh.weak && g_sh.trailStop > g_sh.s0) g_nasNewSL = g_sh.trailStop;
        }
     }
   if(!g_sh.smartDone && !partial)
     {
      if(l <= g_sh.s0) g_sh.smartDone = true;
      else if(h >= e + 0.8 * R)
        {
         double atr[1]; int sh = iBarShift(InpUS100, PERIOD_M15, t, true);
         double atrv = (sh >= 0 && CopyBuffer(g_hAtr, 0, sh, 1, atr) == 1) ? atr[0] : 0;
         double x[9];
         x[0] = g_sh.nbars; x[1] = NYMinutes(t); x[2] = g_sh.stopPct; x[3] = g_sh.rsiEntry; x[4] = g_sh.dayRet;
         x[5] = g_sh.preRet; x[6] = g_sh.vol20; x[7] = (c - e) / R - 0.8; x[8] = atrv > 0 ? (h - l) / atrv : 1.0;
         double z = SM_ICPT;
         for(int k = 0; k < 9; k++) z += SM_COEF[k] * (x[k] - SM_MEAN[k]) / SM_SCALE[k];
         g_sh.smartP = 1.0 / (1.0 + MathExp(-z));
         g_sh.smartDone = true; g_sh.hasDecision = true;
         if(InpNasImprove && g_sh.smartP < 0.5) g_nasSmartClose = true;
         PrintFormat("SHADOW note: +0.8R reached, smart-exit says %s (p=%.2f)", g_sh.smartP < 0.5 ? "CLOSE" : "HOLD", g_sh.smartP);
        }
     }
   if(!partial) { g_sh.lastBar = t; g_sh.nbars++; }
  }

// process completed bars not yet seen (from the entry bar on)
void ShadowCatchUp()
  {
   if(!g_sh.active) return;
   int sh = iBarShift(InpUS100, PERIOD_M15, g_sh.entryBar, false);
   for(int i = sh; i >= 1; i--)
     {
      datetime t = iTime(InpUS100, PERIOD_M15, i);
      if(t < g_sh.entryBar || t <= g_sh.lastBar) continue;
      ShadowBar(t, iOpen(InpUS100, PERIOD_M15, i), iHigh(InpUS100, PERIOD_M15, i), iLow(InpUS100, PERIOD_M15, i), iClose(InpUS100, PERIOD_M15, i), false);
     }
  }

void ShadowClose(double pnl, double exitPrice)
  {
   if(!g_sh.active) { Print("SHADOW: trade closed but not recorded (EA restarted during the trade)"); return; }
   ShadowCatchUp();
   ShadowBar(iTime(InpUS100, PERIOD_M15, 0), iOpen(InpUS100, PERIOD_M15, 0), iHigh(InpUS100, PERIOD_M15, 0), iLow(InpUS100, PERIOD_M15, 0), 0, true);
   double actual = g_sh.riskMoney > 0 ? pnl / g_sh.riskMoney : 0;
   double cost = (exitPrice - g_sh.e) / g_sh.R - actual;                  // costs in R (spread, commission, swap)
   double trail = g_sh.trailOut ? g_sh.trailGross - cost : actual;
   double reass = g_sh.weak ? trail : actual;
   bool smartClose = g_sh.hasDecision && g_sh.smartP < 0.5;
   double smart = smartClose ? 0.8 - cost : actual;
   double week = g_sh.weekSkip ? 0 : actual;
   GlobalVariableSet(SH_WR, GlobalVariableGet(SH_WR) + week);
   NasWeekAdd(g_sh.entryBar, actual);
   string d = TimeToString(g_sh.entryBar, TIME_DATE);
   PrintFormat("SHADOW %s | actual %+.2fR | trail %+.2fR | entry %s %+.2fR | smart %s %+.2fR | weekstop %s %+.2fR",
               d, actual, trail, g_sh.weak ? "WEAK" : "STRONG", reass,
               !g_sh.hasDecision ? "n/a" : (smartClose ? "CLOSE" : "HOLD"), smart, g_sh.weekSkip ? "SKIP" : "ok", week);
   int h = FileOpen(InpShadowFile, FILE_READ | FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_SHARE_READ);
   if(h != INVALID_HANDLE)
     {
      if(FileSize(h) == 0) FileWriteString(h, "entry_bar,entry,stop,target,actualR,costR,trailR,reassure_logit,weak,smart_p,smart_close,week_skip,features\r\n");
      FileSeek(h, 0, SEEK_END);
      FileWriteString(h, StringFormat("%s,%.2f,%.2f,%.2f,%.3f,%.3f,%.3f,%.4f,%d,%.4f,%d,%d,%s\r\n", TimeToString(g_sh.entryBar), g_sh.e, g_sh.s0, g_sh.tg,
                                      actual, cost, trail, g_sh.logitReassure, (int)g_sh.weak, g_sh.hasDecision ? g_sh.smartP : -1.0, (int)smartClose, (int)g_sh.weekSkip, g_sh.feat));
      FileClose(h);
     }
   g_sh.active = false;
  }

//+------------------------------------------------------------------+
//  D) GOLD macro composite vol10 (v1.14) - replaces the TradingView/PineConnector gold script.
//  Same data as the research (etfbot/goldquant.py "macro_composite_vol10"):
//   1 dollar weak:  ICE dollar index (Yahoo DX-Y.NYB) daily close < its 50-day average
//   2 TIPS rising:  TIP ETF (Yahoo, dividend-adjusted close) 20-day change > 0
//   3 not crowded:  CFTC gold (088691) managed money (long-short)/open interest, percentile vs the
//                   previous reports in a 156-report window (min 52); report used 6 days after its date
//   LONG when >= 2 votes. Exposure = 0.75 x min(1.5, 10% / gold 20-day vol) x equity (half below -5%).
//   Evaluated once a day at 23:05 UTC (Sun-Thu) on completed daily closes. Exit when the signal turns off.
//   5% stop from entry + 10% trailing stop from the highest price since entry.
//   After a stop-out: no re-entry until the signal has been OFF at an evaluation (as tested).
datetime g_goldTrailBar = 0;
bool     g_goldWarned = false;

bool HttpGet(string url, string &body)
  {
   char post[], res[]; string hdr;
   ResetLastError();
   int code = WebRequest("GET", url, "User-Agent: Mozilla/5.0\r\nAccept: application/json\r\n", 10000, post, res, hdr);
   if(code != 200)
     {
      if(!g_goldWarned)
        {
         Notify(StringFormat("GOLD data failed (code %d, err %d). Allow WebRequest for https://query1.finance.yahoo.com and https://publicreporting.cftc.gov", code, GetLastError()));
         g_goldWarned = true;
        }
      return false;
     }
   body = CharArrayToString(res, 0, WHOLE_ARRAY, CP_UTF8);
   return true;
  }

// numbers inside the JSON array that starts right after `key`
int JArray(string js, string key, int from, double &out[])
  {
   ArrayResize(out, 0);
   int p = StringFind(js, key, from);
   if(p < 0) return 0;
   p = StringFind(js, "[", p);
   int e = StringFind(js, "]", p);
   if(p < 0 || e < 0) return 0;
   string parts[];
   int n = StringSplit(StringSubstr(js, p + 1, e - p - 1), ',', parts);
   ArrayResize(out, n);
   for(int i = 0; i < n; i++)
     {
      string s = parts[i]; StringTrimLeft(s); StringTrimRight(s);
      out[i] = (s == "null" || s == "") ? EMPTY_VALUE : StringToDouble(s);
     }
   return n;
  }

datetime DateKeyToTime(int k) { MqlDateTime d; ZeroMemory(d); d.year = k / 10000; d.mon = (k / 100) % 100; d.day = k % 100; return StructToTime(d); }
int DateKey(datetime t) { MqlDateTime d; TimeToStruct(t, d); return d.year * 10000 + d.mon * 100 + d.day; }

// daily closes (exchange-local date <= cutoffKey), oldest first
int YahooDaily(string sym, int cutoffKey, double &cl[])
  {
   string js;
   ArrayResize(cl, 0);
   if(!HttpGet("https://query1.finance.yahoo.com/v8/finance/chart/" + sym + "?range=1y&interval=1d", js)) return 0;
   double ts[], adj[], raw[];
   int n = JArray(js, "\"timestamp\":", 0, ts);
   string off = JVal(js, "gmtoffset");
   long gmtoff = (long)StringToInteger(off);
   int a = JArray(js, "\"adjclose\":[{\"adjclose\":", 0, adj);
   int q = StringFind(js, "\"quote\":");
   int r = JArray(js, "\"close\":", q < 0 ? 0 : q, raw);
   bool useAdj = (a == n && n > 0);
   if(n == 0 || (!useAdj && r != n)) return 0;
   for(int i = 0; i < n; i++)
     {
      double v = useAdj ? adj[i] : raw[i];
      if(v == EMPTY_VALUE || v <= 0) continue;
      if(DateKey((datetime)((long)ts[i] + gmtoff)) > cutoffKey) continue;
      int k = ArraySize(cl); ArrayResize(cl, k + 1); cl[k] = v;
     }
   return ArraySize(cl);
  }

// COT percentile for the signal date; returns -1 if not enough data
double CotPercentile(datetime sigDate, double &lastNet)
  {
   string js;
   string url = "https://publicreporting.cftc.gov/resource/72hh-3qpy.json?$select=report_date_as_yyyy_mm_dd,m_money_positions_long_all,m_money_positions_short_all,open_interest_all"
                "&cftc_contract_market_code=088691&$order=report_date_as_yyyy_mm_dd%20DESC&$limit=200";
   if(!HttpGet(url, js)) return -1;
   string objs[];
   int n = StringSplit(js, '}', objs);
   double net[]; datetime dt[];
   for(int i = 0; i < n; i++)
     {
      string d = JVal(objs[i], "report_date_as_yyyy_mm_dd");
      if(d == "") continue;
      datetime rd = IsoToTime(d);
      if(rd + 6 * 86400 > sigDate) continue;                  // not yet usable on the signal date
      double L = StringToDouble(JVal(objs[i], "m_money_positions_long_all"));
      double S = StringToDouble(JVal(objs[i], "m_money_positions_short_all"));
      double OI = StringToDouble(JVal(objs[i], "open_interest_all"));
      if(OI <= 0) continue;
      bool dup = false;
      for(int j = 0; j < ArraySize(dt); j++) if(dt[j] == rd) { dup = true; break; }
      if(dup) continue;
      int k = ArraySize(net); ArrayResize(net, k + 1); ArrayResize(dt, k + 1);
      net[k] = (L - S) / OI; dt[k] = rd;                     // newest first
     }
   int m = MathMin(ArraySize(net), 156);
   if(m < 52) return -1;
   lastNet = net[0];
   double below = 0;
   for(int i = 1; i < m; i++) if(net[i] < net[0]) below += 1;
   return below / (m - 1);
  }

bool GoldPosition(ulong &ticket)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t != 0 && PositionGetInteger(POSITION_MAGIC) == InpMagicGold && PositionGetString(POSITION_SYMBOL) == InpXAUUSD)
        { ticket = t; return true; }
     }
   return false;
  }

double GoldAnnVol()
  {
   double c[];
   if(CopyClose(InpXAUUSD, PERIOD_D1, 1, 21, c) != 21) return 0;
   double r[20], mu = 0;
   for(int i = 0; i < 20; i++) { r[i] = c[i + 1] / c[i] - 1; mu += r[i]; }
   mu /= 20; double v = 0;
   for(int i = 0; i < 20; i++) v += (r[i] - mu) * (r[i] - mu);
   return MathSqrt(v / 19) * MathSqrt(252);
  }

// returns 1 = LONG, 0 = FLAT, -1 = data problem
int GoldSignal(datetime nowU, string &status, double &expo)
  {
   datetime sigDate = (datetime)(DateKeyToTime(DateKey(nowU + 3600)));  // the day this decision applies to
   int cutoff = DateKey(sigDate - 86400);
   double dxy[], tip[];
   int nd = YahooDaily("DX-Y.NYB", cutoff, dxy), nt = YahooDaily("TIP", cutoff, tip);
   double lastNet = 0;
   double pct = CotPercentile(sigDate, lastNet);
   if(nd < 50 || nt < 21 || pct < 0)
     { status = StringFormat("GOLD data missing (dxy %d, tip %d, cot %s) - no change", nd, nt, pct < 0 ? "n/a" : "ok"); return -1; }
   double sma = 0;
   for(int i = nd - 50; i < nd; i++) sma += dxy[i];
   sma /= 50;
   bool v1 = dxy[nd - 1] < sma;
   double tipChg = tip[nt - 1] / tip[nt - 21] - 1;
   bool v2 = tipChg > 0;
   bool v3 = pct < 0.70;
   int votes = (v1 ? 1 : 0) + (v2 ? 1 : 0) + (v3 ? 1 : 0);
   double vol = GoldAnnVol();
   expo = (vol > 0) ? InpGoldMult * MathMin(InpGoldCap, InpGoldTgtVol / vol) * SizeMult() : 0;
   status = StringFormat("GOLD %s: DXY %.2f vs avg %.2f %s | TIP 20d %+.2f%% %s | COT pct %.2f %s | %d/3 -> %s, size %.2fx",
                         TimeToString(sigDate, TIME_DATE), dxy[nd - 1], sma, v1 ? "YES" : "no", tipChg * 100, v2 ? "YES" : "no",
                         pct, v3 ? "YES" : "no", votes, votes >= 2 ? "LONG" : "FLAT", expo);
   return votes >= 2 ? 1 : 0;
  }

void GoldEvaluate(bool doTrade)
  {
   datetime nowU = TimeGMT();
   string status; double expo = 0;
   int sig = GoldSignal(nowU, status, expo);
   Print(status);
   if(InpGoldStatusPush) Notify(status);
   LogLine("gold_status,XAU,,,,,,," + status);
   if(!doTrade || sig < 0) return;
   ulong tk = 0;
   bool has = GoldPosition(tk);
   if(!GlobalVariableCheck(GOLD_ARMED_GV)) GlobalVariableSet(GOLD_ARMED_GV, 1);
   if(sig == 0)
     {
      GlobalVariableSet(GOLD_ARMED_GV, 1);                   // signal off -> a later fresh signal may enter
      if(has && trade.PositionClose(tk)) Notify("GOLD exit: signal turned off");
      GlobalVariableSet(GOLD_EVAL_GV, DateKey(nowU));
      return;
     }
   if(has) { GlobalVariableSet(GOLD_EVAL_GV, DateKey(nowU)); return; }
   if(GlobalVariableGet(GOLD_ARMED_GV) < 0.5)
     {
      Print("GOLD signal on, but waiting for a fresh signal after the last stop-out (as tested)");
      GlobalVariableSet(GOLD_EVAL_GV, DateKey(nowU));
      return;
     }
   double ask = SymbolInfoDouble(InpXAUUSD, SYMBOL_ASK);
   double cs = SymbolInfoDouble(InpXAUUSD, SYMBOL_TRADE_CONTRACT_SIZE);
   if(ask <= 0 || cs <= 0 || expo <= 0) return;
   double lots = NormLots(InpXAUUSD, expo * AccountInfoDouble(ACCOUNT_EQUITY) / (ask * cs));
   if(lots <= 0) { Print("GOLD skip: size too small"); GlobalVariableSet(GOLD_EVAL_GV, DateKey(nowU)); return; }
   int digits = (int)SymbolInfoInteger(InpXAUUSD, SYMBOL_DIGITS);
   double sl = NormalizeDouble(ask * (1.0 - InpGoldStopPct / 100.0), digits);
   trade.SetExpertMagicNumber(InpMagicGold);
   if(trade.Buy(lots, InpXAUUSD, 0, sl, 0, "GOLDMACRO"))
     {
      GlobalVariableSet(GOLD_EVAL_GV, DateKey(nowU));
      LogLine(StringFormat("open,GOLD,%s,1,%.2f,%s,%s,,expo %.2f", InpXAUUSD, lots, DoubleToString(ask, digits),
                           DoubleToString(trade.ResultPrice(), digits), expo));
      Notify(StringFormat("GOLD BUY %.2f lots (%.2fx equity), stop %s", lots, expo, DoubleToString(sl, digits)));
     }
   else PrintFormat("GOLD order failed: %d - will retry", trade.ResultRetcode());
  }

void GoldStep()
  {
   datetime nowU = TimeGMT();
   MqlDateTime d; TimeToStruct(nowU, d);
   // 1) daily decision, Sun-Thu at 23:05 UTC (after the US closes), once per UTC day; retry every 5 min if it fails
   static datetime lastTry = 0;
   if(d.day_of_week <= 4 && d.hour * 60 + d.min >= 23 * 60 + 5 &&
      (!GlobalVariableCheck(GOLD_EVAL_GV) || (int)GlobalVariableGet(GOLD_EVAL_GV) != DateKey(nowU)) &&
      nowU - lastTry >= 300)
     {
      lastTry = nowU;
      GoldEvaluate(true);
     }
   // 2) 10% trailing stop from the highest price since entry, checked once per new hourly bar
   ulong tk = 0;
   if(InpGoldTrailPct <= 0 || !GoldPosition(tk)) return;
   datetime hb = iTime(InpXAUUSD, PERIOD_H1, 0);
   if(hb == g_goldTrailBar) return;
   g_goldTrailBar = hb;
   if(!PositionSelectByTicket(tk)) return;
   datetime opened = (datetime)PositionGetInteger(POSITION_TIME);
   int sh = iBarShift(InpXAUUSD, PERIOD_H1, opened, false);
   if(sh < 1) return;
   int hiIdx = iHighest(InpXAUUSD, PERIOD_H1, MODE_HIGH, sh, 1);
   if(hiIdx < 0) return;
   double hi = iHigh(InpXAUUSD, PERIOD_H1, hiIdx);
   int digits = (int)SymbolInfoInteger(InpXAUUSD, SYMBOL_DIGITS);
   double newSl = NormalizeDouble(hi * (1.0 - InpGoldTrailPct / 100.0), digits);
   double curSl = PositionGetDouble(POSITION_SL);
   double bid = SymbolInfoDouble(InpXAUUSD, SYMBOL_BID);
   if(newSl > curSl + 10 * SymbolInfoDouble(InpXAUUSD, SYMBOL_POINT) && newSl < bid)
     {
      if(trade.PositionModify(tk, newSl, PositionGetDouble(POSITION_TP)))
         Notify(StringFormat("GOLD trailing stop raised to %s (10%% below high %s)", DoubleToString(newSl, digits), DoubleToString(hi, digits)));
     }
  }

//+------------------------------------------------------------------+
//  E) Nasdaq improvements (v1.14) - live versions of the shadow ideas, used only when InpNasImprove = true

bool NasWeekDone()
  {
   int wk = UTCWeekKey(TimeCurrent());
   if(!GlobalVariableCheck(NAS_WK_GV) || (int)GlobalVariableGet(NAS_WK_GV) != wk) return false;
   return GlobalVariableGet(NAS_WR_GV) >= 2.0;
  }
void NasWeekAdd(datetime entryBar, double r)
  {
   int wk = UTCWeekKey(entryBar);
   if(!GlobalVariableCheck(NAS_WK_GV) || (int)GlobalVariableGet(NAS_WK_GV) != wk) { GlobalVariableSet(NAS_WK_GV, wk); GlobalVariableSet(NAS_WR_GV, 0); }
   GlobalVariableSet(NAS_WR_GV, GlobalVariableGet(NAS_WR_GV) + r);
  }
void NasApplyImprovements()
  {
   if(!InpNasImprove) { g_nasSmartClose = false; g_nasNewSL = 0; return; }
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0 || PositionGetInteger(POSITION_MAGIC) != InpMagicNas) continue;
      if(g_nasSmartClose)
        {
         if(trade.PositionClose(t)) Notify("NASDAQ smart exit: model says likely reversal at +0.8R - closed");
         continue;
        }
      if(g_nasNewSL > 0 && g_nasNewSL > PositionGetDouble(POSITION_SL))
        {
         int digits = (int)SymbolInfoInteger(InpUS100, SYMBOL_DIGITS);
         double bid = SymbolInfoDouble(InpUS100, SYMBOL_BID);
         double sl = NormalizeDouble(g_nasNewSL, digits);
         if(bid <= sl) { if(trade.PositionClose(t)) Notify("NASDAQ trail (weak trade): closed at the trailing level"); }
         else if(trade.PositionModify(t, sl, PositionGetDouble(POSITION_TP)))
            Notify(StringFormat("NASDAQ trail (weak trade): stop raised to %s", DoubleToString(sl, digits)));
        }
     }
   g_nasSmartClose = false; g_nasNewSL = 0;
  }

//+------------------------------------------------------------------+
//  B) Nasdaq lunch-RSI
bool HasNasPosition()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t != 0 && PositionGetInteger(POSITION_MAGIC) == InpMagicNas) return true;
     }
   return false;
  }
void NasdaqStep()
  {
   datetime now = TimeCurrent();
   // flatten at 15:55 New York
   if(NYMinutes(now) >= 15 * 60 + 55 && HasNasPosition())
     {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong t = PositionGetTicket(i);
         if(t != 0 && PositionGetInteger(POSITION_MAGIC) == InpMagicNas) trade.PositionClose(t);
        }
      Notify("NASDAQ flat at 15:55 NY");
     }
   datetime bar0 = iTime(InpUS100, PERIOD_M15, 0);
   if(bar0 == 0 || bar0 == g_lastNasBar) return;          // act once, right after a 15m bar closes
   g_lastNasBar = bar0;
   if((InpShadow || InpNasImprove) && g_sh.active) ShadowCatchUp();
   NasApplyImprovements();
   datetime sigBar = iTime(InpUS100, PERIOD_M15, 1);
   int m = NYMinutes(sigBar);
   if(m < 11 * 60 + 30 || m >= 13 * 60 + 30) return;
   int dayKey = NYDayKey(sigBar);
   if(dayKey == g_nasTradedDay || HasNasPosition()) return;
   double rsi[1], atr[1];
   if(CopyBuffer(g_hRsi, 0, 1, 1, rsi) != 1 || CopyBuffer(g_hAtr, 0, 1, 1, atr) != 1) return;
   if(rsi[0] <= InpNasRsiLevel || atr[0] <= 0) return;
   if(InpNasImprove && NasWeekDone())
     {
      g_nasTradedDay = dayKey;
      Notify("NASDAQ signal skipped: this week's Nasdaq result is already +2R (weekly stop)");
      return;
     }
   double ask = SymbolInfoDouble(InpUS100, SYMBOL_ASK);
   double tv = SymbolInfoDouble(InpUS100, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(InpUS100, SYMBOL_TRADE_TICK_SIZE);
   if(ask <= 0 || tv <= 0 || ts <= 0) return;
   double stopDist = InpNasStopAtr * atr[0], tgtDist = InpNasTgtAtr * atr[0];
   double riskMoney = AccountInfoDouble(ACCOUNT_EQUITY) * InpNasRiskPct / 100.0 * SizeMult();
   double lots = NormLots(InpUS100, riskMoney / ((stopDist / ts) * tv));
   if(lots <= 0) { Print("NASDAQ skip: size too small"); return; }
   int digits = (int)SymbolInfoInteger(InpUS100, SYMBOL_DIGITS);
   double sl = NormalizeDouble(ask - stopDist, digits), tp = NormalizeDouble(ask + tgtDist, digits);
   trade.SetExpertMagicNumber(InpMagicNas);
   if(trade.Buy(lots, InpUS100, 0, sl, tp, "NASLUNCH"))
     {
      g_nasTradedDay = dayKey;
      if(InpShadow || InpNasImprove) ShadowOpen(trade.ResultPrice() > 0 ? trade.ResultPrice() : ask, sl, tp, lots, rsi[0]);
      LogLine(StringFormat("open,NASDAQ,%s,1,%.2f,%s,%s,%d,rsi %.1f atr %.2f", InpUS100, lots, DoubleToString(ask, digits),
                           DoubleToString(trade.ResultPrice(), digits), (int)SymbolInfoInteger(InpUS100, SYMBOL_SPREAD), rsi[0], atr[0]));
      Notify(StringFormat("NASDAQ BUY %.2f lots, SL %s TP %s", lots, DoubleToString(sl, digits), DoubleToString(tp, digits)));
     }
   else PrintFormat("NASDAQ order failed: %d", trade.ResultRetcode());
  }

//+------------------------------------------------------------------+
//  F) start-of-month Nasdaq (v1.15)
bool HasMagicPosition(long magic)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t != 0 && PositionGetInteger(POSITION_MAGIC) == magic) return true;
     }
   return false;
  }
// rank (0 = first) of this bar's New York date among the New York dates that have H1 bars this month
int SomDayRank(datetime barTime)
  {
   int key = NYDayKey(barTime), month = key / 100;
   int sh = iBarShift(InpUS100, PERIOD_H1, barTime, false);
   if(sh < 0) return 99;
   int rank = 0, last = key;
   for(int i = sh + 1; i < sh + 24 * 40; i++)
     {
      datetime t = iTime(InpUS100, PERIOD_H1, i);
      if(t == 0) break;
      int k = NYDayKey(t);
      if(k / 100 != month) break;
      if(k != last) { rank++; last = k; }
     }
   return rank;
  }
void SomStep()
  {
   datetime bar0 = iTime(InpUS100, PERIOD_H1, 0);
   if(bar0 == 0 || bar0 == g_lastSomBar) return;            // act once, right after an H1 bar closes
   g_lastSomBar = bar0;
   datetime sigBar = iTime(InpUS100, PERIOD_H1, 1);
   if(sigBar == 0 || HasMagicPosition(InpMagicSom)) return;
   if(SomDayRank(sigBar) >= InpSomDays) return;
   double rsi[1], atr[1];
   if(CopyBuffer(g_hRsiH1, 0, 1, 1, rsi) != 1 || CopyBuffer(g_hAtrH1, 0, 1, 1, atr) != 1) return;
   if(rsi[0] <= InpSomRsiLevel || atr[0] <= 0) return;
   double ask = SymbolInfoDouble(InpUS100, SYMBOL_ASK);
   double tv = SymbolInfoDouble(InpUS100, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(InpUS100, SYMBOL_TRADE_TICK_SIZE);
   if(ask <= 0 || tv <= 0 || ts <= 0) return;
   double stopDist = InpSomStopAtr * atr[0], tgtDist = InpSomTgtAtr * atr[0];
   double riskMoney = AccountInfoDouble(ACCOUNT_EQUITY) * InpSomRiskPct / 100.0 * SizeMult();
   double lots = NormLots(InpUS100, riskMoney / ((stopDist / ts) * tv));
   if(lots <= 0) { Print("SOM skip: size too small"); return; }
   int digits = (int)SymbolInfoInteger(InpUS100, SYMBOL_DIGITS);
   double sl = NormalizeDouble(ask - stopDist, digits), tp = NormalizeDouble(ask + tgtDist, digits);
   trade.SetExpertMagicNumber(InpMagicSom);
   if(trade.Buy(lots, InpUS100, 0, sl, tp, "SOM"))
     {
      LogLine(StringFormat("open,SOM,%s,1,%.2f,%s,%s,%d,rsi %.1f atr %.2f day %d", InpUS100, lots, DoubleToString(ask, digits),
                           DoubleToString(trade.ResultPrice(), digits), (int)SymbolInfoInteger(InpUS100, SYMBOL_SPREAD), rsi[0], atr[0], SomDayRank(sigBar) + 1));
      Notify(StringFormat("START-OF-MONTH NASDAQ BUY %.2f lots, SL %s TP %s (RSI %.1f, day %d)", lots, DoubleToString(sl, digits),
                          DoubleToString(tp, digits), rsi[0], SomDayRank(sigBar) + 1));
     }
   else PrintFormat("SOM order failed: %d", trade.ResultRetcode());
  }

//+------------------------------------------------------------------+
//  shared: lots for a notional exposure of `frac` x equity
double LotsForNotional(string sym, double frac)
  {
   double px = SymbolInfoDouble(sym, SYMBOL_ASK);
   double tv = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE), ts = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   if(px <= 0 || tv <= 0 || ts <= 0) return 0;
   double perLot = px / ts * tv;                         // account-currency value of 1 lot
   return MarginFit(sym, NormLots(sym, AccountInfoDouble(ACCOUNT_EQUITY) * frac / perLot));
  }
// v1.22: shrink (or skip) a trade so free margin stays above InpMinFreeMarginPct % of equity
double MarginFit(string sym, double lots)
  {
   if(lots <= 0) return 0;
   double eq = AccountInfoDouble(ACCOUNT_EQUITY), free = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double px = SymbolInfoDouble(sym, SYMBOL_ASK), m = 0;
   if(px <= 0 || !OrderCalcMargin(ORDER_TYPE_BUY, sym, lots, px, m) || m <= 0) return lots;   // cannot check: leave as is
   double room = free - eq * InpMinFreeMarginPct / 100.0;
   if(m <= room) return lots;
   double fit = room > 0 ? NormLots(sym, lots * room / m) : 0;
   PrintFormat("MARGIN: %s %.2f lots needs %.0f margin, room %.0f -> %s", sym, lots, m, room, fit > 0 ? StringFormat("cut to %.2f lots", fit) : "SKIPPED");
   return fit;
  }
void CloseMagic(long magic, string why)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t != 0 && PositionGetInteger(POSITION_MAGIC) == magic) trade.PositionClose(t);
     }
   Notify(why);
  }
//  G) Brent trend (v1.16): once per new D1 bar
void OilStep()
  {
   MqlRates d[];
   ArraySetAsSeries(d, true);
   int need = MathMax(InpOilSma, 61) + 2;
   if(CopyRates(InpUKOIL, PERIOD_D1, 0, need, d) < need) return;
   int key = (int)(d[0].time / 86400);
   if(key == g_oilDay) return;                           // act once per day, on the first tick of a new daily bar
   double sma = 0; for(int i = 1; i <= InpOilSma; i++) sma += d[i].close; sma /= InpOilSma;
   double m = 0, v = 0; int n = 60; double ret[60];
   for(int i = 0; i < n; i++) { ret[i] = d[i + 1].close / d[i + 2].close - 1; m += ret[i]; }
   m /= n; for(int i = 0; i < n; i++) v += (ret[i] - m) * (ret[i] - m);
   double vol = MathSqrt(v / (n - 1)) * MathSqrt(252.0);
   if(vol <= 0) return;
   g_oilDay = key;
   bool want = d[1].close > sma, have = HasMagicPosition(InpMagicOil);
   if(have && !want) { CloseMagic(InpMagicOil, StringFormat("BRENT trend OFF (close %.2f < %d-day avg %.2f) - closed", d[1].close, InpOilSma, sma)); return; }
   if(!have && want)
     {
      double frac = InpOilMult * MathMin(3.0, 0.10 / vol) * SizeMult();
      double lots = LotsForNotional(InpUKOIL, frac);
      if(lots <= 0) { Print("OIL skip: size too small"); return; }
      trade.SetExpertMagicNumber(InpMagicOil);
      if(trade.Buy(lots, InpUKOIL, 0, 0, 0, "OILTREND"))
        {
         LogLine(StringFormat("open,OIL,%s,1,%.2f,,%.2f,,sma %.2f vol %.3f frac %.3f", InpUKOIL, lots, trade.ResultPrice(), sma, vol, frac));
         Notify(StringFormat("BRENT trend ON: BUY %.2f lots (%.0f%% of equity notional)", lots, frac * 100));
        }
      else PrintFormat("OIL order failed: %d", trade.ResultRetcode());
     }
  }
//  H) S&P pre-holiday (v1.16)
bool IsNyseHoliday(int key) { for(int i = 0; i < ArraySize(NYSE_HOL); i++) if(NYSE_HOL[i] == key) return true; return false; }
bool IsTradingDayNY(datetime nyDay) { MqlDateTime s; TimeToStruct(nyDay, s); return s.day_of_week >= 1 && s.day_of_week <= 5 && !IsNyseHoliday(DateKey(nyDay)); }
datetime NextTradingDayNY(datetime nyDay) { datetime t = nyDay + 86400; for(int i = 0; i < 10 && !IsTradingDayNY(t); i++) t += 86400; return t; }
// a "last session before a holiday": the next trading day is more than one weekday-step away because a holiday sits between
bool IsPreHoliday(datetime nyDay)
  {
   datetime nx = NextTradingDayNY(nyDay);
   for(datetime t = nyDay + 86400; t < nx; t += 86400) if(IsNyseHoliday(DateKey(t))) return true;
   return false;
  }
bool IsHalfDay(datetime nyDay) { MqlDateTime s; TimeToStruct(nyDay, s); return (s.mon == 7 && s.day == 3) || (s.mon == 12 && s.day == 24) || (s.mon == 11 && s.day_of_week == 5 && s.day >= 23 && s.day <= 29); }
void PreHolStep()
  {
   datetime ny = UTCToNY(ServerToUTC(TimeCurrent()));
   datetime nyDay = ny - (ny % 86400);
   if(!IsTradingDayNY(nyDay)) return;
   int mins = (int)((ny % 86400) / 60);
   int key = DateKey(nyDay);
   bool have = HasMagicPosition(InpMagicPreHol);
   // exit on the pre-holiday session at 15:50 (12:50 on half days)
   int exitAt = IsHalfDay(nyDay) ? 12 * 60 + 50 : 15 * 60 + 50;
   if(have && IsPreHoliday(nyDay) && mins >= exitAt) { CloseMagic(InpMagicPreHol, "S&P PRE-HOLIDAY closed"); return; }
   // safety: never hold it longer than intended
   if(have && !IsPreHoliday(nyDay) && !IsPreHoliday(NextTradingDayNY(nyDay))) { CloseMagic(InpMagicPreHol, "S&P PRE-HOLIDAY closed (safety)"); return; }
   // entry at 15:50 on the session before the pre-holiday session
   if(have || key == g_preHolDay || mins < 15 * 60 + 50 || mins > 16 * 60 + 30) return;
   if(!IsPreHoliday(NextTradingDayNY(nyDay))) return;
   g_preHolDay = key;
   double lots = LotsForNotional(InpUS500, InpPreHolMult * SizeMult());
   if(lots <= 0) { Print("PREHOL skip: size too small"); return; }
   trade.SetExpertMagicNumber(InpMagicPreHol);
   if(trade.Buy(lots, InpUS500, 0, 0, 0, "PREHOL"))
     {
      LogLine(StringFormat("open,PREHOL,%s,1,%.2f,,%.2f,,,", InpUS500, lots, trade.ResultPrice()));
      Notify(StringFormat("S&P PRE-HOLIDAY BUY %.2f lots - closes at the end of the next session", lots));
     }
   else PrintFormat("PREHOL order failed: %d", trade.ResultRetcode());
  }

//  I) Nasdaq afternoon (v1.17)
void AftStep()
  {
   datetime bar0 = iTime(InpUS100, PERIOD_M15, 0);
   if(bar0 == 0 || bar0 == g_lastAftBar) return;          // act once, right after a 15m bar closes
   g_lastAftBar = bar0;
   datetime sigBar = iTime(InpUS100, PERIOD_M15, 1);
   int m = NYMinutes(sigBar);
   if(m < 13 * 60 + 30 || m >= 15 * 60 + 30) return;
   int dayKey = NYDayKey(sigBar);
   if(dayKey == g_aftTradedDay || HasMagicPosition(InpMagicAft)) return;
   double rsi[1], atr[1];
   if(CopyBuffer(g_hRsi, 0, 1, 1, rsi) != 1 || CopyBuffer(g_hAtr, 0, 1, 1, atr) != 1) return;
   if(rsi[0] <= InpAftRsiLevel || atr[0] <= 0) return;
   double ask = SymbolInfoDouble(InpUS100, SYMBOL_ASK);
   double tv = SymbolInfoDouble(InpUS100, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(InpUS100, SYMBOL_TRADE_TICK_SIZE);
   if(ask <= 0 || tv <= 0 || ts <= 0) return;
   double stopDist = InpAftStopAtr * atr[0], tgtDist = InpAftTgtAtr * atr[0];
   double riskMoney = AccountInfoDouble(ACCOUNT_EQUITY) * InpAftRiskPct / 100.0 * SizeMult();
   double lots = NormLots(InpUS100, riskMoney / ((stopDist / ts) * tv));
   if(lots <= 0) { Print("NASAFT skip: size too small"); return; }
   int digits = (int)SymbolInfoInteger(InpUS100, SYMBOL_DIGITS);
   double sl = NormalizeDouble(ask - stopDist, digits), tp = NormalizeDouble(ask + tgtDist, digits);
   trade.SetExpertMagicNumber(InpMagicAft);
   if(trade.Buy(lots, InpUS100, 0, sl, tp, "NASAFT"))
     {
      g_aftTradedDay = dayKey;
      LogLine(StringFormat("open,NASAFT,%s,1,%.2f,%s,%s,%d,rsi %.1f atr %.2f", InpUS100, lots, DoubleToString(ask, digits),
                           DoubleToString(trade.ResultPrice(), digits), (int)SymbolInfoInteger(InpUS100, SYMBOL_SPREAD), rsi[0], atr[0]));
      Notify(StringFormat("NASDAQ AFTERNOON BUY %.2f lots, SL %s TP %s (held until SL/TP)", lots, DoubleToString(sl, digits), DoubleToString(tp, digits)));
     }
   else PrintFormat("NASAFT order failed: %d", trade.ResultRetcode());
  }

//  J) Japan 225 dip-buy (v1.18)
// Tokyo cash closes (oldest..newest) = close of each H1 bar that starts 05:00 UTC; also returns their UTC times
int TokyoCloses(double &cl[], datetime &tm[])
  {
   MqlRates h[];
   ArraySetAsSeries(h, false);
   int n = CopyRates(InpJP225, PERIOD_H1, 0, 24 * 220, h);
   if(n <= 0) return 0;
   ArrayResize(cl, 0); ArrayResize(tm, 0);
   datetime now = ServerToUTC(TimeCurrent());
   for(int i = 0; i < n; i++)
     {
      datetime u = ServerToUTC(h[i].time);
      MqlDateTime d; TimeToStruct(u, d);
      if(d.hour != 5 || u + 3600 > now) continue;       // only completed 05:00-06:00 UTC bars
      int k = ArraySize(cl); ArrayResize(cl, k + 1); ArrayResize(tm, k + 1);
      cl[k] = h[i].close; tm[k] = u;
     }
   return ArraySize(cl);
  }
double WilderRsi(const double &c[], int len, int last)
  {
   double up = 0, dn = 0;
   int start = MathMax(1, last - 150);
   for(int i = start; i <= last; i++)
     {
      double ch = c[i] - c[i - 1];
      double u = ch > 0 ? ch : 0, d = ch < 0 ? -ch : 0;
      if(i == start) { up = u; dn = d; }
      else { up = (up * (len - 1) + u) / len; dn = (dn * (len - 1) + d) / len; }
     }
   if(dn == 0) return 100;
   return 100 - 100 / (1 + up / dn);
  }
void JpStep()
  {
   // act once per day, in the first hour after the Tokyo open (00:00-01:00 UTC)
   datetime now = ServerToUTC(TimeCurrent());
   MqlDateTime d; TimeToStruct(now, d);
   if(d.hour != 0) return;
   int key = d.year * 10000 + d.mon * 100 + d.day;
   if(key == g_jpDay) return;
   double cl[]; datetime tm[];
   int n = TokyoCloses(cl, tm);
   if(n < InpJpSma + 2) return;
   g_jpDay = key;
   int L = n - 1;
   double sma = 0; for(int i = L - InpJpSma + 1; i <= L; i++) sma += cl[i]; sma /= InpJpSma;
   double sma5 = 0; for(int i = L - 4; i <= L; i++) sma5 += cl[i]; sma5 /= 5;
   double rsi = WilderRsi(cl, InpJpRsiLen, L);
   if(HasMagicPosition(InpMagicJp))
     {
      datetime opened = 0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        { ulong t = PositionGetTicket(i); if(t != 0 && PositionGetInteger(POSITION_MAGIC) == InpMagicJp) opened = ServerToUTC((datetime)PositionGetInteger(POSITION_TIME)); }
      int sessions = 0; for(int i = 0; i <= L; i++) if(tm[i] > opened) sessions++;
      if(cl[L] > sma5 || sessions >= InpJpMaxSessions)
         CloseMagic(InpMagicJp, StringFormat("JAPAN DIP closed (close %.0f vs 5-day avg %.0f, %d sessions)", cl[L], sma5, sessions));
      return;
     }
   if(cl[L] > sma && rsi < InpJpRsiBelow)
     {
      double lots = LotsForNotional(InpJP225, InpJpMult * SizeMult());
      if(lots <= 0) { Print("JPDIP skip: size too small"); return; }
      trade.SetExpertMagicNumber(InpMagicJp);
      if(trade.Buy(lots, InpJP225, 0, 0, 0, "JPDIP"))
        {
         LogLine(StringFormat("open,JPDIP,%s,1,%.2f,,%.1f,,rsi %.1f sma %.0f", InpJP225, lots, trade.ResultPrice(), rsi, sma));
         Notify(StringFormat("JAPAN 225 DIP BUY %.2f lots (RSI3 %.1f, above 100-day avg)", lots, rsi));
        }
      else PrintFormat("JPDIP order failed: %d", trade.ResultRetcode());
     }
  }

//  K) Big-tech regime (v1.19)
void TechStep()
  {
   datetime ny = UTCToNY(ServerToUTC(TimeCurrent()));
   datetime nyDay = ny - (ny % 86400);
   int mins = (int)((ny % 86400) / 60);
   if(!IsTradingDayNY(nyDay) || mins < 15 * 60 + 50 || mins > 16 * 60 + 30) return;
   int key = DateKey(nyDay);
   if(key == g_techDay) return;
   int up = 0;
   for(int i = 0; i < 5; i++)
     {
      double c[];
      ArraySetAsSeries(c, true);
      if(CopyClose(g_techSyms[i], PERIOD_D1, 0, InpTechLookback + 1, c) < InpTechLookback + 1) { PrintFormat("TECH: no daily data for %s yet", g_techSyms[i]); return; }
      double last = SymbolInfoDouble(g_techSyms[i], SYMBOL_BID);
      if(last <= 0) last = c[0];
      if(last > c[InpTechLookback]) up++;
     }
   g_techDay = key;
   bool want = up >= InpTechNeed, have = HasMagicPosition(InpMagicTech);
   if(have && !want) { CloseMagic(InpMagicTech, StringFormat("BIG-TECH regime OFF (%d/5 up) - US100 closed", up)); return; }
   if(!have && want)
     {
      double lots = LotsForNotional(InpUS100, InpTechMult * SizeMult());
      if(lots <= 0) { Print("TECH skip: size too small"); return; }
      trade.SetExpertMagicNumber(InpMagicTech);
      if(trade.Buy(lots, InpUS100, 0, 0, 0, "TECH"))
        {
         LogLine(StringFormat("open,TECH,%s,1,%.2f,,%.1f,,%d of 5 up", InpUS100, lots, trade.ResultPrice(), up));
         Notify(StringFormat("BIG-TECH regime ON (%d/5 up): BUY US100 %.2f lots", up, lots));
        }
      else PrintFormat("TECH order failed: %d", trade.ResultRetcode());
     }
  }
//  L) Dip-buy Germany 40 + gold (v1.19)
datetime LastSunday(int year, int mon)
  {
   datetime t = NthSunday(year, mon, 1);
   MqlDateTime d;
   while(true) { TimeToStruct(t + 7 * 86400, d); if(d.mon != mon) break; t += 7 * 86400; }
   return t;
  }
bool IsEUDST(datetime utc)
  {
   MqlDateTime d; TimeToStruct(utc, d);
   return utc >= LastSunday(d.year, 3) + 3600 && utc < LastSunday(d.year, 10) + 3600;
  }
// shared decision: closes oldest..newest, times (UTC) of those closes
void DipDecide(string sym, long magic, double mult, const double &cl[], const datetime &tm[], string tag, int smaLen = 100, double rsiBelow = 20)
  {
   int n = ArraySize(cl);
   if(n < smaLen + 2) return;
   int L = n - 1;
   double sma = 0; for(int i = L - smaLen + 1; i <= L; i++) sma += cl[i]; sma /= smaLen;
   double sma5 = 0; for(int i = L - 4; i <= L; i++) sma5 += cl[i]; sma5 /= 5;
   double rsi = WilderRsi(cl, 2, L);
   if(HasMagicPosition(magic))
     {
      datetime opened = 0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        { ulong t = PositionGetTicket(i); if(t != 0 && PositionGetInteger(POSITION_MAGIC) == magic) opened = ServerToUTC((datetime)PositionGetInteger(POSITION_TIME)); }
      int sessions = 0; for(int i = 0; i <= L; i++) if(tm[i] > opened) sessions++;
      if(cl[L] > sma5 || sessions >= 10) CloseMagic(magic, StringFormat("%s DIP closed (%d sessions)", tag, sessions));
      return;
     }
   if(cl[L] > sma && rsi < rsiBelow)
     {
      double lots = LotsForNotional(sym, mult * SizeMult());
      if(lots <= 0) { PrintFormat("%s DIP skip: size too small", tag); return; }
      trade.SetExpertMagicNumber(magic);
      if(trade.Buy(lots, sym, 0, 0, 0, tag + "DIP"))
        {
         LogLine(StringFormat("open,%sDIP,%s,1,%.2f,,%.2f,,rsi2 %.1f", tag, sym, lots, trade.ResultPrice(), rsi));
         Notify(StringFormat("%s DIP BUY %.2f lots (RSI2 %.1f, above 100-day avg)", tag, lots, rsi));
        }
      else PrintFormat("%s DIP order failed: %d", tag, trade.ResultRetcode());
     }
  }
// Germany: session close = close of the M15 bar starting 17:15 Berlin (Xetra close 17:30); act 09:00-09:59 Berlin
void GerDipStep()
  {
   datetime nowU = ServerToUTC(TimeCurrent());
   datetime ber = nowU + (IsEUDST(nowU) ? 2 : 1) * 3600;
   MqlDateTime b; TimeToStruct(ber, b);
   if(b.hour != 9 || b.day_of_week == 0 || b.day_of_week == 6) return;
   int key = b.year * 10000 + b.mon * 100 + b.day;
   if(key == g_gerDay) return;
   MqlRates h[];
   ArraySetAsSeries(h, false);
   int n = CopyRates(InpGER40, PERIOD_M15, 0, 96 * 150, h);
   if(n <= 0) return;
   double cl[]; datetime tm[];
   for(int i = 0; i < n; i++)
     {
      datetime u = ServerToUTC(h[i].time);
      datetime bt = u + (IsEUDST(u) ? 2 : 1) * 3600;
      MqlDateTime d; TimeToStruct(bt, d);
      if(d.hour != 17 || d.min != 15 || u + 900 > nowU) continue;
      int k = ArraySize(cl); ArrayResize(cl, k + 1); ArrayResize(tm, k + 1); cl[k] = h[i].close; tm[k] = u;
     }
   if(ArraySize(cl) < 102) { Print("GERDIP: not enough 15m history yet (needs ~105 sessions)"); return; }
   g_gerDay = key;
   DipDecide(InpGER40, InpMagicDipGer, InpDipMult, cl, tm, "GER");
  }
// Gold: daily bars (server midnight ~ 17:00 NY); act on the first tick of a new daily bar
void GoldDipStep()
  {
   if(StringLen(InpXAUUSD) == 0) return;
   MqlRates d[];
   ArraySetAsSeries(d, false);
   int n = CopyRates(InpXAUUSD, PERIOD_D1, 0, 160, d);
   if(n < 105) return;
   int key = (int)(d[n - 1].time / 86400);
   if(key == g_xauDipDay) return;
   g_xauDipDay = key;
   double cl[]; datetime tm[];
   ArrayResize(cl, n - 1); ArrayResize(tm, n - 1);
   for(int i = 0; i < n - 1; i++) { cl[i] = d[i].close; tm[i] = ServerToUTC(d[i].time) + 86400; }   // close time of each bar
   DipDecide(InpXAUUSD, InpMagicDipGold, InpDipMult, cl, tm, "XAU");
  }

//  M) VIX brake + Bitcoin dip-buy (v1.20)
void UpdateVix()
  {
   if(TimeCurrent() - g_vixChecked < 3 * 3600) return;     // refresh every 3 hours
   g_vixChecked = TimeCurrent();
   datetime ny = UTCToNY(ServerToUTC(TimeCurrent()));
   int cutoff = DateKey(ny - 86400);                         // up to yesterday's close (New York date)
   double v[];
   int n = YahooDaily("%5EVIX", cutoff, v);
   if(n <= 0) { Print("VIX: could not fetch (WebRequest to query1.finance.yahoo.com allowed?) - keeping last state"); return; }
   bool was = g_vixHigh;
   g_vixHigh = v[n - 1] > InpVixHigh;
   if(g_vixHigh != was) Notify(StringFormat("VIX BRAKE %s (VIX close %.1f)", g_vixHigh ? "ON - new trades at half size" : "OFF", v[n - 1]));
  }
void BtcDipStep()
  {
   MqlRates d[];
   ArraySetAsSeries(d, false);
   int n = CopyRates(InpBTC, PERIOD_D1, 0, 120, d);
   if(n < 60) return;
   int key = (int)(d[n - 1].time / 86400);
   if(key == g_btcDay) return;
   g_btcDay = key;
   double cl[]; datetime tm[];
   ArrayResize(cl, n - 1); ArrayResize(tm, n - 1);
   for(int i = 0; i < n - 1; i++) { cl[i] = d[i].close; tm[i] = ServerToUTC(d[i].time) + 86400; }
   DipDecide(InpBTC, InpMagicBtc, InpBtcMult, cl, tm, "BTC", 50, 10);
  }

//  N) Gold turn-of-month (v1.21) - works on the server-date of the current daily bar
bool IsWeekday(datetime t) { MqlDateTime d; TimeToStruct(t, d); return d.day_of_week >= 1 && d.day_of_week <= 5; }
bool IsLastWeekdayOfMonth(datetime t)
  {
   MqlDateTime d; TimeToStruct(t, d);
   if(!IsWeekday(t)) return false;
   for(datetime x = t + 86400; ; x += 86400)
     {
      MqlDateTime e; TimeToStruct(x, e);
      if(e.mon != d.mon) return true;
      if(IsWeekday(x)) return false;
     }
   return false;
  }
int WeekdayOfMonth(datetime t)   // 1 = first weekday of the month
  {
   MqlDateTime d; TimeToStruct(t, d);
   int k = 0;
   for(int day = 1; day <= d.day; day++)
     {
      MqlDateTime e = d; e.day = day; e.hour = 12; e.min = 0; e.sec = 0;
      if(IsWeekday(StructToTime(e))) k++;
     }
   return k;
  }
void GoldTomStep()
  {
   if(StringLen(InpXAUUSD) == 0) return;
   datetime bar = iTime(InpXAUUSD, PERIOD_D1, 0);
   if(bar == 0) return;
   int key = (int)(bar / 86400);
   if(key == g_gtomDay) return;
   g_gtomDay = key;
   datetime day = bar + 12 * 3600;                       // midday of the bar's server date
   bool have = HasMagicPosition(InpMagicGoldTom);
   int wd = WeekdayOfMonth(day);
   if(have && !IsLastWeekdayOfMonth(day) && wd > InpGoldTomDays)
     { CloseMagic(InpMagicGoldTom, "GOLD TURN-OF-MONTH closed"); return; }
   if(!have && IsLastWeekdayOfMonth(day))
     {
      double lots = LotsForNotional(InpXAUUSD, InpGoldTomMult * SizeMult());
      if(lots <= 0) { Print("XAUTOM skip: size too small"); return; }
      trade.SetExpertMagicNumber(InpMagicGoldTom);
      if(trade.Buy(lots, InpXAUUSD, 0, 0, 0, "XAUTOM"))
        {
         LogLine(StringFormat("open,XAUTOM,%s,1,%.2f,,%.2f,,,", InpXAUUSD, lots, trade.ResultPrice()));
         Notify(StringFormat("GOLD TURN-OF-MONTH BUY %.2f lots - held through the first %d weekdays", lots, InpGoldTomDays));
        }
      else PrintFormat("XAUTOM order failed: %d", trade.ResultRetcode());
     }
  }

//+------------------------------------------------------------------+
//  O) Big-tech stocks: earnings drift + dips (v1.22) - acts once per NY trading day, 15:50-15:58 NY
double PosNotional(ulong t)
  {
   if(!PositionSelectByTicket(t)) return 0;
   string sym = PositionGetString(POSITION_SYMBOL);
   double px = PositionGetDouble(POSITION_PRICE_CURRENT);
   double tv = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE), ts = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   if(px <= 0 || tv <= 0 || ts <= 0) return 0;
   return PositionGetDouble(POSITION_VOLUME) * px / ts * tv;
  }
double StockExposure()
  {
   double x = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      long mg = PositionGetInteger(POSITION_MAGIC);
      if(mg == InpMagicDrift || mg == InpMagicStkDip) x += PosNotional(t);
     }
   return x;
  }
int CountMagic(long magic)
  {
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     { ulong t = PositionGetTicket(i); if(t != 0 && PositionGetInteger(POSITION_MAGIC) == magic) n++; }
   return n;
  }
bool HasMagicSym(long magic, string sym)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     { ulong t = PositionGetTicket(i); if(t != 0 && PositionGetInteger(POSITION_MAGIC) == magic && PositionGetString(POSITION_SYMBOL) == sym) return true; }
   return false;
  }
// open a stock trade within the exposure cap; dir +1 buy / -1 sell
bool StockOpen(string sym, int dir, double mult, long magic, string tag, string info)
  {
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   double room = eq * InpStockCapPct / 100.0 - StockExposure();
   double want = eq * mult * SizeMult();
   if(room < want * 0.5) { PrintFormat("%s %s skipped: stock exposure cap (room %.0f)", tag, sym, room); return false; }
   double lots = LotsForNotional(sym, MathMin(want, room) / eq);
   if(lots <= 0) { PrintFormat("%s %s skipped: size too small or no margin", tag, sym); return false; }
   trade.SetExpertMagicNumber(magic);
   bool ok = dir > 0 ? trade.Buy(lots, sym, 0, 0, 0, tag) : trade.Sell(lots, sym, 0, 0, 0, tag);
   if(ok)
     {
      LogLine(StringFormat("open,%s,%s,%d,%.2f,,%.2f,,%s", tag, sym, dir, lots, trade.ResultPrice(), info));
      Notify(StringFormat("%s %s %s %.2f lots (%s)", tag, dir > 0 ? "BUY" : "SELL", sym, lots, info));
     }
   else PrintFormat("%s order failed on %s: %d", tag, sym, trade.ResultRetcode());
   return ok;
  }
void StocksStep()
  {
   datetime ny = UTCToNY(ServerToUTC(TimeCurrent()));
   datetime nyDay = ny - (ny % 86400);
   int mins = (int)((ny % 86400) / 60);
   if(!IsTradingDayNY(nyDay) || mins < 15 * 60 + 50 || mins > 15 * 60 + 58) return;
   int key = DateKey(nyDay);
   if(key == g_stkDay) return;
   g_stkDay = key;
   // 1) exits
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      long mg = PositionGetInteger(POSITION_MAGIC);
      if(mg != InpMagicDrift && mg != InpMagicStkDip) continue;
      string sym = PositionGetString(POSITION_SYMBOL);
      int held = iBarShift(sym, PERIOD_D1, (datetime)PositionGetInteger(POSITION_TIME), false);   // sessions since entry day
      if(mg == InpMagicDrift)
        {
         if(held >= InpDriftHold) { trade.PositionClose(t); Notify(StringFormat("DRIFT %s closed after %d sessions", sym, held)); }
         continue;
        }
      double c[]; ArraySetAsSeries(c, true);
      if(CopyClose(sym, PERIOD_D1, 0, 5, c) < 5) continue;
      double last = SymbolInfoDouble(sym, SYMBOL_BID); if(last > 0) c[0] = last;
      double sma5 = (c[0] + c[1] + c[2] + c[3] + c[4]) / 5.0;
      if(c[0] > sma5 || held >= 10) { trade.PositionClose(t); Notify(StringFormat("STOCK DIP %s closed (%d sessions)", sym, held)); }
     }
   // 2) entries
   for(int s = 0; s < ArraySize(g_stkSyms); s++)
     {
      string sym = g_stkSyms[s];
      MqlRates r[]; ArraySetAsSeries(r, false);
      int need = MathMax(InpStkDipSma, 21) + 2;
      int n = CopyRates(sym, PERIOD_D1, 0, need, r);
      if(n < 23) { PrintFormat("STOCKS: not enough daily history for %s yet", sym); continue; }
      int L = n - 1;                                      // today's (unfinished) bar
      double last = SymbolInfoDouble(sym, SYMBOL_BID);
      if(last <= 0) last = r[L].close;
      double prev = r[L - 1].close;
      if(prev <= 0) continue;
      if(InpTradeDrift && CountMagic(InpMagicDrift) < InpDriftMax && !HasMagicSym(InpMagicDrift, sym))
        {
         double gap = (r[L].open / prev - 1) * 100.0, move = (last / prev - 1) * 100.0;
         double av = 0; for(int i = L - 20; i < L; i++) av += (double)r[i].tick_volume; av /= 20.0;
         if(MathAbs(gap) > InpDriftGap && av > 0 && (double)r[L].tick_volume > InpDriftVolMult * av && move != 0)
            StockOpen(sym, move > 0 ? 1 : -1, InpDriftMult, InpMagicDrift, "DRIFT",
                      StringFormat("gap %.1f%%, day %.1f%%, vol x%.1f", gap, move, (double)r[L].tick_volume / av));
        }
      if(InpTradeStkDip && CountMagic(InpMagicStkDip) < InpStkDipMax && !HasMagicSym(InpMagicStkDip, sym))
        {
         if(n < InpStkDipSma + 2) { PrintFormat("STOCK DIP: %s needs %d daily bars (has %d)", sym, InpStkDipSma + 1, n); continue; }
         double cl[]; ArrayResize(cl, n);
         for(int i = 0; i < n; i++) cl[i] = r[i].close;
         cl[L] = last;
         double sma = 0; for(int i = L - InpStkDipSma + 1; i <= L; i++) sma += cl[i]; sma /= InpStkDipSma;
         double rsi = WilderRsi(cl, 2, L);
         if(cl[L] > sma && rsi < InpStkDipRsi)
            StockOpen(sym, 1, InpStkDipMult, InpMagicStkDip, "STKDIP", StringFormat("RSI2 %.1f, above %d-day avg", rsi, InpStkDipSma));
        }
     }
  }

//+------------------------------------------------------------------+
//  log every closing deal of this EA's strategies
void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &req, const MqlTradeResult &res)
  {
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;
   if(!HistoryDealSelect(trans.deal)) return;
   long mg = HistoryDealGetInteger(trans.deal, DEAL_MAGIC);
   if(mg != InpMagicNews && mg != InpMagicNas && mg != InpMagicGold && mg != InpMagicSom && mg != InpMagicOil && mg != InpMagicPreHol && mg != InpMagicAft && mg != InpMagicJp && mg != InpMagicTech && mg != InpMagicDipGer && mg != InpMagicDipGold && mg != InpMagicBtc && mg != InpMagicGoldTom && mg != InpMagicDrift && mg != InpMagicStkDip) return;
   if(HistoryDealGetInteger(trans.deal, DEAL_ENTRY) != DEAL_ENTRY_OUT) return;
   if(mg == InpMagicGold && HistoryDealGetInteger(trans.deal, DEAL_REASON) == DEAL_REASON_SL)
     {
      GlobalVariableSet(GOLD_ARMED_GV, 0);
      Notify("GOLD stopped out - waiting for the signal to turn off and on again before re-entering");
     }
   string sym = HistoryDealGetString(trans.deal, DEAL_SYMBOL);
   double pnl = HistoryDealGetDouble(trans.deal, DEAL_PROFIT) + HistoryDealGetDouble(trans.deal, DEAL_SWAP) +
                HistoryDealGetDouble(trans.deal, DEAL_COMMISSION);
   int digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
   LogLine(StringFormat("close,%s,%s,,%.2f,,%s,,pnl %.2f", mg == InpMagicNas ? "NASDAQ" : (mg == InpMagicGold ? "GOLD" : (mg == InpMagicSom ? "SOM" : (mg == InpMagicOil ? "OIL" : (mg == InpMagicPreHol ? "PREHOL" : (mg == InpMagicAft ? "NASAFT" : (mg == InpMagicJp ? "JPDIP" : (mg == InpMagicTech ? "TECH" : (mg == InpMagicDipGer ? "GERDIP" : (mg == InpMagicDipGold ? "XAUDIP" : (mg == InpMagicBtc ? "BTCDIP" : (mg == InpMagicGoldTom ? "XAUTOM" : (mg == InpMagicDrift ? "DRIFT" : (mg == InpMagicStkDip ? "STKDIP" : "NEWS"))))))))))))), sym,
                        HistoryDealGetDouble(trans.deal, DEAL_VOLUME),
                        DoubleToString(HistoryDealGetDouble(trans.deal, DEAL_PRICE), digits), pnl));
   if((InpShadow || InpNasImprove) && mg == InpMagicNas) ShadowClose(pnl, HistoryDealGetDouble(trans.deal, DEAL_PRICE));
  }
//+------------------------------------------------------------------+
