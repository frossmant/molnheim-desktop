#if os(macOS)
import SwiftUI
import WebKit

extension VM {
    var cpuCount: Int { vcpu ?? -1 }
    var ramSize: Int { memory ?? -1 }
    var cpuLabel: String { vcpu.map { "\($0) vCPU" } ?? "—" }
    var ramLabel: String {
        guard let memory else { return "—" }
        return memory % 1024 == 0 ? "\(memory / 1024) GiB" : "\(memory) MiB"
    }
    var hostLabel: String { "Compute \(compute)" }
    var tagLabel: String { tags?.joined(separator: ", ") ?? "" }
}

struct StateLabel: View {
    let vm: VM
    var color: Color {
        switch vm.status {
        case 1: .green
        case 2,3,4,7: .orange
        case 6: .red
        default: .secondary
        }
    }
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(vm.is_template == true ? "Template" : vm.state)
        }
    }
}

struct Desktop: View {
    let api: Client
    let cookies: WKWebsiteDataStore
    let machines: [VM]
    let issue: String?
    let reload: () async -> Void
    let disconnect: () -> Void
    @State private var details: [Int:VM] = [:]
    @State private var failed = Set<Int>()
    @State private var selection: Int?
    @State private var scope: String? = "All machines"
    @State private var query = ""
    @State private var order = [KeyPathComparator(\VM.name, comparator: .localizedStandard)]
    @State private var generation = 0
    @State private var refreshing = false
    @State private var scanning = false
    @State private var updated: Date?

    @State private var page = "Summary"
    @State private var hosts = [Compute]()
    var hostIDs: [Int] { Set(machines.map(\.compute) + hosts.map(\.id)).sorted() }
    var selectedHost: Int? { hostIDs.first { scope == "Compute \($0)" } }
    func hostName(_ id:Int) -> String { hosts.first { $0.id == id }?.display ?? "Compute \(id)" }
    var tabs: [String] {
        if !query.isEmpty { return ["Virtual machines"] }
        if chosen != nil { return ["Summary","Statistics","Hardware","Network","Snapshots","Console"] }
        if selectedHost != nil { return ["Summary","Statistics","Hardware","Virtual machines"] }
        return ["Summary","Virtual machines"]
    }
    @State private var collapsed = Set<Int>()
    var chosen: VM? { rows.first { scope == "vm-\($0.id)" } }
    var alerts: [VM] { rows.filter { failed.contains($0.id) || $0.state_reason != nil || $0.status == 6 } }
    func select(_ vm: VM) {
        query = ""
        collapsed.remove(vm.compute)
        scope = "vm-\(vm.id)"
        selection = vm.id
        page = "Summary"
    }

