/// Video times as people write them.
public enum Timecode {
    /// `754.3` → `12:34`; an hour or more → `1:02:34`.
    public static func string(_ seconds: Double) -> String {
        let s = Int(seconds.rounded(.down))
        if s >= 3600 {
            let m = (s % 3600) / 60
            return "\(s / 3600):\(m < 10 ? "0" : "")\(m):\(pad(s % 60))"
        }
        return "\(pad(s / 60)):\(pad(s % 60))"
    }

    /// `"12:34"`, `"1:02:34"` or `"754.5"` → seconds; nil for anything else.
    public static func seconds(_ text: String) -> Double? {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count) else { return nil }
        var total = 0.0
        for (i, part) in parts.enumerated() {
            guard let value = Double(part), value >= 0, i == parts.count - 1 || value == value.rounded() else { return nil }
            total = total * 60 + value
        }
        return total
    }

    private static func pad(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
}
