import CoreImage
import UIKit
import XCTest

@testable import Drawer

final class Tests: XCTestCase {
  func testVisionSample() throws {
    let renderer = UIGraphicsImageRenderer(size: CGSize(width: 850, height: 450))
    let filter = CIFilter(name: "CIQRCodeGenerator")!
    let code = "12345678901234567890"
    filter.setValue(Data(code.utf8), forKey: "inputMessage")
    let qr = filter.outputImage!.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
    let image = UIImage(
      cgImage: CIContext(options: [.useSoftwareRenderer: true]).createCGImage(qr, from: qr.extent)!)
    let data = renderer.pngData { context in
      UIColor.white.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 850, height: 450))
      ("EXP 2030-05-18" as NSString).draw(
        at: CGPoint(x: 30, y: 40),
        withAttributes: [.font: UIFont.systemFont(ofSize: 54), .foregroundColor: UIColor.black])
      image.draw(in: CGRect(x: 320, y: 150, width: 230, height: 230))
    }
    let result = try Reading.read(data)
    XCTAssertEqual(result.codes, [code])
    XCTAssertTrue(result.lines.joined().contains("2030"))
  }
  func testDate() {
    XCTAssertNil(Day.parse("2025-02-29"))
    XCTAssertNil(Day.parse("2024-13-01"))
    XCTAssertNil(Day.parse("2024年12月"))
    XCTAssertEqual(Day.parse("2024年2月29日"), Day.parse("20240229"))
    var b = Box(expiry: "2030-02-01", opened: "2024-02-28", after: "2")
    XCTAssertEqual(b.end, Day.parse("2024-02-29"))
    XCTAssertFalse(b.expired(Day.parse("20240229")!))
    XCTAssertTrue(b.expired(Day.parse("20240301")!))
    b.expiry = "2024-02-27"
    XCTAssertEqual(b.end, Day.parse("20240227"))
  }
  func testConflict() {
    let r = Reading(lines: [
      "生产日期：2024-08-01", "有效期至 2026-01-10", "EXP:20270801", "有效期至2025-02-29", "20280101",
    ])
    XCTAssertEqual(r.values(.expiry), ["2026-01-10", "2027-08-01"])
    XCTAssertTrue(r.conflict(.expiry, Box()))
    XCTAssertTrue(Reading(lines: ["规格：30 mg"]).conflict(.spec, Box(spec: "20 mg")))
    XCTAssertTrue(Reading(lines: ["生产日期20251201"]).values(.expiry).isEmpty)
  }
  func testScan() {
    let code = "1234567890123"
    let trace = "12345678901234567890"
    let r = Reading(codes: [trace, trace, code, code, "other"])
    XCTAssertEqual(r.values(.trace), [trace])
    XCTAssertEqual(r.values(.product), [code])
    var b = Box(name: "A", location: "L", product: code, trace: trace)
    let a = b
    XCTAssertNil(b.issue([a]))
    b.id = UUID()
    XCTAssertNotNil(b.issue([a]))
    b.trace = "99999999999999999999"
    XCTAssertNil(b.issue([a]))
  }
  func testStock() {
    var b = Box(amount: "2", precision: "估量")
    b.reduce()
    XCTAssertEqual(b.quantity, "约1片")
    b.reduce()
    b.reduce()
    XCTAssertEqual(b.count, 0)
    b.precision = "待清点"
    XCTAssertNil(b.count)
    b.amount = "4"
    b.precision = "准确"
    b.expiry = "2001-01-01"
    b.reduce()
    XCTAssertEqual(b.count, 4)
  }
  func testScope() {
    var b = Box(owner: "甲")
    XCTAssertFalse(b.visible("乙"))
    XCTAssertTrue(b.visible("甲"))
    b.owner = "公用"
    XCTAssertTrue(b.visible("乙"))
    XCTAssertTrue(b.uncertain)
    b.expiry = "2001-01-01"
    XCTAssertFalse(b.visible("乙"))
    b.expiry = ""
    b.precision = "准确"
    b.amount = "0"
    XCTAssertFalse(b.visible("甲"))
  }
  func testMatch() {
    let b = Box(name: "甲", form: "片", spec: "20 mg", ingredient: "A")
    var q = b
    XCTAssertEqual(b.match(q), "通用名、剂型、规格一致")
    q.form = "胶囊"
    XCTAssertEqual(b.match(q), "同名 · 剂型或规格不同")
    q.spec = ""
    XCTAssertEqual(b.match(q), "同名 · 剂型或规格待核")
    q.name = "甲乙"
    q.spec = "10 mg"
    XCTAssertEqual(b.match(q), "相关成分 · 规格不同")
    q.ingredient = ""
    XCTAssertNil(b.match(q))
  }
  @MainActor func testPersistence() throws {
    let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let url = root.appending(path: "data")
    let s = Store(url: url)
    XCTAssertTrue(s.data.boxes.isEmpty)
    let b = Box(name: "A", location: "柜")
    XCTAssertTrue(s.save(b))
    XCTAssertEqual(Store(url: url).data.boxes, [b])
    XCTAssertTrue(s.change { $0.boxes = [] })
    XCTAssertTrue(Store(url: url).data.boxes.isEmpty)
  }
}
