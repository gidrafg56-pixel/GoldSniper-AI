//+------------------------------------------------------------------+
//| GoldSniper AI - XAUUSD Expert Advisor                            |
//| Portable MQL5 source; runs inside MetaTrader 5.                  |
//| Version 1.00                                                     |
//+------------------------------------------------------------------+
#property copyright "GoldSniper AI"
#property version   "1.00"
#property strict
#property description "EMA 20/50/200 + RSI + ADX + ATR risk-managed EA."

#include <Trade/Trade.mqh>
CTrade trade;

//--- Trading and risk
input string InpTradeSymbol       = "";        // Blank = auto-detect broker gold symbol; or enter exact symbol
input ENUM_TIMEFRAMES InpTimeframe = PERIOD_M5;
input double InpRiskPercent       = 0.5;       // Equity risk per trade
input double InpRewardRisk        = 1.0;       // 1:1 reward/risk
input ulong  InpMagicNumber       = 20261202;
input int    InpMaxSpreadPoints   = 100;       // 0 disables spread filter
input int    InpDeviationPoints  = 30;
input bool   InpOneTradePerDay   = true;
input bool   InpStartEnabled      = false;      // Safe default: wait for phone/app enable command
input bool   InpAllowBuy         = true;
input bool   InpAllowSell        = true;

//--- Strategy
input int InpFastEMA              = 20;
input int InpMediumEMA            = 50;
input int InpSlowEMA              = 200;
input int InpRSIPeriod            = 14;
input double InpBuyRSIMin         = 52.0;
input double InpSellRSIMax        = 48.0;
input int InpADXPeriod            = 14;
input double InpMinADX            = 20.0;
input int InpATRPeriod            = 14;
input double InpATRStopMultiplier = 1.5;

//--- Handles and state
int hFast = INVALID_HANDLE;
int hMedium = INVALID_HANDLE;
int hSlow = INVALID_HANDLE;
int hRSI = INVALID_HANDLE;
int hADX = INVALID_HANDLE;
int hATR = INVALID_HANDLE;
datetime lastBarTime = 0;
bool tradingEnabled = false;
string TradeSymbol = "";

// Resolve the broker's gold symbol. An explicit input always takes priority.
// Automatic mode checks common gold names and broker suffix/prefix variants.
bool ResolveTradeSymbol()
{
   string requested = InpTradeSymbol;
   if(StringLen(requested) > 0)
   {
      if(SymbolSelect(requested, true))
      {
         TradeSymbol = requested;
         return true;
      }
      Print("Configured symbol not available: ", requested);
      return false;
   }

   int total = SymbolsTotal(false);
   int bestScore = -1;
   string best = "";
   for(int i = 0; i < total; ++i)
   {
      string name = SymbolName(i, false);
      string upper = name;
      StringToUpper(upper);
      int score = -1;

      if(upper == "XAUUSD") score = 100;
      else if(upper == "GOLD") score = 95;
      else if(StringFind(upper, "XAUUSD") >= 0) score = 90;
      else if(StringFind(upper, "GOLD") >= 0) score = 80;

      if(score > bestScore)
      {
         bestScore = score;
         best = name;
      }
   }

   if(best == "" || !SymbolSelect(best, true))
   {
      Print("No gold symbol found. Set InpTradeSymbol to the exact Market Watch symbol.");
      return false;
   }
   TradeSymbol = best;
   Print("Automatically selected broker gold symbol: ", TradeSymbol);
   return true;
}


// Phone bridge: command/status files live in MT5 Common\\Files.
void ProcessRemoteCommand()
{
   int h = FileOpen("GoldSniperAI.command", FILE_READ|FILE_TXT|FILE_COMMON|FILE_SHARE_READ|FILE_SHARE_WRITE);
   if(h != INVALID_HANDLE)
   {
      string command = FileReadString(h);
      FileClose(h);
      FileDelete("GoldSniperAI.command", FILE_COMMON);
      if(command == "ENABLE") tradingEnabled = true;
      else if(command == "DISABLE") tradingEnabled = false;
   }
}

void WriteRemoteStatus()
{
   int h = FileOpen("GoldSniperAI.status.json", FILE_WRITE|FILE_TXT|FILE_COMMON|FILE_SHARE_READ|FILE_SHARE_WRITE);
   if(h == INVALID_HANDLE) return;
   string state = tradingEnabled ? "enabled" : "disabled";
   string json = StringFormat("{\\"ea_loaded\\":true,\\"trading_enabled\\":%s,\\"broker\\":\\"%s\\",\\"server\\":\\"%s\\",\\"symbol\\":\\"%s\\",\\"timeframe\\":\\"%s\\",\\"risk_percent\\":%.2f,\\"server_time\\":\\"%s\\"}",
                              tradingEnabled ? "true" : "false",
                              AccountInfoString(ACCOUNT_COMPANY), AccountInfoString(ACCOUNT_SERVER), TradeSymbol,
                              EnumToString(InpTimeframe), InpRiskPercent,
                              TimeToString(TimeCurrent(), TIME_DATE|TIME_SECONDS));
   FileWriteString(h, json);
   FileClose(h);
}

