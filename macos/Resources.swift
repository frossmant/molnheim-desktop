#if os(macOS)
import SwiftUI
import Charts
import WebKit

struct Performance: View {
    let api: Client
    let id: Int
    let guest: Bool
    var compact = false
    @State private var samples = [Reading]()
    @State private var error: String?
    var latest: Reading? { samples.last }

    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            if let error { Text(error).font(.callout).foregroundStyle(.secondary) }
            else if let last = latest {
                graph(guest ? "CPU · host share" : "CPU",last.cpudata.map { String(format:"%.1f%%",$0) },\.cpudata,.blue)
                graph(guest ? "Resident memory" : "Memory",last.bytes.map { size($0) },\.percent,.teal)
                if !compact {
                    if let total = last.memdata?.total, total > 0 {
                        LabeledContent("Total memory", value:size(total * (guest ? 1024 : 1)))
                    }
                    ForEach(last.blkdata ?? [],id:\.dev) { device in
                        LabeledContent(device.dev ?? "Disk",value:"Read / write  " + rates(device) + " MB/s")
                    }
                    ForEach(last.netdata ?? [],id:\.mac) { nic in
                        LabeledContent(nic.mac ?? "Network",value:"Receive / send  " + rates(nic) + " Mbit/s")
                    }
                    Text("Updated \(last.id,style:.time) · Samples collected every 5 seconds while open").font(.caption).foregroundStyle(.secondary)
                }
            } else { ProgressView("Reading statistics…").controlSize(.small) }
        }.frame(maxWidth:.infinity,alignment:.leading)
        .task(id:"\(guest)-\(id)") {
            samples = []
            error = nil
            guard api.login?.webID != nil else {
                error = api.login == nil ? "Live metrics require a server" : "Use Web login for live metrics"
                return
            }
            while !Task.isCancelled {
                do {
                    let result = try await api.reading(id,guest:guest,previous:samples.last)
                    try Task.checkCancellation()
                    samples = Array((samples + [result]).suffix(60))
                    error = nil
                } catch {
                    if Task.isCancelled { return }
                    self.error = error.localizedDescription
                }
                try? await Task.sleep(for:.seconds(error == nil ? 5 : 30))
            }
        }
    }

    func size(_ bytes:Double) -> String { String(format:"%.2f GiB",bytes/1073741824) }
    func rates(_ item:Reading.Rate) -> String {
        item.data.map { $0.map { String(format:"%.2f",$0) } ?? "—" }.joined(separator:" / ")
    }
    func graph(_ title:String,_ value:String?,_ key:KeyPath<Reading,Double?>,_ color:Color) -> some View {
        VStack(spacing:4) {
            LabeledContent(title,value:value ?? "Unavailable").font(.callout).monospacedDigit()
            if compact {
                ProgressView(value:min(100,max(0,latest?[keyPath:key] ?? 0)),total:100).tint(color)
            } else {
                Chart(samples) { point in
                    if let y = point[keyPath:key] {
                        LineMark(x:.value("Time",point.id),y:.value("Percent",y)).foregroundStyle(color).symbol(.circle)
                    }
                }.chartYScale(domain:0...100).frame(height:105)
            }
        }
    }
}

struct HostOverview: View {
    let api: Client
    let id: Int
    let host: Compute?
    let guests: [VM]
    let hardwareOnly: Bool
    @State private var specs = [String:String]()
    @State private var issue: String?
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                if !hardwareOnly {
                    HStack(spacing:20) {
                        Image(systemName:"server.rack").font(.system(size:44)).foregroundStyle(.blue)
                        VStack(alignment:.leading,spacing:6) {
                            Text(host?.name ?? "KVM host").font(.title3.bold())
                            Text(host?.hostname ?? "Host address unavailable").textSelection(.enabled)
                            Text("\(guests.filter{$0.is_template != true}.count) virtual machines").foregroundStyle(.secondary)
                        }
                        Spacer()
                        Performance(api:api,id:id,guest:false,compact:true).frame(maxWidth:320)
                    }
                    Divider()
                }
                HStack(alignment:.top,spacing:14) {
                    panel("Hardware","cpu",["Processor","Architecture","Logical CPUs","Physical cores","Sockets","NUMA nodes","Clock","Memory"])
                    VStack(spacing:14) {
                        panel("Hypervisor","server.rack",["Hostname","QEMU","KVM","libvirt","Guest architectures"])
                        GroupBox {
                            VStack {
                                LabeledContent("Configured vCPUs",value:String(guests.compactMap(\.vcpu).reduce(0,+)))
                                LabeledContent("Configured RAM",value:"\(guests.compactMap(\.memory).reduce(0,+)) MiB")
                                Text("Loaded guests only").font(.caption).foregroundStyle(.secondary)
                            }.padding(8)
                        } label: { Label("Guest allocations",systemImage:"square.stack") }
                    }
                }
                if let issue { Text(issue).foregroundStyle(.secondary) }
            }.padding(18)
        }.task(id:id) {
            do {
                specs = try await api.hardware(id)
                issue = specs["Processor"] == nil ? "Hardware fields unavailable in this server’s overview." : nil
            } catch { issue = error.localizedDescription }
        }
    }
    func panel(_ title:String,_ icon:String,_ keys:[String]) -> some View {
        GroupBox {
            VStack(spacing:8) {
                ForEach(keys.filter { !["QEMU","KVM"].contains($0) || specs[$0] != nil },id:\.self) { key in
                    LabeledContent(key,value:specs[key] ?? "—").textSelection(.enabled)
                    Divider()
                }
            }.padding(8)
        } label: { Label(title,systemImage:icon) }
    }
}

