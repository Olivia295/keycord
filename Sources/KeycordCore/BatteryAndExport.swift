import Foundation

/// Decides when to warn about a keyboard's battery: once when it drops to `threshold`, and again
/// only after it has been charged past `rearm`, so a level that wobbles 15 -> 16 -> 15 warns once.
public struct BatteryWatch: Sendable {
    public var threshold: Int
    public var rearm: Int
    private var warned: Set<String> = []

    public init(threshold: Int = 15, rearm: Int = 25) {
        self.threshold = threshold
        self.rearm = rearm
    }

    /// Device ids that just became low. `levels` maps device id -> battery percent.
    public mutating func check(_ levels: [String: Int]) -> [String] {
        var fresh: [String] = []
        for (id, level) in levels.sorted(by: { $0.key < $1.key }) {
            if level <= threshold {
                if warned.insert(id).inserted { fresh.append(id) }
            } else if level >= rearm {
                warned.remove(id)
            }
        }
        return fresh
    }
}

/// Plain files a user can open in Numbers or a script: only the aggregates Keycord keeps.
public enum StatsExport {
    /// `date,presses`, oldest first.
    public static func dailyCSV(_ s: DeviceStats) -> String {
        var out = "date,presses\n"
        for (day, n) in s.daily.sorted(by: { $0.key < $1.key }) { out += "\(day),\(n)\n" }
        return out
    }

    /// `key,usage,presses`, most pressed first.
    public static func keysCSV(_ s: DeviceStats) -> String {
        var out = "key,usage,presses\n"
        for (usage, n) in s.perKey.sorted(by: { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }) {
            let label = KeyNames.label(usage)
            let field = label.contains(",") || label.contains("\"") ? "\"\(label.replacingOccurrences(of: "\"", with: "\"\""))\"" : label
            out += "\(field),\(String(format: "0x%02X", usage)),\(n)\n"
        }
        return out
    }

    /// Everything Keycord stores for one keyboard, as readable JSON.
    public static func json(_ s: DeviceStats) -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return (try? e.encode(s)) ?? Data()
    }
}
