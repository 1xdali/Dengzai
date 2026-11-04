# 创作页汇率胶囊（4.0）

胶囊显示 USD/CNY 日参考汇率，明确标记“日参考”。它不是实时成交价，也不使用 USDT 或离岸 CNH 替代 CNY。新浪已从应用代码移除。

## 数据来源

首选 [Frankfurter](https://frankfurter.dev/) 的 ECB 数据：`https://api.frankfurter.dev/v2/rate/USD/CNY?providers=ecb`。
备用为 [欧洲央行官方 XML](https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml)。官方数据以 EUR 为基准，按 `EUR/CNY ÷ EUR/USD` 换算 CNY/USD，保留原发布日期。欧洲央行在工作日发布参考汇率，周末与休市日保留最近发布日期。

两路均无需 API Key。2026-11-04 本机通过原生 URLSession 实测，两路均返回 2026-11-03 的参考数据，显示值同为 6.6723；这是验证记录，不是固定写入应用的价格。

## 网络与缓存

- 成功获取后缓存六小时；缓存和请求预算跨页面、重启保留，不因反复打开编辑器而重发请求。
- 两路来源分别持久化冷却期限。主来源失败或受限时使用独立备用服务，不通过更换同服务域名绕过限制。
- 403/418 至少冷却半小时，429 至少五分钟，保留服务器更长的 Retry-After；双源都失败时有限退避，保留有效旧数据，没有数据时显示破折号。
- 来源日期不得在未来或超过十天；超过七天的缓存降低明度。不会把下载时间改成发布日期。
- 隐藏后不发起后续轮次；已经开始的一轮可以完成并写入缓存，避免快速切页不断取消导致始终取不到数据。对象释放会取消任务。
- 旧版本新浪的全局冷却不带入新来源；旧盘中缓存不混入新的日参考链路。
- 与币安行情完全独立，不增加币安请求。URLSession 查询异步执行，单接口八秒超时。

实现：`ForeignExchange.swift` 管理可见性、缓存和全局请求预算，`ForeignExchangeFallback.swift` 管理双通道、校验和各自冷却，`ForeignExchangeCapsule.swift` 负责显示。保留辅助功能说明，不显示 hover 提示。

验证覆盖 USD/CNY 方向、XML 交叉换算、未来/过旧/无效数据、双源切换、缓存恢复、限流持久化和避免请求风暴。`tools/ForeignExchangeLiveProbe.swift` 每路只请求一次，不循环重试；原生窄窗检查使用本地提供者。