struct GuestConsole: View {
    let api: Client
    let vm: VM
    let cookies: WKWebsiteDataStore
    let preview: Bool
    @State private var thumbnail: NSImage?
    @ObservedObject private var windows = ConsoleWindows.shared
    var body: some View {
        if let url = api.login?.consoleURL(vm), [1,2,3].contains(vm.status ?? 0), vm.is_template != true {
            let target = ConsoleTarget(url:url,name:vm.name)
            let open = { windows.open(target,cookies:cookies) }
            if windows.isOpen(url) {
                Button("Show console window",systemImage:"macwindow",action:open)
            } else if preview {
                Button(action:open) {
                    ZStack {
                        Color.black
                        if let thumbnail {
                            Image(nsImage:thumbnail).resizable().scaledToFit()
                        } else {
                            Label("Open console",systemImage:"terminal").foregroundStyle(.white)
                        }
                    }.frame(width:210,height:131).clipShape(RoundedRectangle(cornerRadius:7))
                }.buttonStyle(.plain).accessibilityLabel("Open console window").help("Open console window")
                .task(id:vm.console_type) {
                    guard api.login?.webID != nil, vm.console_type == "vnc" else { return }
                    while !Task.isCancelled {
                        do {
                            let data = try await api.screen(vm.id)
                            try Task.checkCancellation()
                            thumbnail = NSImage(data:data)
                            try await Task.sleep(for:.seconds(5))
                        } catch { thumbnail = nil; return }
                    }
                }
            } else {
                VStack(spacing:4) {
                    HStack { Spacer(); Button("Pop out",systemImage:"macwindow",action:open) }.padding(6)
                    ConsoleView(target:target,cookies:cookies)
                }
            }
        } else {
            Label("Console unavailable",systemImage:"display").foregroundStyle(.secondary)
        }
    }
}

struct Devices: View {
    let vm: VM
    let page: String
    var compact = false
    var body: some View {
        if compact { panel } else { ScrollView { panel.padding(18) } }
    }
    var panel: some View {
        GroupBox(page == "Hardware" ? "Virtual hardware" : page) {
            VStack(alignment:.leading,spacing:10) {
                if page == "Hardware" {
                    LabeledContent("Machine",value:vm.machine ?? vm.arch ?? "—")
                    LabeledContent("CPU",value:vm.cpuLabel)
                    LabeledContent("Memory",value:vm.ramLabel)
                    if let auto = vm.autostart?.enabled { LabeledContent("Autostart",value:auto ? "On" : "Off") }
                }
                if page == "Network", let ready = vm.guest_agent_ready {
                    LabeledContent("Guest agent",value:ready ? "Ready" : "Unavailable")
                }
                let devices = page == "Hardware" ? vm.disks : page == "Network" ? vm.networks : vm.snapshots
                if let devices {
                    if devices.isEmpty { Text("No entries").foregroundStyle(.secondary) }
                    ForEach(devices.indices,id:\.self) { i in
                        let d = devices[i]
                        Divider()
                        if page == "Hardware" {
                            LabeledContent(d.dev ?? "Disk",value:d.capacity.map { ByteCountFormatter.string(fromByteCount:Int64($0),countStyle:.binary) } ?? d.bus ?? "—")
                        } else if page == "Network" {
                            LabeledContent(d.model ?? "Adapter",value:d.mac ?? "—")
                            if let ip = d.ipv4 { Text(ip).foregroundStyle(.secondary) }
                        } else { Text(d.name ?? "Snapshot \(i+1)") }
                    }
                } else { Text("Details unavailable").foregroundStyle(.secondary) }
            }.frame(maxWidth:.infinity,alignment:.leading).padding(8).textSelection(.enabled)
        }
    }
}
#endif
