import Foundation
import SwiftUI
import UserNotifications

extension String {
  var clean: String { trimmingCharacters(in: .whitespacesAndNewlines) }
  var norm: String { clean.lowercased().replacingOccurrences(of: " ", with: "") }
  func extract(_ pattern: String) -> [String] {
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
    return regex.matches(in: self, range: NSRange(startIndex..., in: self)).compactMap {
      guard let r = Range($0.range(at: 1), in: self) else { return nil }
      return String(self[r]).clean
    }
  }
}
enum Day {
  static var cal: Calendar { Calendar(identifier: .gregorian) }
  static func parse(_ s: String) -> Date? {
    let raw = s.clean.replacingOccurrences(of: "日", with: "")
    let parts = raw.components(separatedBy: CharacterSet(charactersIn: "年月./-"))
    var a = parts
    if raw.count == 8 && raw.allSatisfy(\.isNumber) {
      a = [String(raw.prefix(4)), String(raw.dropFirst(4).prefix(2)), String(raw.suffix(2))]
    }
    guard a.count == 3, a[0].count == 4, let y = Int(a[0]), let m = Int(a[1]), let d = Int(a[2]),
      (1900...2200).contains(y),
      let date = cal.date(from: DateComponents(year: y, month: m, day: d)),
      cal.component(.day, from: date) == d, cal.component(.month, from: date) == m
    else { return nil }
    return date
  }
  static func label(_ date: Date) -> String {
    let c = cal.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
  }
  static func offset(_ days: Int, from: Date = .now) -> Date {
    cal.date(byAdding: .day, value: days, to: cal.startOfDay(for: from))!
  }
}
struct Box: Identifiable, Codable, Equatable {
  var id = UUID()
  var name = "", form = "", spec = "", ingredient = "", location = "", owner = "公用", category = "",
    approval = "", batch = "", product = "", trace = "", expiry = "", opened = "", after = "",
    unit = "片", amount = "", precision = "待清点"
  var checked: Date?
  var count: Int? { precision == "待清点" ? nil : Int(amount) }
  var quantity: String { count.map { (precision == "估量" ? "约" : "") + String($0) + unit } ?? "待清点" }
  var end: Date? {
    var dates = [Day.parse(expiry)]
    if let start = Day.parse(opened), let n = Int(after), (1...36500).contains(n) {
      dates.append(Day.offset(n - 1, from: start))
    }
    return dates.compactMap { $0 }.min()
  }
  var uncertain: Bool { expiry.isEmpty || (!opened.isEmpty && after.isEmpty) }
  func expired(_ now: Date = .now) -> Bool {
    end.map { $0 < Day.cal.startOfDay(for: now) } ?? false
  }
  var status: String {
    if expired() { return "已过期 · 请勿使用" }
    if let end, end <= Day.offset(30) { return uncertain ? "临期 · 期限待核" : "30 天内到期" }
    if uncertain { return "效期待核" }
    return count == 0 ? "已清零" : "至 " + Day.label(end!)
  }
  var attention: Bool { uncertain || (end.map { $0 <= Day.offset(30) } ?? false) || count == nil }
  var summary: String { [form, spec].filter { !$0.isEmpty }.joined(separator: " · ") }
  var searchable: String {
    [
      name, form, spec, ingredient, location, owner, category, approval, batch, product, trace,
      expiry, opened,
    ].joined(separator: " ").lowercased()
  }
  func visible(_ person: String) -> Bool {
    (owner == person || owner == "公用") && !expired() && count != 0
  }
  func match(_ query: Box) -> String? {
    guard !query.name.clean.isEmpty else { return nil }
    if name.norm == query.name.norm {
      if form.norm.isEmpty || spec.norm.isEmpty || query.form.norm.isEmpty
        || query.spec.norm.isEmpty
      {
        return "同名 · 剂型或规格待核"
      }
      return form.norm == query.form.norm && spec.norm == query.spec.norm
        ? "通用名、剂型、规格一致" : "同名 · 剂型或规格不同"
    }
    if !query.ingredient.norm.isEmpty && ingredient.norm == query.ingredient.norm {
      return spec.norm.isEmpty || query.spec.norm.isEmpty
        ? "相关成分 · 规格待核" : (spec.norm == query.spec.norm ? "相关成分 · 名称不同" : "相关成分 · 规格不同")
    }
    return nil
  }
  mutating func reduce() {
    guard let n = count, n > 0, !expired() else { return }
    amount = String(n - 1)
  }
  func issue(_ all: [Box]) -> String? {
    if name.clean.isEmpty || location.clean.isEmpty || owner.clean.isEmpty {
      return "请填写通用名、存放处和归属。"
    }
    if !trace.norm.isEmpty && all.contains(where: { $0.id != id && $0.trace.norm == trace.norm }) {
      return "追溯码已存在，请搜索原记录。"
    }
    if !trace.norm.isEmpty && trace.norm == product.norm { return "商品码和追溯码不能相同。" }
    if !expiry.isEmpty && Day.parse(expiry) == nil { return "请核对有效期，按年、月、日填写。" }
    if !opened.isEmpty && (Day.parse(opened) ?? .distantFuture) > Date() { return "请核对开封日期。" }
    if !after.isEmpty && (opened.isEmpty || !(1...36500).contains(Int(after) ?? 0)) {
      return "请填写开封日期和有效天数。"
    }
    if precision != "待清点" && (count ?? -1 < 0 || unit.clean.isEmpty) { return "请填写非负整数余量和单位。" }
    return nil
  }
}
struct Active: Identifiable, Codable {
  var id = UUID()
  var person: String
  var text: String
}
struct Records: Codable {
  var boxes = [Box]()
  var active = [Active]()
  var people = ["我"]
  var reminders = false
}
@MainActor final class Store: ObservableObject {
  @Published var data = Records()
  @Published var error = ""
  private var locked = false
  let url: URL
  init(url: URL = URL.applicationSupportDirectory.appending(path: "drawer.json")) {
    self.url = url
    do {
      try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      var folder = url.deletingLastPathComponent()
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try folder.setResourceValues(values)
      if FileManager.default.fileExists(atPath: url.path) {
        data = try JSONDecoder().decode(Records.self, from: Data(contentsOf: url))
      }
    } catch {
      locked = true
      self.error = "读取失败，已保护原记录。" + error.localizedDescription
    }
  }
  @discardableResult func change(_ edit: (inout Records) -> Void) -> Bool {
    guard !locked else {
      error = "无法写入，请先恢复原记录。"
      return false
    }
    var copy = data
    edit(&copy)
    do {
      try JSONEncoder().encode(copy).write(to: url, options: [.atomic, .completeFileProtection])
      data = copy
      schedule()
      return true
    } catch {
      self.error = error.localizedDescription
      return false
    }
  }
  @discardableResult func save(_ box: Box) -> Bool {
    if let problem = box.issue(data.boxes) {
      error = problem
      return false
    }
    return change { d in
      d.boxes.removeAll { $0.id == box.id }
      d.boxes.insert(box, at: 0)
      if box.owner != "公用" && !d.people.contains(box.owner) { d.people.append(box.owner) }
    }
  }
  func schedule() {
    let center = UNUserNotificationCenter.current()
    center.removeAllPendingNotificationRequests()
    guard data.reminders else { return }
    let dates = Set(
      data.boxes.filter { $0.count != 0 && !$0.expired() }.compactMap(\.end).flatMap {
        [Day.offset(-30, from: $0), $0]
      })
    for date in dates.sorted().filter({ $0.addingTimeInterval(9 * 3600) > Date() }).prefix(60) {
      let content = UNMutableNotificationContent()
      content.title = "小药屉"
      content.body = "有药品临近记录期限，请核对实物。"
      var parts = Day.cal.dateComponents([.year, .month, .day], from: date)
      parts.hour = 9
      center.add(
        UNNotificationRequest(
          identifier: Day.label(date), content: content,
          trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
      ) { _ in }
    }
  }
}
extension Store {
  static func launch() -> Store {
    #if DEBUG && targetEnvironment(simulator)
      if let json = ProcessInfo.processInfo.environment["DRAWER_UI_FIXTURE"],
        let data = try? JSONDecoder().decode(Records.self, from: Data(json.utf8))
      {
        let s = Store(
          url: URL.temporaryDirectory.appending(path: UUID().uuidString + "/records.json"))
        s.data = data
        return s
      }
    #endif
    return Store()
  }
}
