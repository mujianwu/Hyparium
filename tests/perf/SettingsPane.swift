// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

// Used in the isolated landscape device harness. Never forward the hierarchy.
enum SettingsPane {
    struct Label: Hashable {
        let text: String
        let left, top, right, bottom: Int
        var heading: Bool { top < 100 && bottom <= 115 }
        var item: Bool { top > 106 && bottom < 875 && (14...65).contains(bottom - top) }
        var point: String { "\(min(left + 34, (left + right) / 2)) \((top + bottom) / 2)" }
    }

    static func labels(_ xml: String) -> [Label] {
        let allowed = ["设置", "更多设置", "开发者选项", "我的设备", "WLAN", "显示与亮度", "蓝牙", "USB 调试"]
        var labels = Set<Label>()
        for raw in xml.split(separator: "<") where raw.hasPrefix("node ") {
            let node = String(raw.prefix(while: { $0 != ">" }))
            func field(_ name: String) -> String {
                guard let start = node.range(of: " " + name + "=\"") else { return "" }
                return String(node[start.upperBound...].prefix(while: { $0 != "\"" }))
            }
            guard field("package") == "com.android.settings",
                  field("enabled") != "false",
                  allowed.contains(field("text")) else { continue }
            let bounds = field("bounds")
            let b = bounds.split(whereSeparator: { "[],".contains($0) }).compactMap { Int($0) }
            guard b.count == 4, b[0] >= 0, b[1] >= 0, b[2] <= 1389, b[3] <= 970,
                  b[0] < b[2], b[1] < b[3], bounds == "[\(b[0]),\(b[1])][\(b[2]),\(b[3])]" else { continue }
            labels.insert(Label(text: field("text"), left: b[0], top: b[1], right: b[2], bottom: b[3]))
        }
        return labels.sorted { ($0.top, $0.left) < ($1.top, $1.left) }
    }

    static func action(_ labels: [Label], request: String) -> String? {
        let left = labels.filter { $0.right < 456 }
        let right = labels.filter { $0.left > 456 }
        guard left.contains(where: { $0.heading && $0.text == "设置" }) ||
            left.filter({ $0.item && ["WLAN", "显示与亮度", "蓝牙", "我的设备"].contains($0.text) }).count >= 2
        else { return nil }
        let more = right.contains { $0.heading && $0.text == "更多设置" }
        let dev = right.contains { $0.heading && $0.text == "开发者选项" }
        let items = (more ? right : left).filter { label in
            label.item && (more ? label.text == "开发者选项" && label.left < 850 :
                label.text == "更多设置" && (50...150).contains(label.left))
        }
        if request == "scrollLeft" && !more && !dev && items.isEmpty { return "swipe 217 797 217 207 430" }
        if request == "scrollRight" && more && !dev && items.isEmpty { return "swipe 745 797 745 207 430" }
        if request == "more" && !more {
            let matched = left.filter { $0.item && $0.text == "更多设置" && (50...150).contains($0.left) }
            if matched.count == 1 { return "tap " + matched[0].point }
        }
        if request == "developer" && more && !dev && items.count == 1 { return "tap " + items[0].point }
        return nil
    }
}
