import AVFoundation
import CoreImage
import CoreML
import PhotosUI
import SwiftUI
import Vision

enum Field: String, CaseIterable, Identifiable {
  case name = "通用名"
  case form = "剂型"
  case spec = "规格"
  case ingredient = "成分"
  case expiry = "有效期至"
  case batch = "批次"
  case approval = "批准文号"
  case product = "商品码"
  case trace = "追溯码"
  var id: String { rawValue }
  var path: WritableKeyPath<Box, String> {
    switch self {
    case .name: return \.name
    case .form: return \.form
    case .spec: return \.spec
    case .ingredient: return \.ingredient
    case .expiry: return \.expiry
    case .batch: return \.batch
    case .approval: return \.approval
    case .product: return \.product
    case .trace: return \.trace
    }
  }
}
struct Reading {
  var lines = [String]()
  var codes = [String]()
  func values(_ f: Field) -> [String] {
    var found = [String]()
    let pattern: String
    switch f {
    case .expiry:
      pattern = #"^(?:有效期至|失效日期|EXP)[：:\s]*(\d{4}(?:[-./年]\d{1,2}[-./月]\d{1,2}日?|\d{4}))$"#
    case .batch: pattern = #"^(?:产品批号|批号)[：:\s]*(\S+)$"#
    case .name: pattern = #"^(?:药品通用名称|通用名称|通用名)[：:\s]*(\S+)$"#
    case .product:
      return Array(
        Set(codes.filter { [8, 12, 13, 14].contains($0.count) && $0.allSatisfy(\.isNumber) })
      ).sorted()
    case .trace:
      return Array(Set(codes.filter { $0.count == 20 && $0.allSatisfy(\.isNumber) })).sorted()
    default: pattern = "^" + f.rawValue + "[：:\\s]*(.+)$"
    }
    for line in lines {
      for value in line.clean.extract(pattern) {
        if f == .expiry {
          if let d = Day.parse(value) { found.append(Day.label(d)) }
        } else {
          found.append(value)
        }
      }
    }
    return Array(Set(found)).sorted()
  }
  func conflict(_ f: Field, _ b: Box) -> Bool {
    var set = Set(values(f).map(\.norm))
    if !b[keyPath: f.path].norm.isEmpty { set.insert(b[keyPath: f.path].norm) }
    return set.count > 1
  }
  static func read(_ data: Data) throws -> Reading {
    let text = VNRecognizeTextRequest()
    text.recognitionLanguages = ["zh-Hans", "en-US"]
    text.usesLanguageCorrection = false
    text.recognitionLevel = .accurate
    let bar = VNDetectBarcodesRequest()
    guard let img = UIImage(data: data) else { throw CocoaError(.fileReadCorruptFile) }
    let fmt = UIGraphicsImageRendererFormat()
    fmt.scale = 1
    let flat = UIGraphicsImageRenderer(size: img.size, format: fmt).image { _ in img.draw(at: .zero)
    }
    guard let cg = flat.cgImage else { throw CocoaError(.fileReadCorruptFile) }
    #if targetEnvironment(simulator)
      for request in [text as VNRequest, bar] {
        if let cpu = try request.supportedComputeStageDevices[.main]?.first(where: {
          if case .cpu = $0 { return true }
          return false
        }) {
          request.setComputeDevice(cpu, for: .main)
        }
      }
    #endif
    let handler = VNImageRequestHandler(cgImage: cg)
    let textError: Error?
    do {
      try handler.perform([text])
      textError = nil
    } catch { textError = error }
    do { try VNImageRequestHandler(cgImage: cg).perform([bar]) } catch {
      if text.results?.isEmpty != false { throw error }
    }
    var codes = bar.results?.compactMap(\.payloadStringValue) ?? []
    if codes.isEmpty,
      let detector = CIDetector(
        ofType: CIDetectorTypeQRCode, context: CIContext(options: [.useSoftwareRenderer: true]),
        options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
    {
      codes = detector.features(in: CIImage(cgImage: cg)).compactMap {
        ($0 as? CIQRCodeFeature)?.messageString
      }
    }
    if codes.isEmpty, let textError { throw textError }
    return Reading(
      lines: text.results?.compactMap { $0.topCandidates(1).first?.string } ?? [],
      codes: codes)
  }
}
struct Camera: UIViewControllerRepresentable {
  let receive: (Data) -> Void
  func makeCoordinator() -> Delegate { Delegate(receive) }
  func makeUIViewController(context: Context) -> UIImagePickerController {
    let c = UIImagePickerController()
    c.sourceType = .camera
    c.delegate = context.coordinator
    return c
  }
  func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
  class Delegate: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    let receive: (Data) -> Void
    init(_ receive: @escaping (Data) -> Void) { self.receive = receive }
    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
      picker.dismiss(animated: true)
    }
    func imagePickerController(
      _ picker: UIImagePickerController,
      didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
    ) {
      picker.dismiss(animated: true)
      if let d = (info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.95) {
        receive(d)
      }
    }
  }
}
struct Scan: View {
  @Binding var box: Box
  @Binding var verified: Bool
  var clinic = false
  @State private var reading = Reading()
  @State private var photo: PhotosPickerItem?
  @State private var camera = false
  @State private var busy = false
  @State private var message = ""
  @State private var selected: Field = .name
  var fields: [Field] { clinic ? [.name, .form, .spec, .ingredient] : Field.allCases }
  var body: some View {
    Section {
      HStack {
        Button {
          Task {
            if UIImagePickerController.isSourceTypeAvailable(.camera),
              await AVCaptureDevice.requestAccess(for: .video)
            {
              camera = true
            } else {
              message = "相机不可用，请检查权限或选取照片。"
            }
          }
        } label: {
          Label(reading.lines.isEmpty ? "拍照扫码" : "继续补拍", systemImage: "camera")
        }
        Spacer()
        PhotosPicker(selection: $photo, matching: .images) { Label("选照片", systemImage: "photo") }
      }.buttonStyle(.borderless).disabled(busy)
      if busy { ProgressView("本机识别中…") }
      if !message.isEmpty { Text(message).foregroundStyle(.orange) }
      ForEach(fields) { f in
        let values = reading.values(f)
        if !values.isEmpty {
          VStack(alignment: .leading) {
            Text(f.rawValue + (reading.conflict(f, box) ? " · 有冲突，请核实" : " · 候选")).foregroundStyle(
              .secondary)
            ForEach(values, id: \.self) { v in
              Button("选用 " + v) {
                box[keyPath: f.path] = v
                verified = false
              }.buttonStyle(.borderless)
            }
          }
        }
      }
      if !reading.lines.isEmpty || !reading.codes.isEmpty {
        DisclosureGroup("核对原文与条码") {
          Picker("将文字填入", selection: $selected) {
            ForEach(fields.filter { ![.expiry, .product, .trace].contains($0) }) {
              Text($0.rawValue).tag($0)
            }
          }
          ForEach(Array(reading.lines.enumerated()), id: \.offset) { _, line in
            Button(line) {
              box[keyPath: selected.path] = line
              verified = false
            }.buttonStyle(.borderless)
          }
          ForEach(reading.codes, id: \.self) { Text($0).textSelection(.enabled) }
        }
      }
    } footer: {
      Text(clinic ? "按药单逐项选择文字，核实后再查询。" : "可依次拍正面、日期面和条码。识别可能出错，候选需手选。生产日期不能填作有效期。")
    }
    .fullScreenCover(isPresented: $camera) {
      Camera { d in Task { await process(d) } }.ignoresSafeArea()
    }
    .onChange(of: photo) { _, item in
      Task {
        if let d = try? await item?.loadTransferable(type: Data.self) {
          await process(d)
        } else if item != nil {
          message = "照片读取失败"
        }
        photo = nil
      }
    }
  }
  func process(_ d: Data) async {
    busy = true
    defer {
      busy = false
      verified = false
    }
    do {
      let r = try await Task.detached { try Reading.read(d) }.value
      reading.lines += r.lines
      reading.codes = Array(Set(reading.codes + r.codes)).sorted()
      message = r.lines.isEmpty && r.codes.isEmpty ? "未识别到内容，请重拍或手填。" : ""
    } catch { message = "识别失败，请对照实物手填。" }
  }
}