    var rows: [VM] { machines.map { details[$0.id] ?? $0 } }
    var visible: [VM] {
        rows.filter { item in
            let matches = scope == nil || scope == "All machines" || scope == item.hostLabel || scope == "vm-\(item.id)" ||
                (scope == "Templates" && item.is_template == true)
            return (matches || !query.isEmpty) && (query.isEmpty || [item.name,item.tagLabel,hostName(item.compute)].contains { $0.localizedCaseInsensitiveContains(query) })
        }.sorted(using: order)
    }
    var body: some View {
        NavigationSplitView {
            VStack(spacing:0) {
            List(selection:$scope) {
                Section("Inventory") {
                    Label("All machines",systemImage:"square.grid.2x2").badge(machines.count).tag("All machines")
                    Label("Templates",systemImage:"square.stack").badge(machines.filter { $0.is_template == true }.count).tag("Templates")
                }
                Section("Hosts") {
                    ForEach(hostIDs,id:\.self) { host in
                        let name = "Compute \(host)"
                        DisclosureGroup(isExpanded:Binding(get:{ !collapsed.contains(host) },set:{ open in
                            if open { collapsed.remove(host) } else { collapsed.insert(host) }
                        })) {
                            ForEach(rows.filter { $0.compute == host }.sorted { $0.name < $1.name }) { vm in
                                HStack(spacing:7) {
                                    Image(systemName:vm.is_template == true ? "square.stack" : "desktopcomputer")
                                        .foregroundStyle(.secondary)
                                        .overlay(alignment:.bottomTrailing) {
                                            Circle().fill(failed.contains(vm.id) ? Color.orange : StateLabel(vm:vm).color)
                                                .frame(width:7,height:7).offset(x:2,y:1)
                                        }
                                    Text(vm.name).lineLimit(1).help(vm.name)
                                }.tag("vm-\(vm.id)")
                            }
                        } label: {
                            Label(hostName(host),systemImage:"server.rack").badge(machines.filter { $0.compute == host }.count).tag(name)
                        }.tag(name)
                    }
                }
            }.listStyle(.sidebar)

                VStack(alignment:.leading,spacing:10) {
                    Divider()
                    Label(api.login?.url.host ?? "Offline demo",systemImage:"lock.shield").font(.callout).lineLimit(2)
                    Button(api.login == nil ? "Exit demo" : "Sign out",systemImage:"rectangle.portrait.and.arrow.right",action:disconnect)
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                }.padding()
            }
            .navigationSplitViewColumnWidth(min:190,ideal:235,max:340)
        } detail: {
            VStack(spacing:0) {
                if let issue { Text(issue).foregroundStyle(.red).padding(8) }
                header
                if page == "Statistics", let id = chosen?.id ?? selectedHost {
                    ScrollView { Performance(api:api,id:id,guest:chosen != nil).padding(20) }
                        .id(scope)
                } else if page != "Virtual machines" {
                    if let chosen {
                        if page == "Console" {
                            GuestConsole(api:api,vm:chosen,cookies:cookies,preview:false).id(chosen.id)
                        } else if page == "Summary" {
                            inspector(chosen)
                        } else {
                            Devices(vm:chosen,page:page)
                        }
                    } else if let id = selectedHost {
                        HostOverview(api:api,id:id,host:hosts.first { $0.id == id },guests:visible.filter { $0.is_template != true },hardwareOnly:page == "Hardware").id("\(id)-\(generation)")
                    } else {
                        Infrastructure(machines:visible,select:select)
                    }
                } else {
                    HStack {
                        Text("Double-click a machine to open its summary").foregroundStyle(.secondary)
                        Spacer()
                        Button("Show summary",systemImage:"rectangle.split.2x1") {
                            if let item = visible.first(where: { $0.id == selection }) { select(item) }
                        }.disabled(selection == nil)
                    }.padding(.horizontal,16).padding(.vertical,6)
                    table.contextMenu(forSelectionType:Int.self) { ids in
                        if let vm = visible.first(where:{ ids.contains($0.id) }) {
                            Button("Show summary") { select(vm) }
                        }
                    } primaryAction: { ids in
                        if let vm = visible.first(where:{ ids.contains($0.id) }) { select(vm) }
                    }
                }
                ActivityPane(api:api,alerts:alerts,select:select).id(generation)
            }.navigationTitle("Molnheim")
            .searchable(text:$query,prompt:"Name, host or tag")
            .toolbar {
                Button("Refresh inventory",systemImage:"arrow.clockwise") {
                    Task {
                        refreshing = true
                        await reload()
                        generation += 1
                        refreshing = false
                    }
                }.keyboardShortcut("r").disabled(refreshing)
            }
        }
        .task(id:generation) { hosts = (try? await api.hosts()) ?? [] }
        .onChange(of:scope) { _, _ in
            query = ""
            page = "Summary"
        }
        .onChange(of:query) { _, value in
            if !value.isEmpty { page = "Virtual machines" } else if chosen != nil { page = "Summary" }
        }
        .onChange(of:visible.map(\.id),initial:true) { _, ids in
            if !ids.contains(selection ?? -1) { selection = ids.first }
        }
        .task(id: "\(generation)-\(machines.map(\.id))") {
            details = [:]
            failed = []
            scanning = true
            for item in machines where item.is_template != true && item.status == nil {
                if Task.isCancelled { return }
                if details[item.id] != nil { continue }
                let result = try? await api.detail(item)
                if Task.isCancelled { return }
                if details[item.id] == nil {
                    if let result { details[item.id] = result }
                    else { failed.insert(item.id) }
                }
            }
            scanning = false
            updated = Date()
        }
    }

