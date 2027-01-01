import SwiftUI

struct Editor: View {
  @State var box: Box
  @EnvironmentObject var store: Store
  @Environment(\.dismiss) var dismiss
  @State var verified = false
  @State var problem = ""
  @State var addingPerson = false
  @State var person = ""
  var original: Box? { store.data.boxes.first { $0.id == box.id } }
  var history: [Box] {
    store.data.boxes.filter { other in
      other.id != box.id
        && (!box.product.norm.isEmpty
          ? other.product.norm == box.product.norm
          : (!box.name.norm.isEmpty && other.name.norm == box.name.norm))
    }
  }
  func input(_ label: String, _ k: WritableKeyPath<Box, String>, _ hint: String = "") -> some View {
    LabeledContent(label) {
      TextField(hint.isEmpty ? "选填" : hint, text: $box[dynamicMember: k], axis: .vertical)
        .multilineTextAlignment(.trailing).accessibilityIdentifier("input-" + label)
    }
  }
  var body: some View {
    NavigationStack {
      Form {
        Scan(box: $box, verified: $verified)
        Section("药品信息") {
          input("通用名", \.name, "必填")
          input("剂型", \.form)
          input("规格", \.spec)
          input("成分", \.ingredient)
          input("分类", \.category)
          input("商品码", \.product)
          if !history.isEmpty {
            if !box.product.norm.isEmpty
              && history.contains(where: { h in
                [Field.name, .form, .spec, .approval].contains { f in
                  let old = h[keyPath: f.path].norm
                  let new = box[keyPath: f.path].norm
                  return !old.isEmpty && !new.isEmpty && old != new
                }
              })
            {
              Text("商品码对应的历史信息有冲突，请对照实物逐项核实。").foregroundStyle(amber)
            }
            Menu("从同款历史记录预填") {
              ForEach(history) { h in
                Button(h.name + " " + h.summary + " " + h.approval) {
                  box.name = h.name
                  box.form = h.form
                  box.spec = h.spec
                  box.ingredient = h.ingredient
                  box.category = h.category
                  box.approval = h.approval
                  box.product = h.product
                }
              }
            }
            Text("只复制药品信息，请逐项复核。本盒批次、追溯码和期限须单独填写。").font(.footnote)
          }
          input("批准文号", \.approval)
        }
        Section("这一盒") {
          input("批次", \.batch)
          input("唯一追溯码", \.trace)
          input("存放处", \.location, "例如 客厅药箱")
          if !store.data.boxes.isEmpty {
            Menu("选择已有位置") {
              ForEach(Array(Set(store.data.boxes.map(\.location))).sorted(), id: \.self) { l in
                Button(l) { box.location = l }
              }
            }
          }
          Picker("归属", selection: $box.owner) {
            ForEach(["公用"] + store.data.people, id: \.self) { Text($0) }
          }
          Button("添加家庭成员") { addingPerson = true }
        }
        Section {
          input("有效期至", \.expiry, "年-月-日")
          input("开封日期", \.opened, "年-月-日")
          input("开封后天数", \.after, "按说明书填写").keyboardType(.numberPad)
          if box.end != nil { Text(box.status).foregroundStyle(amber) }
        } footer: {
          Text("例如 2028-06-30。日期不清可留空。开封当天计为第 1 天，按较早期限提醒。")
        }
        Section("余量") {
          StockFields(box: $box)
          if box.precision != "待清点" { input("单位", \.unit, "片、瓶、毫升…") }
        }
        Section {
          Toggle("已对照实物核实填写项及识别冲突", isOn: $verified).accessibilityIdentifier("verify")
          if box.trace.clean.isEmpty {
            Text("无追溯码，无法判断是否重复录入同一盒。请先检查已有记录。").font(.footnote).foregroundStyle(amber)
          }
          Button(original == nil ? "确认放入" : "保存修改") { save() }.disabled(!verified)
        }
      }.scrollDismissesKeyboard(.immediately).surface().navigationTitle(
        original == nil ? "添加药品" : "修改记录"
      ).navigationBarTitleDisplayMode(
        .inline
      )
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
        ToolbarItem(placement: .confirmationAction) { Button("保存") { save() }.disabled(!verified) }
      }
      .onChange(of: box) { verified = false }
      .alert("添加家庭成员", isPresented: $addingPerson) {
        TextField("请使用不同称呼", text: $person)
        Button("取消", role: .cancel) {}
        Button("添加") {
          if !person.clean.isEmpty && person.clean != "公用"
            && !store.data.people.contains(person.clean)
            && store.change({ $0.people.append(person.clean) })
          {
            box.owner = person.clean
          } else {
            problem = "请填写未使用的称呼。"
          }
        }
      }
      .alert(
        "请核对", isPresented: Binding(get: { !problem.isEmpty }, set: { if !$0 { problem = "" } })
      ) {
        Button("知道了") {}
      } message: {
        Text(problem)
      }
    }
  }
  func save() {
    var b = box
    b.name = b.name.clean
    b.location = b.location.clean
    b.trace = b.trace.clean
    if b.precision == "待清点" { b.amount = "" }
    if b.amount != original?.amount || b.precision != original?.precision
      || b.unit != original?.unit
    {
      b.checked = b.precision == "准确" ? Date() : nil
    }
    if let issue = b.issue(store.data.boxes) {
      problem = issue
      return
    }
    if store.save(b) {
      dismiss()
    } else {
      problem = store.error
      store.error = ""
    }
  }
}
struct StockFields: View {
  @Binding var box: Box
  var body: some View {
    Picker("清点方式", selection: $box.precision) {
      ForEach(["准确", "估量", "待清点"], id: \.self) { Text($0) }
    }.pickerStyle(.segmented)
    if box.precision != "待清点" {
      LabeledContent("剩余数量") {
        TextField("整数", text: $box.amount).keyboardType(.numberPad).multilineTextAlignment(
          .trailing)
      }
    }
  }
}
struct Detail: View {
  let id: UUID
  @EnvironmentObject var store: Store
  @Environment(\.dismiss) var dismiss
  @State var edit = false
  @State var remove = false
  @State var undo: Box?
  @State var draft = Box()
  var body: some View {
    if let b = store.data.boxes.first(where: { $0.id == id }) {
      Form {
        Section {
          Text(b.name).font(.title.bold())
          Text([b.summary, b.owner, b.location].filter { !$0.isEmpty }.joined(separator: " · "))
          Text(b.status).foregroundStyle(b.expired() ? Color.red : amber).bold()
          LabeledContent("记录余量", value: b.quantity)
          LabeledContent(
            "最近准确核对", value: b.checked?.formatted(date: .abbreviated, time: .shortened) ?? "待核对")
        }
        if b.expired() {
          Section { Text("已隔离，请勿使用。实际清理后再移出药箱。").foregroundStyle(.red) }
        } else {
          Section {
            HStack {
              Button("减少 1 " + b.unit) {
                var n = b
                n.reduce()
                if store.save(n) { undo = b }
              }.disabled((b.count ?? 0) <= 0)
              Spacer()
              Button("清零") {
                var n = b
                n.amount = "0"
                n.precision = "准确"
                n.checked = Date()
                if store.save(n) { undo = b }
              }
              if let prev = undo {
                Spacer()
                Button("撤销") { if store.save(prev) { undo = nil } }
              }
            }.buttonStyle(.borderless)
            StockFields(box: $draft)
            Button("保存余量") {
              draft.checked = draft.precision == "准确" ? Date() : nil
              if draft.precision == "待清点" { draft.amount = "" }
              if store.save(draft) { undo = b }
            }
          } footer: {
            Text("只更新余量，不记录服药。快速减少后请重新清点。")
          }
        }
        Section("实物信息") {
          ForEach(Field.allCases.filter { $0 != .name }) { f in
            LabeledContent(
              f.rawValue, value: b[keyPath: f.path].isEmpty ? "待核" : b[keyPath: f.path])
          }
          LabeledContent("分类", value: b.category)
          LabeledContent("开封日期", value: b.opened)
          LabeledContent("开封后天数", value: b.after)
          if let end = b.end { LabeledContent("已知最早期限", value: Day.label(end)) }
          Button("修改药品信息与位置") {
            edit = true
            undo = nil
          }
        }
        Button(b.expired() ? "已清理，移出药箱" : "删除本盒记录", role: .destructive) { remove = true }
      }.surface().navigationTitle("药品详情").navigationBarTitleDisplayMode(.inline)
        .onChange(of: b, initial: true) { draft = b }
        .sheet(isPresented: $edit) { Editor(box: b) }
        .confirmationDialog("确认删除本盒记录？", isPresented: $remove, titleVisibility: .visible) {
          Button("删除", role: .destructive) {
            if store.change({ $0.boxes.removeAll { $0.id == id } }) { dismiss() }
          }
        }
        .errors(store)
    }
  }
}
