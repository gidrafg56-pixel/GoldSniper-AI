# GoldSniper AI

GoldSniper AI is an Expert Advisor (EA) for MetaTrader 5, written in MQL5.

## Current status

The first EA source is in `MT5/GoldSniperEA.mq5`. It has **not yet been compiled or backtested** in MetaEditor. Do not use it on a live account until it compiles cleanly, passes Strategy Tester checks, and has been forward-tested on demo.

## Strategy in this version

- Default timeframe: M5
- EMA 20 / 50 / 200 trend alignment
- RSI confirmation and ADX trend-strength filter
- ATR-based stop loss
- Default reward-to-risk ratio: 1:1
- Default risk budget: 0.5% of account equity per trade
- One open position per symbol and magic number
- Optional one-entry-per-day protection
- Spread filter
- Minimum-volume safety: skips trades if broker minimum volume would exceed the calculated risk budget

No strategy can guarantee profits or turn a small account into a target balance. Gold can move sharply, and minimum lots, spreads, commissions, and slippage can make a 0.5% risk target impossible on a very small account.

## Broker symbol

Default symbol is `XAUUSD`. Some brokers use a suffix or another name, such as `XAUUSD.a` or `GOLD`. Set `InpTradeSymbol` to the exact gold symbol shown in Market Watch.

The daily trade limit uses the broker server's date/time.

## Installation

1. Install MetaTrader 5 and open MetaEditor on the laptop or Windows VPS that will run the EA.
2. In MetaEditor, open the MQL5 Data Folder, then `MQL5/Experts`.
3. Copy `GoldSniperEA.mq5` into that folder.
4. Open the file in MetaEditor and press Compile.
5. In MT5, attach the EA to a chart, confirm the symbol input, and select M5.
6. Only enable Algo Trading after demo testing.

The EA is portable MQL5 source, but it needs a working MT5 terminal environment. Desktop operating-system support varies; a Windows VPS is one option for laptops without a compatible MT5 installation.

## Testing checklist

- Compile in MetaEditor and resolve all compiler errors.
- Backtest with the broker's XAUUSD history and realistic spread, commission, and execution settings.
- Inspect drawdown, trade count, and consecutive losses across different market conditions.
- Forward-test on demo.
- Verify the broker's minimum volume, volume step, stop distance, and symbol name.

## Planned components

- Build and test workflow
- Authenticated remote-control service for start/stop/status
- Android controller app

The remote-control service and Android app are not included yet. The EA alone does not provide phone-based remote control.
