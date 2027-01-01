import SwiftUI
import UserNotifications

struct Clinic: View {
  @EnvironmentObject var store: Store
  @State var person = "我"
  @State var doctor = false
  @State var comparing = false
  @State var adding = false
  @State var entry = ""
  @State var member = false
  @State var newName = ""
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        HStack {
          Text("就诊").font(.largeTitle.bold())
          Spacer()
          Menu {
            ForEach(store.data.people, id: \.self) { p in Button(p) { person = p } }
            Button("添加家庭成员") { member = true }
          } label: {
            Label(person + " ﹀", systemImage: "person.crop.circle").bold()
          }
        }
        Text("仅显示本人和公用的记录。家中有药不代表正在使用，请让医生或药师核对。").font(.subheadline).foregroundStyle(
          ink.opacity(0.72))
        Button {
          doctor = true
        } label: {
          Label("给医生看", systemImage: "textformat.size").frame(maxWidth: .infinity).foregroundStyle(
            .white)
        }.buttonStyle(.borderedProminent).controlSize(.large)
        Button {
          comparing = true
        } label: {
          Label("拍照或手输药单核对", systemImage: "doc.text.viewfinder").frame(maxWidth: .infinity)
        }.buttonStyle(.bordered).controlSize(.large)
        VisitList(person: person, large: false)
        Button {
          entry = ""
          adding = true
        } label: {
          Label("确认本人在用药", systemImage: "plus.circle")
        }
        Inventory(person: person, large: false)
      }.padding(20).padding(.bottom, 40)
    }.background(paper).foregroundStyle(ink)
      .sheet(isPresented: $doctor) {
        NavigationStack {
          ScrollView {
            VStack(alignment: .leading, spacing: 22) {
              Text(person + " · 就诊记录").font(.largeTitle.bold())
              VisitList(person: person, large: true)
              Inventory(person: person, large: true)
            }.padding()
          }.background(paper).toolbar { Button("完成") { doctor = false } }
        }
      }
      .sheet(isPresented: $comparing) { Compare(person: person) }
      .alert("确认本人在用药", isPresented: $adding) {
        TextField("药名、规格与实际用法", text: $entry)
        Button("取消", role: .cancel) {}
        Button("本人确认") {
          if !entry.clean.isEmpty {
            store.change { $0.active.append(Active(person: person, text: entry.clean)) }
          }
        }
      } message: {
        Text("仅记录 \(person) 已确认正在使用的药物。")
      }
      .alert("添加家庭成员", isPresented: $member) {
        TextField("不同成员请用不同称呼", text: $newName)
        Button("取消", role: .cancel) {}
        Button("添加") {
          if newName.clean.isEmpty || newName.clean == "公用"
            || store.data.people.contains(newName.clean)
          {
            store.error = "请使用未占用的称呼。"
          } else if store.change({ $0.people.append(newName.clean) }) {
            person = newName.clean
            newName = ""
          }
        }
      }.errors(store)
  }
}
struct VisitList: View {
  @EnvironmentObject var store: Store
  let person: String
  let large: Bool
  var body: some View {
    let rows = store.data.active.filter { $0.person == person }
    VStack(alignment: .leading, spacing: 14) {
      Text("本人确认在用").font(large ? .title.bold() : .title3.bold())
      if rows.isEmpty { Text("尚未确认").foregroundStyle(ink.opacity(0.72)) }
      ForEach(rows) { a in
        HStack {
          Text(a.text)
          if !large {
            Spacer()
            Button("移除") { store.change { $0.active.removeAll { $0.id == a.id } } }.font(
              .subheadline)
          }
        }
      }
    }.font(large ? .title2 : .body).card(pine.opacity(0.08))
  }
}
struct Inventory: View {
  @EnvironmentObject var store: Store
  let person: String
  let large: Bool
  var body: some View {
    let rows = store.data.boxes.filter { $0.visible(person) }
    Text("家中余药").font(large ? .title.bold() : .title3.bold())
    Text("含公用记录，已排除过期和清零项。效期不明请核对实物，请勿据此自行停药、换药或调整用量。").font(large ? .title3 : .footnote)
      .foregroundStyle(ink.opacity(0.72))
    if rows.isEmpty { Text("未查到相关记录").card() }
    ForEach(rows) { b in
      VStack(alignment: .leading, spacing: 7) {
        Text(b.name + "  " + b.summary).bold()
        Text("\(b.owner) · \(b.quantity) · \(b.status)").foregroundStyle(b.attention ? amber : pine)
        Text("最近准确核对  " + (b.checked?.formatted(date: .abbreviated, time: .omitted) ?? "待核对"))
          .foregroundStyle(ink.opacity(0.72))
      }.font(large ? .title2 : .body).card()
    }
  }
}
struct Compare: View {
  let person: String
  @EnvironmentObject var store: Store
  @Environment(\.dismiss) var dismiss
  @State var query = Box()
  @State var verified = false
  var body: some View {
    NavigationStack {
      Form {
        Scan(box: $query, verified: $verified, clinic: true)
        Section("一次核对一种药") {
          TextField("通用名（必填）", text: $query.name)
          TextField("剂型", text: $query.form)
          TextField("规格", text: $query.spec)
          TextField("成分", text: $query.ingredient)
          Button("已核实，查找家中记录") { verified = true }.disabled(query.name.clean.isEmpty)
        }.onChange(of: query) { verified = false }
        if verified {
          let rows = store.data.boxes.filter { $0.visible(person) && $0.match(query) != nil }
          Section {
            if rows.isEmpty { Text("本人及公用余药中未查到相关记录。") }
            ForEach(rows) { b in
              VStack(alignment: .leading) {
                Text(b.match(query) ?? "").bold()
                BoxRow(box: b)
              }
            }
          } header: {
            Text(person + " · 核对结果")
          } footer: {
            Text("仅按本机文字比对，已排除过期和清零记录。名称或成分相同不能证明可互换，请交由医生或药师核实。")
          }
        }
      }.surface().navigationTitle("核对药单").navigationBarTitleDisplayMode(.inline).toolbar {
        Button("完成") { dismiss() }
      }
    }
  }
}
struct About: View {
  @EnvironmentObject var store: Store
  @State var notice = ""
  var body: some View {
    Form {
      Section {
        Toggle(
          "本机到期提醒",
          isOn: Binding(
            get: { store.data.reminders },
            set: { on in
              if !on {
                store.change { $0.reminders = false }
                return
              }
              Task {
                if (try? await UNUserNotificationCenter.current().requestAuthorization(options: [
                  .alert, .sound,
                ])) == true {
                  store.change { $0.reminders = true }
                  notice = ""
                } else {
                  notice = "未获得通知权限，请在系统设置中开启。"
                }
              }
            }))
        if !notice.isEmpty { Text(notice) }
      } footer: {
        Text("在已知最早期限前 30 天和当日早上 9 点提醒，合并同日提醒，最多安排最近 60 个未来日期。")
      }
      Section("小药屉 · 家庭药品记录工具") {
        Text("用药前，请核对实物").font(.headline)
        Text("小药屉帮助记录家中药品和整理就诊信息，不提供诊断、处方、用药建议或药品真伪鉴定。用药请遵循医嘱及药品说明书，有疑问请咨询医生或药师。")
      }
      Section("扫码与拍照") {
        Text("识别结果、药品资料和手动记录都可能有误或过时。请对照原包装核对通用名、剂型、规格、有效期和余量。信息不一致时请暂停使用该条记录作判断。")
      }
      Section("就诊核对") { Text("家中有药不代表本人正在使用或适合使用。同名、同成分或规格相同都不能证明药品可以互换。请勿据此自行开始、停止、更换药品或调整剂量。") }
      Section("有效期与提醒") { Text("提醒可能延迟或遗漏。有效期内也要核对储存条件和开封后使用期限。过期药品请勿使用。请勿以未收到提醒作为药品可用的依据。") }
      Section("责任说明") { Text("本说明不排除或限制用户依法享有的权利，也不免除服务提供者依法应当承担的责任。") }
      Section("隐私政策") {
        Text(
          "无账户、广告和统计，不收集或上传信息。仅在拍摄时申请相机权限，照片选择器仅交付所选图片。系统可能从 iCloud 下载所选原图。文字与条码在设备上识别，应用不保存照片。通知可随时关闭。"
        )
        Text("药品、成员和在用药保存在本机应用目录，排除系统备份。共用本机的人可切换成员查看。可在详情删除药盒、在就诊页移除在用药，删除应用会清除本机数据。")
      }
      Section("数据来源与纠错") {
        Text("本版仅检索你在本机确认保存的记录，不含外部药品库，不联网查码或验真。商品码仅用于查找历史同款，追溯码用于单盒查重。请在药品详情修改错误信息，核对包装后再使用记录。")
      }
    }.surface().navigationTitle("使用与免责说明").navigationBarTitleDisplayMode(.inline)
  }
}
