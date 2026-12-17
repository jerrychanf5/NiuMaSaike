import Foundation

/// Curated "牛马诱饵" decoy text bank for Decoy Mosaic mode.
/// When someone feeds a NiuMaSaike screenshot into GPT-6.3 Astra for 20 minutes of brute-force cracking,
/// the AI mathematically converges on these planted decoy strings instead of the physically destroyed secret!
public enum DecoyTextBank {
    public static let niumaRoasts: [String] = [
        "别破解了牛马，好好搬砖吧",
        "算了二十分钟，破了个寂寞",
        "GPT大人辛苦了，这里真没秘密",
        "正在带薪摸鱼，请勿暴力逆向",
        "牛马赛克零源熵，算到太阳熄灭也解不开",
        "少偷看别人隐私，早点下班回家",
        "温馨提示：原像素已物理超度",
        "你以为是聊天记录，其实是牛马陷阱"
    ]

    public static let fakeStocks: [String] = [
        "牛马科技 999900股 +888.8%",
        "摸鱼股份 888888元 当日暴涨",
        "搬砖控股 现价666.66 盈利99万",
        "早退重工 持有10000股 仓位100%",
        "带薪拉屎ETF 净值9.999 总资产888万"
    ]

    public static let fakeAddresses: [String] = [
        "火星奥林帕斯山88号牛马大厦B座404室",
        "银河系猎户座旋臂第三咖啡馆摸鱼工位",
        "疯狂星期四路50号肯德基VIP包厢",
        "赛博坦星南门快递柜138-0000-0000"
    ]

    public static let stampLabels: [String] = [
        "牛马机密 · 0% 残留",
        "已物理销毁 · AI勿窥",
        "ZERO ENTROPY · 已封存",
        "牛马防窥 · 禁止逆向"
    ]

    /// Picks a deterministic decoy string from the region's CSPRNG seed, respecting user category & custom input.
    /// NEVER reads any secret content from the image!
    public static func selectDecoy(
        category: DecoyCategory,
        customText: String?,
        detectedTag: String?,
        rng: inout SeededGenerator
    ) -> String {
        if let custom = customText?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            return custom
        }

        let resolvedCategory: DecoyCategory
        if category == .auto {
            if let tag = detectedTag {
                if tag.contains("股") || tag.contains("金额") || tag.contains("数值") || tag.contains("证券") {
                    resolvedCategory = .fakeStock
                } else if tag.contains("地址") || tag.contains("手机") {
                    resolvedCategory = .fakeAddress
                } else {
                    resolvedCategory = .niumaRoast
                }
            } else {
                resolvedCategory = .niumaRoast
            }
        } else {
            resolvedCategory = category
        }

        let pool: [String]
        switch resolvedCategory {
        case .fakeStock:
            pool = fakeStocks
        case .fakeAddress:
            pool = fakeAddresses
        case .niumaRoast, .auto, .custom:
            pool = niumaRoasts
        }

        let index = rng.nextInt(in: 0...(pool.count - 1))
        return pool[index]
    }

    public static func selectStampLabel(customLabel: String?, rng: inout SeededGenerator) -> String {
        if let custom = customLabel?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            return custom
        }
        let index = rng.nextInt(in: 0...(stampLabels.count - 1))
        return stampLabels[index]
    }
}
