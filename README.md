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


## Remote phone control (first bridge version)

The `RemoteControl` folder contains a small Windows companion server and phone-friendly control page. It uses only Python's standard library.

### What it does
- Sends START / STOP NEW TRADES commands to the EA through MT5's shared Common\Files folder.
- Displays whether the EA is loaded, whether new entries are enabled, the configured symbol, timeframe and risk.
- Uses a randomly generated bearer token stored in `RemoteControl/control.token` on first launch.
- The server binds to `127.0.0.1` only. Do not change it to listen publicly.

### Windows setup
1. Install Python 3 on the laptop if it is not already installed.
2. Copy or clone this repository onto the Windows laptop.
3. Open `RemoteControl` and double-click `start_bridge.bat`. Keep its window open. It prints the access token; keep that token private.
4. In MT5, compile the latest `MT5/GoldSniperEA.mq5` in MetaEditor and attach it to an XAUUSDm M5 chart. Enable Algo Trading. The EA starts disabled unless an ENABLE command is present.
5. On the same laptop, open `http://127.0.0.1:8765` and enter the token to verify the page.

### Phone access over a private network
For access away from home, install and sign in to Tailscale on both the Windows laptop and Android phone using the same private tailnet. Use Tailscale Serve to publish the local port 8765 to your tailnet over HTTPS, following Tailscale's current Serve instructions. Then open the private HTTPS address shown by Tailscale on the phone and enter the token. Do not use public port forwarding or expose this server directly to the internet.

### Important safety notes
- STOP NEW TRADES prevents new entries; it does not close an open trade. Existing stop-loss and take-profit orders remain with the broker.
- The laptop, MT5 terminal, internet connection, bridge window and Tailscale must remain running for remote control.
- This is a first control bridge, not a native Android APK and not a cloud service. The phone uses its browser and can add the page to its home screen.
- The EA source has not yet been compiled or backtested. Test on a Deriv demo account before considering live use. No profit target or win rate is guaranteed.


## Native Android controller project

The `android/` folder contains the first native Android controller app (Kotlin, minimum Android 6.0). It connects to the Windows bridge over a private HTTPS address and provides START EA, STOP NEW TRADES and status refresh controls. It does not run MetaTrader or the trading EA on the phone.

### Build the APK with GitHub Actions
1. Open the repository's **Actions** tab.
2. Select **Build GoldSniper Android APK**.
3. If no run has started, choose **Run workflow**.
4. Open the completed run and download the `GoldSniper-AI-debug-apk` artifact. Extract the ZIP to get `app-debug.apk`.
5. Install the APK on Android. Android may ask you to allow installation from that source.

The app requires the Windows bridge to be running and a private HTTPS Tailscale Serve address. Paste that address and the bridge's private token into the app. Never publish the token or expose the bridge to the public internet.

This is an initial debug build, not a Play Store-signed release. Validate it with a Deriv demo account before any live use.