bool GetValue(const int handle, const int buffer, const int shift, double &value)
{
   double data[];
   ArraySetAsSeries(data, true);
   if(CopyBuffer(handle, buffer, shift, 1, data) != 1)
      return false;
   value = data[0];
   return (value != EMPTY_VALUE);
}

bool IsNewBar()
{
   datetime t = iTime(TradeSymbol, InpTimeframe, 0);
   if(t <= 0 || t == lastBarTime)
      return false;
   lastBarTime = t;
   return true;
}

bool HasOurPosition()
{
   for(int i = PositionsTotal() - 1; i >= 0; --i)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == TradeSymbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
         return true;
   }
   return false;
}

bool TradedToday()
{
   if(!InpOneTradePerDay) return false;
   MqlDateTime now;
   TimeToStruct(TimeCurrent(), now);
   now.hour = 0; now.min = 0; now.sec = 0;
   datetime dayStart = StructToTime(now);
   if(!HistorySelect(dayStart, TimeCurrent())) return false;

   for(int i = HistoryDealsTotal() - 1; i >= 0; --i)
   {
      ulong deal = HistoryDealGetTicket(i);
      if(deal == 0) continue;
      if(HistoryDealGetString(deal, DEAL_SYMBOL) != TradeSymbol) continue;
      if((ulong)HistoryDealGetInteger(deal, DEAL_MAGIC) != InpMagicNumber) continue;
      if((ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal, DEAL_ENTRY) == DEAL_ENTRY_IN)
         return true;
   }
   return false;
}

double NormalizeVolume(double volume)
{
   double vmin = SymbolInfoDouble(TradeSymbol, SYMBOL_VOLUME_MIN);
   double vmax = SymbolInfoDouble(TradeSymbol, SYMBOL_VOLUME_MAX);
   double step = SymbolInfoDouble(TradeSymbol, SYMBOL_VOLUME_STEP);
   if(step <= 0.0) return 0.0;
   volume = MathMin(vmax, volume);
   volume = MathFloor(volume / step + 1e-9) * step;
   int digits = 2;
   if(step >= 1.0) digits = 0;
   else if(step >= 0.1) digits = 1;
   else if(step >= 0.01) digits = 2;
   else if(step >= 0.001) digits = 3;
   else digits = 4;
   return NormalizeDouble(volume, digits);
}

// Uses broker-side profit calculation to estimate the loss for one lot.
// If minimum lot would exceed the risk budget, the trade is skipped.
double CalculateSafeVolume(const ENUM_ORDER_TYPE orderType,
                           const double entry, const double stopLoss)
{
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   double riskMoney = equity * InpRiskPercent / 100.0;
   if(riskMoney <= 0.0) return 0.0;

   double oneLotProfit = 0.0;
   if(!OrderCalcProfit(orderType, TradeSymbol, 1.0, entry, stopLoss, oneLotProfit))
      return 0.0;
   double oneLotLoss = MathAbs(oneLotProfit);
   if(oneLotLoss <= 0.0) return 0.0;

   double rawVolume = riskMoney / oneLotLoss;
   double volume = NormalizeVolume(rawVolume);
   double minVolume = SymbolInfoDouble(TradeSymbol, SYMBOL_VOLUME_MIN);
   if(volume < minVolume || volume <= 0.0)
      return 0.0;

   double minLotProfit = 0.0;
   if(!OrderCalcProfit(orderType, TradeSymbol, minVolume, entry, stopLoss, minLotProfit))
      return 0.0;
   if(MathAbs(minLotProfit) > riskMoney)
      return 0.0;

   return volume;
}

