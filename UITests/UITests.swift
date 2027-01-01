import XCTest

final class UITests: XCTestCase {
  @MainActor func testVisit() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
    func shot(_ name: String) {
      Thread.sleep(forTimeInterval: 0.65)
      let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      a.name = name
      a.lifetime = .keepAlways
      add(a)
    }
    var records: [String: Any] = [
      "people": ["我", "家人"], "boxes": [], "active": [], "reminders": false,
    ]
    func launch() throws {
      app.launchEnvironment["DRAWER_UI_FIXTURE"] = String(
        decoding: try JSONSerialization.data(withJSONObject: records), as: UTF8.self)
      app.launch()
    }
    try launch()
    XCTAssertTrue(
      app.buttons["添加药品"].waitForExistence(timeout: 6) || app.staticTexts["添加第一盒"].exists
        || app.buttons["添加药品"].exists)
    shot("01-empty")
    app.buttons["添加药品"].firstMatch.tap()
    XCTAssertTrue(app.navigationBars["添加药品"].waitForExistence(timeout: 4))
    shot("02-add")
    func enter(_ key: String, _ text: String) {
      let field = app.descendants(matching: .any)["input-" + key].firstMatch
      for _ in 0..<4 {
        if field.exists && field.isHittable { break }
        app.swipeUp()
      }
      field.tap()
      field.typeText(text)
    }
    enter("通用名", "Sample")
    enter("存放处", "Shelf")
    let toggle = app.switches["verify"].firstMatch
    for _ in 0..<4 {
      if toggle.exists && toggle.isHittable { break }
      app.swipeUp()
    }
    toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
    app.navigationBars.buttons["保存"].tap()
    XCTAssertTrue(
      app.buttons.containing(NSPredicate(format: "label CONTAINS 'Sample'")).firstMatch
        .waitForExistence(timeout: 4))
    app.terminate()
    func box(
      _ name: String, _ form: String, _ spec: String, _ loc: String, _ owner: String, _ days: Int?,
      _ count: String, _ unit: String
    ) -> [String: String] {
      let fmt = DateFormatter()
      fmt.dateFormat = "yyyy-MM-dd"
      fmt.locale = Locale(identifier: "en_US_POSIX")
      return [
        "id": UUID().uuidString, "name": name, "form": form, "spec": spec, "ingredient": "",
        "location": loc, "owner": owner, "category": "", "approval": "", "batch": "", "product": "",
        "trace": "",
        "expiry": days.map { fmt.string(from: Date().addingTimeInterval(86400 * Double($0))) }
          ?? "", "opened": "", "after": "", "unit": unit, "amount": count, "precision": "准确",
      ]
    }
    records["boxes"] = [
      box("布洛芬", "缓释胶囊", "0.3 g", "客厅药箱", "公用", 18, "8", "粒"),
      box("维生素 C", "片剂", "100 mg", "客厅药箱", "我", 256, "12", "片"),
      box("氯雷他定", "片剂", "10 mg", "卧室抽屉", "家人", nil, "5", "片"),
      box("碘伏", "溶液", "60 ml", "客厅药箱", "公用", -10, "1", "瓶"),
    ]
    records["active"] = [["id": UUID().uuidString, "person": "我", "text": "维生素 C 片 · 100 mg"]]
    try launch()
    let row = app.buttons.containing(NSPredicate(format: "label CONTAINS '布洛芬'")).firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 5))
    shot("03-home")
    row.tap()
    XCTAssertTrue(app.buttons["清零"].waitForExistence(timeout: 4))
    shot("04-detail")
    app.buttons["清零"].tap()
    XCTAssertTrue(app.buttons["撤销"].waitForExistence(timeout: 3))
    app.buttons["撤销"].tap()
    app.tabBars.buttons["就诊"].firstMatch.tap()
    XCTAssertTrue(app.buttons["给医生看"].waitForExistence(timeout: 5))
    shot("05-clinic")
    app.buttons["给医生看"].tap()
    XCTAssertTrue(app.staticTexts["我 · 就诊记录"].waitForExistence(timeout: 4))
    XCTAssertFalse(
      app.staticTexts.containing(
        NSPredicate(format: "label CONTAINS '氯雷他定' OR label CONTAINS '碘伏'")
      ).firstMatch.exists)
    shot("06-doctor")
  }
}
