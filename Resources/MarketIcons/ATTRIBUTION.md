BTC, ETH and HYPE identity icons were retrieved from Hyperliquid's public coin-icon assets on 2026-11-02:

- https://app.hyperliquid.xyz/coins/BTC.svg
- https://app.hyperliquid.xyz/coins/ETH.svg
- https://app.hyperliquid.xyz/coins/HYPE.svg

The marks identify the corresponding assets. They are bundled locally and are not fetched when the app runs. The XAU gold-bullion symbol is drawn by this project.

The bundled ETH mark adapts those paths with a blue circular background and white facets for legibility at toolbar size.

The optional NVDA, BNB, XRP, DOGE, ADA, LINK, DOT and LTC vector marks come from [Simple Icons](https://github.com/simple-icons/simple-icons/tree/32e030086fdc605196391aab28519b14dc4295b4/icons) (CC0 project; individual trademarks remain with their owners). The app rasterizes them into its pixel grid only when rendering the corresponding selected contract.

`BinanceAssets.json` indexes selected contracts’ original asset artwork paths from the [public Binance asset directory](https://www.binance.com/bapi/asset/v2/public/asset/asset/get-all-asset) as of 2026-11-21, joined against the active USDT perpetual list. It contains URLs, no artwork; only configured contracts can trigger a download from `bin.bnbstatic.com`.

Other configured contracts first look up their logo id through TradingView symbol search (`symbol-search.tradingview.com`) and download the small SVG from `s3-symbol-logo.tradingview.com`; nothing is bundled. Binance artwork is the fallback.

QQQ uses the [blue Invesco vector](https://s3-symbol-logo.tradingview.com/invesco--big.svg) shown for [BINANCE:QQQUSDT.P on TradingView](https://www.tradingview.com/symbols/BINANCE-QQQUSDT.P/). Its background is cropped to the same circle as the TradingView badge and rasterized locally on selection. The 龙虾 artwork URL is from Binance Alpha’s public token index (ALPHA_772), matched to the exact `龙虾USDT` contract.
