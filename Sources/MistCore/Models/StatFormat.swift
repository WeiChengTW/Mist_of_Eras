import Foundation

/// 統計數字格式：數字再大也維持短字串。
public enum StatFormat {
    static let zhHant = Locale(identifier: "zh-Hant")
    public static let footballFieldSquareMeters = 7_140.0

    /// 83,000 m² / 12.3 km²
    public static func area(_ squareMeters: Double) -> String {
        if squareMeters < 1_000_000 {
            return "\(Int(squareMeters.rounded()).formatted(.number.locale(zhHant))) m²"
        }
        return "\((squareMeters / 1_000_000).formatted(.number.precision(.fractionLength(1)).locale(zhHant))) km²"
    }

    /// 277 / 1.2萬 / 123萬
    public static func count(_ value: Int) -> String {
        value.formatted(.number.notation(.compactName).locale(zhHant))
    }

    /// 「相當於 12 座足球場」；不到半座時回傳 nil。
    public static func footballFields(_ squareMeters: Double) -> String? {
        let fields = squareMeters / footballFieldSquareMeters
        guard fields >= 0.5 else { return nil }
        let text = fields < 10
            ? fields.formatted(.number.precision(.fractionLength(0...1)).locale(zhHant))
            : count(Int(fields.rounded()))
        return "相當於 \(text) 座足球場"
    }
}
