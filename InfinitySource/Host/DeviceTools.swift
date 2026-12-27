import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct DeviceTools: View {
    @EnvironmentObject private var host: PatchDraftCoordinator
    @EnvironmentObject private var catalog: SharedAppSource
    @State private var picker = false
    @State private var showData = false
    @State private var viewer: OpenSharedDirectory?
    @State private var history = false
    @State private var toLoad: R8Scan.Snapshot?
    @State private var problem = ""
    @State private var source: FolderGrant?
    let showR8: () -> Void
    let load: () -> Void
    private let columns = [GridItem(.adaptive(minimum:132),spacing:10)]
    private func open(_ choose: Bool) {
        do {
            let grant:FolderGrant
            if let picked = source { grant = picked }
            else { grant = FolderGrant(try DeviceSpace.current.device()) }
            if choose {
                catalog.scan(grant)
                showData = true
            } else {
                viewer = OpenSharedDirectory(space:grant,url:grant.url,title:grant.url.lastPathComponent)
            }
            problem = ""
        } catch { problem = error.localizedDescription }
    }
    private func command(_ label:String,_ icon:String, _ action:@escaping ()->Void) -> some View {
        Button(action:action) {
            HStack(spacing:8) {
                Image(systemName:icon).foregroundColor(.accentColor).frame(width:21)
                Text(label).font(.subheadline.weight(.semibold)).foregroundColor(.primary)
                    .multilineTextAlignment(.leading).fixedSize(horizontal:false,vertical:true)
            }.frame(maxWidth:.infinity,minHeight:48,alignment:.leading)
                .padding(.horizontal,10).background(Color.white.opacity(0.06),in:RoundedRectangle(cornerRadius:13))
        }.buttonStyle(.plain)
    }
    var body: some View {
        VStack(alignment:.leading,spacing:13) {
            HStack(spacing:10) {
                Image(systemName:"externaldrive.fill").foregroundColor(.accentColor)
                Text("Device Storage").font(.headline)
                Spacer()
                Menu {
                    Button("Chọn thư mục trong Tệp") { picker = true }
                    Button("Dùng Device Storage của Infinity") { source = nil; open(true) }
                } label: {
                    Image(systemName:"folder.badge.plus").frame(width:42,height:36)
                }.accessibilityLabel("Đổi thư mục nguồn")
            }
            Button { open(true) } label: {
                HStack(spacing:12) {
                    Image(systemName:"square.stack.3d.up.fill").font(.title3)
                    VStack(alignment:.leading,spacing:4) {
                        Text("Quét dữ liệu ứng dụng").font(.headline).fixedSize(horizontal:false,vertical:true)
                        Text(source?.url.lastPathComponent ?? "Trên iPhone • Device Storage")
                            .font(.caption).foregroundColor(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Image(systemName:"chevron.right").font(.footnote.bold())
                }.multilineTextAlignment(.leading)
                    .padding(14).background(Color.accentColor.opacity(0.13),in:RoundedRectangle(cornerRadius:15))
            }
            LazyVGrid(columns:columns,spacing:10) {
                command("Duyệt tệp","folder.fill") { open(false) }
                command("Nạp từ Tệp","doc.badge.plus",load)
                command("Avatar AIM R8","person.crop.circle",showR8)
                command("Tệp đã tạo","tray.full.fill") { history = true }
            }
            if !problem.isEmpty { Text(problem).font(.footnote).foregroundColor(.orange) }
        }.padding(15).background(Color(red:0.082,green:0.11,blue:0.17),in:RoundedRectangle(cornerRadius:22))
        .fileImporter(isPresented:$picker,allowedContentTypes:[.folder]) { result in
            do {
                let chosen = FolderGrant(try result.get())
                source = chosen
                catalog.scan(chosen)
                showData = true
                problem = ""
            } catch { problem = error.localizedDescription }
        }
        .sheet(isPresented:$showData) {
            SharedAppBrowser(model:catalog)
                .safeAreaInset(edge:.bottom) {
                    Button("Đóng") { showData = false }.buttonStyle(.bordered).padding(8)
                        .frame(maxWidth:.infinity).background(.regularMaterial)
                }
        }
        .sheet(item:$viewer) { SharedDirectoryViewer(location:$0) }
        .sheet(isPresented:$history,onDismiss:{
            if let snapshot = toLoad {
                toLoad = nil
                host.edit(.r8(snapshot))
            }
        }) {
            R8History { snapshot in
                toLoad = snapshot
                history = false
            }
        }
    }
}

@MainActor
struct R8History: View {
    @Environment(\.dismiss) private var dismiss
    let open: (R8Scan.Snapshot) -> Void
    @State private var rows: [DeviceSpace.Item] = []
    @State private var restoring: DeviceSpace.Item?
    @State private var sharing: URL?
    @State private var folder: OpenSharedDirectory?
    @State private var message = ""
    @State private var busy = false

    private func refresh() {
        do { rows = try DeviceSpace.current.history() }
        catch { message = error.localizedDescription }
    }
    private func restore(_ item: DeviceSpace.Item) {
        busy = true
        Task {
            defer { busy = false }
            do {
                let result = try await Task.detached(priority:.userInitiated) {
                    try DeviceSpace.current.restore(item)
                }.value
                refresh()
                message = "Đã khôi phục bản sao riêng trong " + result.id + "."
            } catch { message = error.localizedDescription }
        }
    }
    private func row(_ item: DeviceSpace.Item) -> some View {
        VStack(alignment:.leading,spacing:9) {
            Label(item.restored ? "Bản khôi phục" : "Đã sửa \(item.edits) giá trị",systemImage:item.restored ? "clock.arrow.circlepath" : "checkmark.circle.fill")
                .font(.caption.bold()).foregroundColor(.accentColor)
            Text(item.name).font(.headline).lineLimit(2).textSelection(.enabled)
            Text(item.id).font(.caption.monospaced()).foregroundColor(.secondary).textSelection(.enabled)
            HStack {
                Button("Nạp sửa") {
                    do { open(try DeviceSpace.current.read(item)) }
                    catch { message = error.localizedDescription }
                }
                Spacer()
                Button("Chia sẻ") {
                    do { sharing = try DeviceSpace.current.checkedURL(item) }
                    catch { message = error.localizedDescription }
                }
                if !item.restored {
                    Spacer()
                    Button("Khôi phục") { restoring = item }
                }
            }.buttonStyle(.borderless).font(.subheadline.weight(.semibold)).frame(minHeight:40)
        }.padding(.vertical,4)
    }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        do {
                            let url = try DeviceSpace.current.results()
                            folder = OpenSharedDirectory(space:FolderGrant(url),url:url,title:"AIM")
                        } catch { message = error.localizedDescription }
                    } label: { Label("Mở Device Storage / AIM",systemImage:"folder.fill") }
                    if !message.isEmpty { Text(message).font(.footnote) }
                    if busy { ProgressView("Đang khôi phục…") }
                } footer: { Text("Mỗi lần lưu tạo một thư mục riêng. Khôi phục lấy lại dữ liệu khi mở phiên R8 đó và giữ nguyên các bản đã tạo.") }
                Section("Lịch sử · \(rows.count)") {
                    if rows.isEmpty { Text("Chưa có bản AIM R8 nào.").foregroundColor(.secondary) }
                    ForEach(rows) { item in row(item) }
                }
            }.disabled(busy)
            .navigationTitle("Tệp đã tạo").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.confirmationAction) { Button("Đóng") { dismiss() }.disabled(busy) }
            }
            .onAppear { refresh() }
            .sheet(item:$folder) { SharedDirectoryViewer(location:$0) }
            .sheet(isPresented:Binding(get:{sharing != nil},set:{ if !$0 { sharing = nil } })) {
                if let url = sharing { ActivityShareSheet(items:[url]) }
            }
            .confirmationDialog("Tạo lại bản gốc trong thư mục mới?",isPresented:Binding(get:{restoring != nil},set:{if !$0 {restoring = nil}}),presenting:restoring) { item in
                Button("Khôi phục bản sao") { restore(item) }
                Button("Hủy",role:.cancel) {}
            } message: { item in Text(item.name) }
        }.interactiveDismissDisabled(busy)
    }
}
