// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

@main
enum SettingsPaneTests {
    static func main() {
        func node(_ text: String, _ bounds: String) -> String {
            "<node package=\"com.android.settings\" text=\"\(text)\" bounds=\"\(bounds)\"/>"
        }
        func action(_ nodes: String, _ request: String) -> String? {
            SettingsPane.action(SettingsPane.labels(nodes), request: request)
        }
        let title = node("设置", "[194,50][234,77]")
        let row = node("更多设置", "[81,744][157,770]")
        let more = node("更多设置", "[868,50][948,77]")
        let dev = node("开发者选项", "[510,320][605,346]")
        let toggle = node("USB 调试", "[510,320][605,346]")
        precondition(action(title, "scrollLeft")?.hasPrefix("swipe") == true)
        precondition(action(title + row, "more") == "tap 115 757")
        precondition(action(title + more, "scrollRight")?.hasPrefix("swipe") == true)
        precondition(action(title + more + dev, "developer") == "tap 544 333")
        precondition(action(title + more + toggle, "developer") == nil)
        precondition(action(title + more + dev + node("开发者选项", "[510,390][605,416]"), "developer") == nil)
        precondition(action(title + dev, "developer") == nil)
        precondition(action(title + row.replacingOccurrences(of: "settings", with: "other"), "more") == nil)
        precondition(action(title + row.replacingOccurrences(of: "744", with: "-2"), "more") == nil)
        precondition(action(row, "more") == nil)
        precondition(action(title + row, "tap 115 757") == nil)
    }
}
