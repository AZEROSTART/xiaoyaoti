import SwiftUI

let pine = Color(red: 0.025, green: 0.40, blue: 0.35)
let ink = Color(red: 0.10, green: 0.21, blue: 0.20)
let paper = Color(red: 0.984, green: 0.976, blue: 0.948)
let amber = Color(red: 0.62, green: 0.32, blue: 0.04)
extension View {
  @ViewBuilder func addGlass() -> some View {
    if #available(iOS 26, *) {
      self.glassEffect(.regular.tint(pine).interactive(), in: .circle)
    } else {
      self.background(pine, in: Circle())
    }
  }
  func card(_ color: Color = .white) -> some View {
    padding(16).frame(maxWidth: .infinity, alignment: .leading).background(
      color, in: RoundedRectangle(cornerRadius: 23)
    ).shadow(color: ink.opacity(0.035), radius: 6, y: 3)
  }
  func surface() -> some View { scrollContentBackground(.hidden).background(paper) }
  func errors(_ store: Store) -> some View {
    alert(
      "请核对",
      isPresented: Binding(get: { !store.error.isEmpty }, set: { if !$0 { store.error = "" } })
    ) {
      Button("知道了") { store.error = "" }
    } message: {
      Text(store.error)
    }
  }
}
@main struct DrawerApp: App {
  @StateObject var store = Store.launch()
  var addAlignment: Alignment {
    if #available(iOS 26, *) { return .bottomTrailing }
    return .bottom
  }
  @State var tab = 0
  @State var add = false
  @Environment(\.scenePhase) var phase
  var body: some Scene {
    WindowGroup {
      TabView(selection: $tab) {
        NavigationStack { Home() }.tabItem { Label("药箱", systemImage: "cross.case.fill") }.tag(0)
        NavigationStack { Clinic() }.tabItem { Label("就诊", systemImage: "stethoscope") }.tag(1)
      }
      .overlay(alignment: addAlignment) {
        Button {
          add = true
        } label: {
          Image(systemName: "plus").font(.title2.bold()).foregroundStyle(.white).frame(
            width: 54, height: 54
          ).addGlass().shadow(color: pine.opacity(0.23), radius: 7, y: 4)
        }.accessibilityLabel("添加药品").offset(y: addAlignment == .bottomTrailing ? 8 : 0).padding(
          .horizontal, 20)
      }
      .sheet(isPresented: $add) { Editor(box: Box()) }
      .environmentObject(store).tint(pine).preferredColorScheme(.light)
      .onChange(of: phase) { _, p in if p == .active { store.objectWillChange.send() } }
    }
  }
}
struct Home: View {
  @EnvironmentObject var store: Store
  @State var query = ""
  @State var location = ""
  @State var filter = "最近记录"
  @FocusState var search: Bool
  @Environment(\.dynamicTypeSize) var size
  var boxes: [Box] { store.data.boxes }
  var locations: [String] { Array(Set(boxes.map(\.location))).sorted() }
  var list: [Box] {
    boxes.filter { b in
      (location.isEmpty || b.location == location)
        && (query.clean.isEmpty || b.searchable.contains(query.clean.lowercased()))
        && (filter == "需要留意" ? b.attention : filter == "过期隔离" ? b.expired() : true)
    }
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        HStack {
          Text("小药屉").font(.largeTitle.bold())
          Spacer()
          Menu {
            Button("全部存放处") { location = "" }
            ForEach(locations, id: \.self) { l in
              Button(l) {
                location = l
                filter = "全部记录"
              }
            }
          } label: {
            Label(location.isEmpty ? "存放处" : location, systemImage: "archivebox").font(
              .subheadline.bold()
            ).lineLimit(1)
          }
          NavigationLink {
            About()
          } label: {
            Image(systemName: "ellipsis.circle").font(.title2)
          }.accessibilityLabel("说明与设置")
        }
        HStack {
          Image(systemName: "magnifyingglass").foregroundStyle(ink.opacity(0.72))
          TextField("搜药名、成分或位置", text: $query).focused($search).submitLabel(.search)
          if search || !query.isEmpty {
            Button("取消") {
              query = ""
              search = false
            }
          }
        }.card()
        if !search && query.isEmpty && filter == "最近记录" {
          let loc = location.isEmpty ? boxes.first?.location ?? "家庭药箱" : location
          Button {
            if !boxes.isEmpty {
              location = loc
              filter = "全部记录"
            } else {
              showAdd = true
            }
          } label: {
            HStack(spacing: 0) {
              VStack(alignment: .leading, spacing: 9) {
                Text(loc).font(.title2.bold()).foregroundStyle(ink)
                Text(
                  boxes.isEmpty ? "每盒单独记，找药更方便" : "共 \(boxes.filter{$0.location==loc}.count) 份记录"
                ).font(.subheadline).foregroundStyle(ink.opacity(0.74))
                Label(
                  boxes.isEmpty ? "添加第一盒" : "打开看看",
                  systemImage: boxes.isEmpty ? "plus.circle.fill" : "arrow.right.circle.fill"
                ).font(.subheadline.bold()).padding(.top, 9)
              }
              Spacer(minLength: 0)
              if !size.isAccessibilitySize {
                Image("FamilyKit").renderingMode(.original).resizable().scaledToFit().frame(
                  width: 135, height: 135
                ).accessibilityHidden(
                  true)
              }
            }.card(Color(red: 0.86, green: 0.95, blue: 0.90))
          }.buttonStyle(.plain).foregroundStyle(pine)
        }
        let scope = boxes.filter { location.isEmpty || $0.location == location }
        if scope.contains(where: \.attention) && query.isEmpty && !search {
          Button {
            filter = "需要留意"
          } label: {
            HStack {
              Image(systemName: "clock.badge.exclamationmark")
              Text(
                "\(scope.filter{$0.expired()}.count) 盒过期  ·  \(scope.filter{$0.attention && !$0.expired()}.count) 盒需留意"
              ).font(.subheadline.bold())
              Spacer()
              Image(systemName: "chevron.right").font(.caption)
            }
            .card(Color(red: 1, green: 0.94, blue: 0.82)).foregroundStyle(amber)
          }
        }
        HStack {
          Text(query.isEmpty ? filter : "搜索结果").font(.title3.bold())
          Spacer()
          if filter != "最近记录" || !location.isEmpty {
            Button("重置") {
              location = ""
              filter = "最近记录"
              query = ""
            }
          }
          Menu {
            ForEach(["全部记录", "需要留意", "过期隔离"], id: \.self) { item in Button(item) { filter = item } }
          } label: {
            Label("筛选", systemImage: "line.3.horizontal.decrease.circle")
          }
        }.font(.subheadline)
        if list.isEmpty {
          VStack(spacing: 12) {
            Image(systemName: boxes.isEmpty ? "tray" : "magnifyingglass").font(.largeTitle)
              .foregroundStyle(pine)
            Text(boxes.isEmpty ? "药箱里还没有记录" : "当前范围没查到记录").font(.headline)
            Text(boxes.isEmpty ? "拍药盒或手动填写，信息只留在本机。" : "试试其他关键词，或重置筛选。").font(.subheadline)
              .foregroundStyle(ink.opacity(0.72))
          }.padding(.vertical, 28).frame(maxWidth: .infinity).card()
        }
        ForEach(list) { b in
          NavigationLink {
            Detail(id: b.id)
          } label: {
            BoxRow(box: b)
          }.buttonStyle(.plain)
        }
        NavigationLink {
          About()
        } label: {
          Label("使用与免责说明", systemImage: "info.circle").font(.footnote).foregroundStyle(
            ink.opacity(0.72))
        }.frame(maxWidth: .infinity)
      }.padding(.horizontal, 19).padding(.top, 12).padding(.bottom, 40)
    }.background(paper).foregroundStyle(ink).scrollDismissesKeyboard(.interactively)
      .sheet(isPresented: $showAdd) { Editor(box: Box()).tint(pine) }
      .errors(store)
      .onChange(of: locations) { _, v in if !v.contains(location) { location = "" } }
  }
  @State var showAdd = false
}
struct BoxRow: View {
  let box: Box
  @Environment(\.dynamicTypeSize) var size
  var body: some View {
    HStack(spacing: 13) {
      if !size.isAccessibilitySize {
        Image(systemName: box.form.contains("液") ? "cross.vial.fill" : "pills.fill").font(.title2)
          .symbolRenderingMode(.palette).foregroundStyle(pine, .orange).frame(width: 46, height: 52)
          .background(pine.opacity(0.075), in: RoundedRectangle(cornerRadius: 14))
      }
      VStack(alignment: .leading, spacing: 6) {
        Text(box.name).font(.headline)
        Text(
          [box.summary, box.location, box.owner].filter { !$0.isEmpty }.joined(separator: " · ")
        ).font(.footnote).foregroundStyle(ink.opacity(0.72))
        Text(box.status).font(.caption.bold()).foregroundStyle(
          box.expired() ? Color.red : box.attention ? amber : pine)
        if size.isAccessibilitySize { Text(box.quantity) }
      }
      Spacer(minLength: 0)
      if !size.isAccessibilitySize {
        Text(box.quantity).font(.subheadline.bold()).foregroundStyle(pine)
      }
      Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
    }.card()
  }
}