int OnInit()
{
   if(InpRiskPercent <= 0.0 || InpRiskPercent > 2.0 ||
      InpRewardRisk <= 0.0 || InpATRStopMultiplier <= 0.0)
   {
      Print("Invalid risk or stop settings. Risk must be >0 and <=2%.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(!ResolveTradeSymbol())
      return INIT_FAILED;

   hFast   = iMA(TradeSymbol, InpTimeframe, InpFastEMA, 0, MODE_EMA, PRICE_CLOSE);
   hMedium = iMA(TradeSymbol, InpTimeframe, InpMediumEMA, 0, MODE_EMA, PRICE_CLOSE);
   hSlow   = iMA(TradeSymbol, InpTimeframe, InpSlowEMA, 0, MODE_EMA, PRICE_CLOSE);
   hRSI    = iRSI(TradeSymbol, InpTimeframe, InpRSIPeriod, PRICE_CLOSE);
   hADX    = iADX(TradeSymbol, InpTimeframe, InpADXPeriod);
   hATR    = iATR(TradeSymbol, InpTimeframe, InpATRPeriod);

   if(hFast == INVALID_HANDLE || hMedium == INVALID_HANDLE ||
      hSlow == INVALID_HANDLE || hRSI == INVALID_HANDLE ||
      hADX == INVALID_HANDLE || hATR == INVALID_HANDLE)
   {
      Print("Indicator initialization failed.");
      return INIT_FAILED;
   }

   tradingEnabled = InpStartEnabled;
   ProcessRemoteCommand();
   EventSetTimer(2);
   WriteRemoteStatus();

   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpDeviationPoints);
   trade.SetTypeFillingBySymbol(TradeSymbol);
   Print("GoldSniper AI initialized for ", TradeSymbol,
         " on ", EnumToString(InpTimeframe),
         ". Auto-trading is subject to terminal permissions.");
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   if(hFast != INVALID_HANDLE) IndicatorRelease(hFast);
   if(hMedium != INVALID_HANDLE) IndicatorRelease(hMedium);
   if(hSlow != INVALID_HANDLE) IndicatorRelease(hSlow);
   if(hRSI != INVALID_HANDLE) IndicatorRelease(hRSI);
   if(hADX != INVALID_HANDLE) IndicatorRelease(hADX);
   if(hATR != INVALID_HANDLE) IndicatorRelease(hATR);
}

void OnTimer()
{
   ProcessRemoteCommand();
   WriteRemoteStatus();
}

void OnTick()
{
   ProcessRemoteCommand();
   if(!tradingEnabled) return;
   if(_Symbol != TradeSymbol && !SymbolSelect(TradeSymbol, true))
      return;
   if(!IsNewBar()) return;
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) ||
      !MQLInfoInteger(MQL_TRADE_ALLOWED) ||
      !AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))
      return;
   if(HasOurPosition() || TradedToday()) return;

   MqlTick tick;
   if(!SymbolInfoTick(TradeSymbol, tick)) return;

   double point = SymbolInfoDouble(TradeSymbol, SYMBOL_POINT);
   int digits = (int)SymbolInfoInteger(TradeSymbol, SYMBOL_DIGITS);
   if(point <= 0.0) return;
   if(InpMaxSpreadPoints > 0)
   {
      double spread = (tick.ask - tick.bid) / point;
      if(spread > InpMaxSpreadPoints) return;
   }

   // Closed candle values only: shift 1 avoids acting on an unfinished candle.
   double emaFast, emaMedium, emaSlow, rsi, adx, atr;
   if(!GetValue(hFast, 0, 1, emaFast) ||
      !GetValue(hMedium, 0, 1, emaMedium) ||
      !GetValue(hSlow, 0, 1, emaSlow) ||
      !GetValue(hRSI, 0, 1, rsi) ||
      !GetValue(hADX, 0, 1, adx) ||
      !GetValue(hATR, 0, 1, atr))
      return;

   if(atr <= 0.0 || adx < InpMinADX) return;

   double close1 = iClose(TradeSymbol, InpTimeframe, 1);
   if(close1 <= 0.0) return;

   bool buySignal = InpAllowBuy && emaFast > emaMedium &&
                    emaMedium > emaSlow && close1 > emaFast &&
                    rsi >= InpBuyRSIMin;
   bool sellSignal = InpAllowSell && emaFast < emaMedium &&
                     emaMedium < emaSlow && close1 < emaFast &&
                     rsi <= InpSellRSIMax;

   if(!buySignal && !sellSignal) return;

   double stopDistance = atr * InpATRStopMultiplier;
   double minStop = (double)SymbolInfoInteger(TradeSymbol, SYMBOL_TRADE_STOPS_LEVEL) * point;
   stopDistance = MathMax(stopDistance, minStop + 2.0 * point);

   if(buySignal)
   {
      double entry = tick.ask;
      double sl = NormalizeDouble(entry - stopDistance, digits);
      double tp = NormalizeDouble(entry + stopDistance * InpRewardRisk, digits);
      double volume = CalculateSafeVolume(ORDER_TYPE_BUY, entry, sl);
      if(volume <= 0.0)
      {
         Print("BUY skipped: minimum volume would exceed the risk budget.");
         return;
      }
      if(!trade.Buy(volume, TradeSymbol, 0.0, sl, tp, "GoldSniper AI BUY"))
         Print("BUY failed: ", trade.ResultRetcodeDescription());
   }
   else if(sellSignal)
   {
      double entry = tick.bid;
      double sl = NormalizeDouble(entry + stopDistance, digits);
      double tp = NormalizeDouble(entry - stopDistance * InpRewardRisk, digits);
      double volume = CalculateSafeVolume(ORDER_TYPE_SELL, entry, sl);
      if(volume <= 0.0)
      {
         Print("SELL skipped: minimum volume would exceed the risk budget.");
         return;
      }
      if(!trade.Sell(volume, TradeSymbol, 0.0, sl, tp, "GoldSniper AI SELL"))
         Print("SELL failed: ", trade.ResultRetcodeDescription());
   }
}
//+------------------------------------------------------------------+
