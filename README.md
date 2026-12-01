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


## Deriv MT5 compatibility

This project targets Deriv MT5. Deriv confirms that MQL5 Expert Advisors run in its desktop trading terminal; they do not run inside the Deriv/MT5 mobile app or web terminal. The phone controller planned for this project will send remote commands to the computer/VPS where the EA is running; it will not make the EA execute locally on Android.

Before enabling the EA, confirm the exact gold symbol in your own Deriv MT5 Market Watch. Right-click the gold instrument and open **Specification**. Symbol names and trading conditions can vary by account and instrument. The EA's `InpTradeSymbol` must match the exact Market Watch name.

Check these Deriv symbol details before demo testing:
- Exact symbol name (for example, XAUUSD or a broker-specific variant)
- Minimum volume and volume step
- Contract size and tick value
- Minimum stop distance
- Current spread and trading hours

The EA reads minimum volume, volume step, point size, stop distance, and profit/loss estimates from the connected MT5 symbol at runtime. It skips a trade when its minimum-volume check indicates the minimum lot would exceed the configured risk budget. A 0.5% risk setting is a target, not a guarantee of exact realised loss; gaps, slippage, and execution conditions can change results.

Deriv's own guidance recommends understanding the EA and testing it on a demo account first. See:
- [Deriv MT5 platform](https://deriv.com/trading-platforms/deriv-mt5)
- [Deriv trading specifications](https://deriv.com/trading-specifications)
- [Deriv Expert Advisor guidance](https://deriv.com/terms-and-conditions/trading-terms)
