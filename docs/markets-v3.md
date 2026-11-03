# 灯仔 3.0：永续合约行情

## 产品行为

时钟上方只用一行显示币种图标、名称、价格和涨跌幅，不绘制 K 线。行情文字直接使用时钟本体的背景，没有独立条形底色或描边；左右切换箭头各为独立圆形按钮。来源、连接状态和更新时间移入悬停提示；断线缓存报价会降低明度，右键可重连。左右箭头循环切换 BTC、ETH、HYPE、XAU，显示当前合约最新成交价与滚动 24 小时涨跌幅；全部是币安 USDT 永续合约。

- BTCUSDT → `BINANCE:BTCUSDT.P`
- ETHUSDT → `BINANCE:ETHUSDT.P`
- HYPEUSDT → `BINANCE:HYPEUSDT.P`
- XAUUSDT → `BINANCE:XAUUSDT.P`（黄金合约）

价格使用 USDT 计价，不是标记价格、指数价格或黄金现货报价。24 小时涨跌幅上涨绿色、下跌红色，同时保留正负号。价格读数按同一合约的相邻报价短暂闪绿或闪红，停留约 0.35 秒后用约 0.65 秒淡回白色；价格未变不闪，切换合约或首次报价只建立基准。减少动态效果时不做渐变动画。切换时即时读取缓存，行情栏尺寸固定，不用价格动画改变窗口大小。支持原来的五套配色、三个窗口尺寸、圆润/电子数字以及白底红盘。

时钟设置新增「显示合约行情」，默认开启，并记住最后选择的合约。关闭后恢复原来时钟尺寸。文本模式与文本主题保持原样。

## 数据与 IP 请求控制

[币安官方 USD-M 合约市场推送文档](https://developers.binance.info/en/docs/catalog/core-trading-derivatives-trading-usd-s-m-futures/api/ws-streams/market)提供单标的 ticker 和多路复用连接。每个 ticker 给出最新价与滚动 24 小时涨跌幅。

实际连接为一条公开 WebSocket，订阅四个 `symbol@ticker`：

```
wss://fstream.binance.com/market/stream?streams=btcusdt@ticker/ethusdt@ticker/hypeusdt@ticker/xauusdt@ticker
```

正常运行没有 REST 请求，没有 K 线订阅，没有账户密钥、订单接口或全市场扫描。左右切换只切本地选择，不重建连接或发订阅指令。仅选择的合约更新行情界面，其余三个进入容量固定的内存缓存。

- 进入文本/设置页、窗口不可见或关闭行情开关时取消订阅。
- 重新连接最少间隔 10 秒，普通失败后按 10 / 20 / 40 / 80 / 160 / 300 秒退避。
- 收到握手 HTTP 429 / 418 时保留 Retry-After 等待期限；429 默认至少暂停 120 秒，418 默认至少暂停 1800 秒，更长的服务器等待值完整保留。
- 连接预算和限流截止时间落入本机偏好，手动重试、切换开关、反复切页或重启应用都不能跳过期限。已取消的旧连接若仍返回限流，也记录其期限。
- 应用不更换域名、IP 或代理绕过限制。断网显示重连/延迟；限流显示「限流暂停」，保留最后真实报价，无数据时显示破折号，不填模拟价格。

这些措施约束灯仔自己的请求，不能保证同一 IP 上其他应用产生的请求不会触发交易所限制。限流原因与规则以[币安官方说明](https://developers.binance.com/en/docs/products/derivatives-trading-usds-futures/general-info)为准。

## TradingView 桌面版

点击行情主体打开 Mac 版 TradingView；若应用已运行，则复用现有进程并明确激活到前台，不传入图表链接、不切换标的、不修改剪贴板。左右箭头只切换灯仔里的合约。若没有安装桌面版，则显示提示，不自动改用网页。

币种图标在构建时打包：BTC、ETH、HYPE 使用本地 SVG，XAU 使用原生金条图形，行情切换不下载图标。图标来源列在 `Resources/MarketIcons/ATTRIBUTION.md`。

## 代码职责

- `Sources/MarketData.swift`：标的、行情解析、WebSocket、重连/限流等待策略和格式化。
- `Sources/MarketStore.swift`：单连接生命周期、四标的缓存、当前选择、过期消息隔离与等待期限持久化。
- `Sources/MarketTickerView.swift`：行情栏、左右切换、点击反馈和设置开关。
- `Sources/TradingViewLauncher.swift`：桌面应用唤起。

时钟每秒刷新与行情状态相互独立，行情更新不通知文本编辑页面。不将网络逻辑放进时钟视图或全局秒级定时器。

## 验证和复现

- `zsh test.sh`：包含四标的格式/解析、缓存切换不增连接、忽略旧数据和已暂停连接回调、限流等待持久化及不能被连续点击绕过。
- `zsh test-window.sh`：设置完成返回所选模式、原生窗口反复切换、边框和草稿/计时保留。
- `tools/MarketLayoutProbe.swift`：隔离的确定性界面样本。验证三种大小下四标的尺寸一致，以及行情开关、电子数字和白底红盘。预览图中的数值仅用于排版，不是实时价格。
- `tools/MarketLiveProbe.swift`：显式手动运行的联网烟测，一条连接、零 REST、无重试；本次收到四个标的各两条真实推送，确认价格和事件时间更新。不要用它做循环压测。

布局烟测编译：

```sh
swiftc -parse-as-library -D WINDOW_TRANSITION_TEST -target arm64-apple-macos13.0 -module-cache-path .build/clang Sources/*.swift tools/MarketLayoutProbe.swift -o .build/market-layout-probe
.build/market-layout-probe
```

## 版本归档

开发期间曾生成以下 2.0 本地归档（不随仓库发布，也不作为当前版本的运行或回退要求）：

- `dist/releases/灯仔-2.0.app`：旧功能构建副本，归档版本号 2.0.0，重新做本地签名。
- `dist/releases/灯仔-2.0-source.zip`：引入本次行情代码之前的源码快照。

3.0 输出仍是 `dist/灯仔.app`，版本号 3.0.0。用户确认试用后，已安装至 `/Applications/灯仔.app`，并验证从该路径启动。替换时生成的旧版备份已按用户要求删除。

`dist/releases` 是本机备份，被 Git 忽略，不随源码提交。2026-11-03 审查进一步补齐切换标的后的时效判断、未来时间校验和等待中的对象释放；通用 Retry-After 解析集中到 HTTPRetryAfter.swift，币安自己的连接预算与退避规则保持独立。拖拽不会触发行情跳转或合约切换。

单行行情栏进一步收窄：标准尺寸宽度从 218 pt 调整为 186 pt，箭头和内容间距同步收紧。已在真实桌面验证 TradingView 前台激活、重复点击复用进程及剪贴板不变。
