#if os(macOS)
import SwiftUI

struct Infrastructure: View {
    let machines: [VM]
    let select: (VM) -> Void
    var guests: [VM] { machines.filter { $0.is_template != true } }
    var known: [VM] { guests.filter { $0.memory != nil && $0.vcpu != nil } }
    var processors: Int { known.compactMap(\.vcpu).reduce(0,+) }
    var memory: Int { known.compactMap(\.memory).reduce(0,+) }

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                HStack(alignment:.top,spacing:16) {
                    GroupBox {
                        VStack(spacing:10) {
                            LabeledContent("Compute hosts",value:String(Set(machines.map(\.compute)).count))
                            LabeledContent("Virtual machines",value:String(guests.count))
                            LabeledContent("Templates",value:String(machines.count - guests.count))
                            LabeledContent("Details loaded",value:"\(known.count) of \(guests.count) VMs")
                        }.padding(9)
                    } label: { Label("Inventory",systemImage:"square.grid.2x2") }
                    GroupBox {
                        VStack(spacing:12) {
                            bar("vCPUs",known.filter { $0.status == 1 }.compactMap(\.vcpu).reduce(0,+),processors)
                            bar("Memory (MiB)",known.filter { $0.status == 1 }.compactMap(\.memory).reduce(0,+),memory)
                            Text("Running guests / total configured").font(.caption).foregroundStyle(.secondary)
                        }.padding(9)
                    } label: { Label("Resource allocation",systemImage:"chart.bar") }
                }
                GroupBox {
                    VStack(spacing:0) {
                        ForEach(machines) { vm in
                            Button {
                                select(vm)
                            } label: {
                                HStack {
                                    Label(vm.name,systemImage:"desktopcomputer").foregroundStyle(.blue).lineLimit(1)
                                    Spacer()
                                    StateLabel(vm:vm).frame(width:110,alignment:.leading)
                                    Text(vm.cpuLabel).frame(width:76,alignment:.trailing)
                                    Text(vm.ramLabel).frame(width:84,alignment:.trailing)
                                }.padding(8).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            Divider()
                        }
                    }
                } label: { Label("Related machines",systemImage:"rectangle.stack") }
            }.padding(16)
        }
    }

    private func bar(_ label: String, _ amount: Int, _ total: Int) -> some View {
        VStack(spacing:4) {
            LabeledContent(label,value:total == 0 ? "—" : "\(amount) / \(total)").monospacedDigit()
            ProgressView(value:Double(amount),total:Double(max(1,total))).tint(.blue)
        }
    }
}

struct ActivityPane: View {
    let api: Client
    let alerts: [VM]
    let select: (VM) -> Void
    @State private var jobs: [ServerJob] = []
    @State private var failure: String?
    @State private var loading = false
    @State private var expanded = true
    @State private var alarms = false
    @State private var revision = 0

    var body: some View {
        VStack(spacing:0) {
            Divider()
            HStack(spacing:20) {
                Button("Recent tasks") { alarms = false; expanded = true }
                    .foregroundStyle(alarms ? Color.secondary : .blue)
                Button("VM alerts (\(alerts.count))") { alarms = true; expanded = true }
                    .foregroundStyle(alarms ? Color.blue : .secondary)
                Spacer()
                if loading { ProgressView().controlSize(.small) }
                if !alarms && expanded {
                    Button("Refresh tasks",systemImage:"arrow.clockwise") { revision += 1 }.labelStyle(.iconOnly)
                }
                Button(expanded ? "Collapse" : "Expand",systemImage:expanded ? "chevron.down" : "chevron.up") {
                    expanded.toggle()
                }.labelStyle(.iconOnly)
            }.font(.headline).buttonStyle(.plain).padding(.horizontal,16).frame(height:34).background(.quaternary.opacity(0.35))
            if expanded {
                Divider()
                Group {
                    if alarms {
                        ScrollView {
                            if alerts.isEmpty { Text("No VM alerts in the loaded inventory").foregroundStyle(.secondary).padding() }
                            ForEach(alerts) { vm in
                                Button { select(vm) } label: {
                                    HStack {
                                        Label(vm.name,systemImage:"exclamationmark.triangle").foregroundStyle(.orange)
                                        Text(vm.state_reason?.text ?? (vm.status == nil ? "Details unavailable" : vm.state))
                                        Spacer()
                                    }.padding(6)
                                }.buttonStyle(.plain)
                            }
                        }
                    } else if let failure {
                        Text(failure).foregroundStyle(.secondary)
                    } else {
                        jobTable
                    }
                }.frame(maxWidth:.infinity).frame(height:116)
            }
        }
        .task(id:revision) {
            loading = true
            defer { loading = false }
            do {
                jobs = try await api.recentJobs()
                failure = nil
            } catch { failure = "Could not load operations. " + error.localizedDescription }
        }
    }

    var jobTable: some View {
        Table(jobs) {
            TableColumn("Task",value:\.label)
            TableColumn("Target") { Text($0.resource_label ?? "—") }
            TableColumn("Status") { job in
                HStack {
                    Circle().fill(job.state == "succeeded" ? Color.green : job.state == "failed" ? .red : .blue).frame(width:7,height:7)
                    Text(job.state.capitalized)
                }
            }.width(105)
            TableColumn("Details") { job in
                let message = job.error?.nonEmpty ?? job.phase ?? ""
                Text(message).help(message)
            }
            TableColumn("Initiator") { Text($0.username ?? "—") }
            TableColumn("Created") { job in
                Text(job.created_at.map { String($0.prefix(16)).replacingOccurrences(of:"T",with:" ") } ?? "—")
            }.width(130)
        }.overlay {
            if jobs.isEmpty && !loading {
                Text(api.login == nil ? "Server tasks require a live connection" : "No recent operations").foregroundStyle(.secondary)
            }
        }
    }
}
#endif