    func inspector(_ vm: VM) -> some View {
        Machine(api:api,vm:vm,cookies:cookies,hostTitle:hostName(vm.compute),update:{ detail in
            details[detail.id] = detail
            failed.remove(detail.id)
        }).id("\(vm.id)-\(generation)")
    }

    var header: some View {
        VStack(spacing:0) {
            HStack(spacing:10) {
                Image(systemName:chosen == nil ? "server.rack" : "desktopcomputer").font(.title2)
                Text(!query.isEmpty ? "Search results" : chosen?.name ?? selectedHost.map(hostName) ?? scope ?? "All machines").font(.title3.bold()).lineLimit(1)
                Spacer()
                if scanning || refreshing { ProgressView().controlSize(.small) }
                if let updated {
                    Text("Updated \(updated,style:.time)").font(.caption).foregroundStyle(.white.opacity(0.8))
                }
            }.foregroundStyle(.white).padding(.horizontal,16).frame(height:46)
                .background(Color(red:0.14,green:0.23,blue:0.30))
            HStack(spacing:20) {
                ForEach(tabs,id:\.self) { title in
                    tab(title,active:page == title) { query = ""; page = title }
                }
                Spacer()
                if let chosen { StateLabel(vm:chosen) }
                else { ForEach([1,3,5],id:\.self) { code in
                    let count = visible.filter { $0.status == code && $0.is_template != true }.count
                    Label("\(count) " + ([1:"running",3:"paused",5:"off"][code] ?? ""), systemImage:code == 1 ? "play.circle.fill" : code == 3 ? "pause.circle.fill" : "power")
                        .font(.callout).foregroundStyle(code == 1 ? Color.green : code == 3 ? .orange : .secondary)
                } }
            }.padding(.horizontal,16).frame(height:38)
            Divider()
        }
    }

    func tab(_ title:String,active:Bool,action:@escaping () -> Void) -> some View {
        Button(action:action) {
            Text(title).fontWeight(active ? .semibold : .regular).frame(height:38)
                .overlay(alignment:.bottom) { if active { Rectangle().fill(.blue).frame(height:3) } }
        }.buttonStyle(.plain)
    }

    var table: some View {
        Table(visible,selection:$selection,sortOrder:$order) {
            TableColumn("Name",value:\.name) { vm in
                Label(vm.name,systemImage:vm.is_template == true ? "square.stack" : "desktopcomputer")
                    .fontWeight(.medium).lineLimit(1)
            }.width(min:140,ideal:200)
            TableColumn("Power state",value:\.state) { vm in
                if failed.contains(vm.id) { Text("Unavailable").foregroundStyle(.secondary) }
                else if scanning && vm.status == nil && vm.is_template != true { Text("Checking…").foregroundStyle(.secondary) }
                else { StateLabel(vm:vm) }
            }.width(110)
            TableColumn("Host",value:\.compute) { Text(hostName($0.compute)) }.width(min:110,ideal:155)
            TableColumn("vCPUs",value:\.cpuCount) { Text($0.vcpu.map(String.init) ?? "—") }.width(60)
            TableColumn("Memory",value:\.ramSize) { Text($0.ramLabel) }.width(80)
            TableColumn("Tags",value:\.tagLabel).width(min:80,ideal:160)
        }.alternatingRowBackgrounds(.enabled)
        .overlay {
            if visible.isEmpty { ContentUnavailableView("No machines",systemImage:"desktopcomputer") }
        }
    }
}
#endif
