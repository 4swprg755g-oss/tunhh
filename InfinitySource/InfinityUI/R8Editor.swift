import SwiftUI
import UniformTypeIdentifiers

/// Work on a snapshot. A reference match never determines whether editing is allowed.
@MainActor
struct R8Editor: View {
    let initial: Data
    let initialName: String
    let adopt: ((R8Scan.Snapshot) -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var model: R8Scan.Snapshot?
    @State private var sex = R8Scan.Sex.male
    @State private var part = R8Scan.Part.head
    @State private var paired = true
    @State private var draft: [Int:String] = [:]
    @State private var previous: [[Int:String]] = []
    @State private var picking = false
    @State private var history = false
    @State private var busy = false
    @State private var started = false
    @State private var items: [R8File] = []
    @State private var pending: Action?
    @State private var progress = ""
    @State private var revealBatch = false
    @State private var problem = ""
    @State private var saved: DeviceSpace.Item?
    @State private var sharing: URL?
    @State private var job: Task<Void,Never>?
    @State private var confirmTransfer = false
    @State private var viewer: OpenSharedDirectory?
    @FocusState private var focused: Int?

    private enum Action {
        case pick, original, history, reset, close
        case load(URL)
    }
    private var dirty: Bool {
        guard let model = model else { return false }
        return (try? model.changes(draft).isEmpty) != true
    }
    private func request(_ action:Action) {
        focused = nil
        if dirty { pending = action } else { perform(action) }
    }
    private func perform(_ action:Action) {
        switch action {
        case .pick: picking = true
        case .close: dismiss()
        case .history: history = true
        case .reset: reset()
        case .original: items = []; start()
        case .load(let url): revealBatch = false; load(url)
        }
    }
    private func reset() {
        draft = [:]
        previous = []
        saved = nil
        problem = ""
    }
    private func accept(_ value:R8Scan.Snapshot) {
        model = value
        sex = value.rigs[.male] == nil ? .female : .male
        part = .head
        paired = value.rigs.count == 2
        reset()
    }
    private func start() {
        guard !initial.isEmpty else { problem = "Chọn tệp assetindexer để bắt đầu."; return }
        load(nil)
    }
    private func load(_ url:URL?) {
        let bytes = initial, name = initialName
        busy = true
        progress = "Đang xác minh xương…"
        job = Task { @MainActor in
            defer { busy = false }
            do {
                let snapshot = try await Task.detached(priority:.userInitiated) {
                    if let file = url { return try R8File.load(file) }
                    return try R8Scan.Snapshot(bytes,name:name)
                }.value
                if !Task.isCancelled { accept(snapshot) }
            } catch { problem = error.localizedDescription }
        }
    }
    private func scan(_ urls:[URL]) {
        guard !urls.isEmpty else { return }
        items = []
        problem = ""
        if urls.count == 1 { load(urls[0]); return }
        revealBatch = true
        busy = true
        job = Task { @MainActor in
            defer { busy = false }
            for (i,url) in urls.enumerated() {
                if Task.isCancelled { break }
                progress = "Kiểm tra \(i+1)/\(urls.count)"
                let item = await Task.detached(priority:.userInitiated) { R8File.inspect(url,index:i) }.value
                if !Task.isCancelled { items.append(item) }
            }
        }
    }
    private func save(_ snapshot:R8Scan.Snapshot) {
        let changes = draft
        focused = nil
        busy = true
        progress = "Đang lưu và đọc lại tệp…"
        problem = ""
        job = Task { @MainActor in
            defer { busy = false }
            do {
                let result = try await Task.detached(priority:.userInitiated) {
                    let file = try DeviceSpace.current.save(snapshot,drafts:changes)
                    return (file, try DeviceSpace.current.read(file))
                }.value
                let selected = sex, region = part, sync = paired
                accept(result.1)
                sex = selected
                part = region
                paired = sync
                saved = result.0
            } catch { problem = error.localizedDescription }
        }
    }

    private var sourcePanel: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack(spacing:12) {
                Image(systemName:"person.crop.square").font(.title2).foregroundColor(.accentColor)
                VStack(alignment:.leading,spacing:4) {
                    Text(model?.name ?? "Chưa chọn tệp").font(.subheadline.bold()).lineLimit(2).truncationMode(.middle)
                    if let model = model {
                        Text("\(model.bytes.count) byte  •  \(model.rigs.count) mẫu  •  Float32 LE")
                            .font(.caption).foregroundColor(.secondary)
                    }
                }
                Spacer(minLength:0)
            }
            HStack {
                Button { request(.pick) } label: { Label("Nạp từ Tệp",systemImage:"doc.badge.plus") }
                    .buttonStyle(.borderedProminent)
                Spacer()
                Button("Tệp đã tạo") { request(.history) }.buttonStyle(.bordered)
            }.font(.subheadline.bold())
            if !initial.isEmpty { Button("Nạp lại từ phiên Avatar") { request(.original) }.font(.footnote) }
        }.surface(14)
    }
    @ViewBuilder private var batch: some View {
        if !items.isEmpty {
            DisclosureGroup("Chọn tệp · \(items.filter { $0.error == nil }.count)/\(items.count) hợp lệ",isExpanded:$revealBatch) {
                ForEach(items) { item in
                    Button { request(.load(item.url)) } label: {
                        VStack(alignment:.leading,spacing:4) {
                            Text(item.url.lastPathComponent).font(.callout.weight(.medium))
                            Text(item.error ?? "Khớp mẫu tham chiếu R8 · \(item.matches)")
                                .font(.caption).foregroundColor(.secondary)
                        }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,6)
                    }.disabled(item.error != nil)
                }
            }.surface(14)
        }
    }

    private func selectors(_ snapshot:R8Scan.Snapshot,_ rig:R8Scan.Rig) -> some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("Bộ xương").font(.headline)
                Spacer()
                if snapshot.rigs.count == 2 {
                    Picker("Mẫu",selection:$sex) {
                        ForEach(R8Scan.Sex.allCases) { s in Text(s.rawValue).tag(s) }
                    }.pickerStyle(.segmented).frame(maxWidth:162)
                } else { Text(sex.rawValue) }
            }
            if snapshot.rigs.count == 2 {
                Toggle("Đồng bộ Nam và Nữ",isOn:$paired).font(.subheadline.weight(.medium))
                Text(paired ? "Giá trị bạn nhập tiếp theo sẽ áp dụng cho cả hai mẫu." : "Chỉ sửa mẫu đang chọn. Mỗi mẫu giữ các thay đổi riêng.").hint()
            }
            Picker("Phần cơ thể",selection:$part) {
                ForEach(R8Scan.Part.allCases) { p in Text(p.rawValue).tag(p) }
            }.pickerStyle(.segmented)
            Label(rig.joint(part).name,systemImage:"checkmark.shield.fill").font(.footnote.monospaced()).foregroundColor(.accentColor)
            if rig.renamed { Text("Cổ trong tệp này mang tên bone_Head. Đã xác minh bằng mã xương và liên kết với thân.").hint() }
            if rig.attached { Text("Đầu đang gắn trực tiếp với thân. Chỉnh cổ có thể không làm đầu di chuyển.").hint() }
        }.surface(14)
    }

    private func set(_ text:String,slot:Int,in snapshot:R8Scan.Snapshot,record:Bool = true) {
        if record {
            previous.append(draft)
            if previous.count > 64 { previous.removeFirst() }
        }
        for (key,rig) in snapshot.rigs where paired || key == sex {
            let joint = rig.joint(part)
            let i = joint.index(slot)
            draft[i] = text
        }
        problem = ""
        saved = nil
    }
    private func field(_ snapshot:R8Scan.Snapshot,_ joint:R8Scan.Joint,_ slot:Int) -> some View {
        let i = joint.index(slot)
        let old = joint.values[slot]
        let title = ["Lên / xuống","Trước / sau","Ngang","Dài","Sâu","Rộng"][slot < 3 ? slot : slot-4]
        let axis = ["X","Y","Z"][slot < 3 ? slot : slot-7]
        let binding = Binding<String>(get:{ draft[i] ?? R8Scan.display(old) },
                                     set:{ set($0,slot:slot,in:snapshot) })
        let current = BodyLayout.number(binding.wrappedValue)
        let valid = current.map { slot < 7 || ($0 != 0 && abs($0) <= 100) } ?? false
        let delta: Float = slot < 3 ? 0.005 : 0.05
        let value = current ?? old
        let range: ClosedRange<Float> = slot < 3 ? -1...1 : 0.05...4
        let slider = Binding<Float>(get:{ min(range.upperBound,max(range.lowerBound,value)) },set:{
            set(R8Scan.display($0),slot:slot,in:snapshot,record:false)
        })
        return VStack(alignment:.leading,spacing:7) {
            HStack {
                Text(title + " · " + axis).font(.subheadline.weight(.semibold))
                Spacer()
                TextField("Float32",text:binding).keyboardType(.numbersAndPunctuation)
                    .multilineTextAlignment(.trailing).font(.subheadline.monospacedDigit())
                    .focused($focused,equals:i).frame(maxWidth:145)
                    .padding(.horizontal,9).frame(minHeight:38)
                    .background(Color.black.opacity(0.24),in:RoundedRectangle(cornerRadius:10))
                    .foregroundColor(valid ? Color.accentColor : Color.orange)
                    .accessibilityLabel(R8Scan.labels[slot])
            }
            HStack(spacing:8) {
                Button { binding.wrappedValue = R8Scan.display(value-delta) } label: {
                    Image(systemName:"minus.circle.fill").font(.title2).frame(width:36,height:38)
                }.accessibilityLabel("Giảm " + title)
                Slider(value:slider,in:range,step:slot < 3 ? 0.001 : 0.01,onEditingChanged:{ active in
                    if active {
                        focused = nil
                        previous = Array((previous + [draft]).suffix(64))
                    }
                }).accessibilityLabel(title)
                Button { binding.wrappedValue = R8Scan.display(value+delta) } label: {
                    Image(systemName:"plus.circle.fill").font(.title2).frame(width:36,height:38)
                }.accessibilityLabel("Tăng " + title)
            }
            Text("Gốc  " + R8Scan.display(old) + "  ·  " + R8Scan.littleHex(old))
                .font(.caption.monospaced()).foregroundColor(.secondary).textSelection(.enabled)
            if let number = current, valid {
                if number.bitPattern != old.bitPattern {
                    Text("Mới  " + R8Scan.display(number) + "  ·  " + R8Scan.littleHex(number))
                        .font(.caption.monospaced()).foregroundColor(.accentColor).textSelection(.enabled)
                }
            } else { Text("Số không hợp lệ. Tỉ lệ phải khác 0 và có độ lớn tối đa 100.").font(.caption).foregroundColor(.orange) }
        }
    }
    private func values(_ snapshot:R8Scan.Snapshot,_ rig:R8Scan.Rig,_ scale:Bool) -> some View {
        let slots = scale ? [7,8,9] : [0,1,2]
        return VStack(alignment:.leading,spacing:11) {
            SectionLabel(name: (scale ? "Kích thước " : "Vị trí ") + part.rawValue.lowercased(),trailing:scale ? "SCALE" : "POSITION")
            ForEach(slots,id:\.self) { slot in
                field(snapshot,rig.joint(part),slot)
                if slot != slots.last { Divider() }
            }
        }.surface(15)
    }
    private func reference(_ snapshot:R8Scan.Snapshot) -> some View {
        DisclosureGroup("Đối chiếu R8 · \(snapshot.matches)/\(snapshot.rigs.count) mẫu") {
            VStack(alignment:.leading,spacing:10) {
                Text("Hai đoạn HEX cách nhau 16 byte ở điểm gắn tay trái. Chỉ dùng để đối chiếu. Các giá trị đầu và cổ được đọc riêng từ tệp.").hint()
                ForEach(R8Scan.Sex.allCases) { s in
                    if let r = snapshot.rigs[s] {
                        Text(s.rawValue + (r.matchesR8 ? " • Khớp" : " • Khác mẫu")).font(.footnote.bold())
                    }
                }
                Text(R8Scan.hex).font(.caption2.monospaced()).textSelection(.enabled)
            }.padding(.top,8)
        }.surface(14)
    }
    private func output(_ result:DeviceSpace.Item) -> some View {
        VStack(alignment:.leading,spacing:10) {
            Label("Đã kiểm tra \(result.edits) giá trị",systemImage:"checkmark.circle.fill")
                .font(.headline).foregroundColor(.mint)
            Text("Device Storage / AIM / " + result.id + " / " + result.name).font(.footnote).textSelection(.enabled)
            HStack {
                Button("Mở thư mục") {
                    do {
                        let folder = try DeviceSpace.current.checkedURL(result).deletingLastPathComponent()
                        viewer = OpenSharedDirectory(space:FolderGrant(folder),url:folder,title:result.id)
                    } catch { problem = error.localizedDescription }
                }
                Spacer()
                Button("Chia sẻ") {
                    do { sharing = try DeviceSpace.current.checkedURL(result) }
                    catch { problem = error.localizedDescription }
                }
            }.buttonStyle(.bordered)
            if adopt != nil {
                Button("Nạp bản này vào Avatar") { confirmTransfer = true }
                    .font(.subheadline.bold())
            }
        }.surface(14)
    }
    @ViewBuilder private var footer: some View {
        if let snapshot = model {
            let count = try? snapshot.changes(draft).count
            VStack(spacing:7) {
                if count == nil { Text("Kiểm tra lại các ô số ở cả hai mẫu.").font(.caption).foregroundColor(.orange) }
                Button { save(snapshot) } label: {
                    Label("Tạo tệp AIM  ·  \(count ?? 0) thay đổi",systemImage:"square.and.arrow.down.fill")
                        .font(.headline).frame(maxWidth:.infinity,minHeight:36)
                }.buttonStyle(.borderedProminent).disabled((count ?? 0) == 0 || busy)
                Text("Tự lưu bản sao vào Device Storage / AIM").font(.caption).foregroundColor(.secondary)
            }.padding(.horizontal,16).padding(.vertical,9).background(.regularMaterial)
        }
    }
    private var panel: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:14) {
                sourcePanel.id("r8Top")
                batch
                if let result = saved { output(result) }
                if let snapshot = model, let rig = snapshot.rigs[sex] {
                    selectors(snapshot,rig)
                    values(snapshot,rig,false)
                    values(snapshot,rig,true)
                    reference(snapshot)
                    Button("Đặt lại các thay đổi") { request(.reset) }.disabled(!dirty)
                }
            }.padding(16)
        }.scrollDismissesKeyboard(.interactively)
         .background(Ink.canvas).disabled(busy)
         .safeAreaInset(edge:.bottom,spacing:0) { footer }
         .navigationTitle("Avatar · AIM R8").navigationBarTitleDisplayMode(.inline)
         .toolbar {
            ToolbarItem(placement:.cancellationAction) { Button("Đóng") { request(.close) }.disabled(busy) }
            ToolbarItem(placement:.primaryAction) {
                Button {
                    if let last = previous.popLast() { draft = last; saved = nil }
                } label: { Image(systemName:"arrow.uturn.backward") }.disabled(previous.isEmpty || busy).accessibilityLabel("Hoàn tác")
            }
            ToolbarItemGroup(placement:.keyboard) { Spacer(); Button("Xong") { focused = nil } }
         }
    }
    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                panel.onChange(of:saved?.id) { id in
                    if id != nil { withAnimation { proxy.scrollTo("r8Top",anchor:.top) } }
                }
            }
        }
        .overlay {
            if busy { ProgressView(progress).padding(22).background(.regularMaterial,in:RoundedRectangle(cornerRadius:14)) }
        }
        .onAppear { if !started { started = true; start() } }
        .interactiveDismissDisabled(busy || dirty)
        .fileImporter(isPresented:$picking,allowedContentTypes:[.item],allowsMultipleSelection:true) { response in
            do { scan(try response.get()) } catch { problem = error.localizedDescription }
        }
        .sheet(isPresented:$history) {
            R8History { snapshot in items = []; accept(snapshot); history = false }
        }
        .sheet(item:$viewer) { SharedDirectoryViewer(location:$0) }
        .sheet(isPresented:Binding(get:{sharing != nil},set:{if !$0 { sharing = nil }})) {
            if let url = sharing { ActivityShareSheet(items:[url]) }
        }
        .confirmationDialog("Bỏ thay đổi chưa lưu?",isPresented:Binding(get:{pending != nil},set:{if !$0 {pending = nil}}),presenting:pending) { item in
            Button("Tiếp tục",role:.destructive) { perform(item) }
            Button("Hủy",role:.cancel) {}
        }
        .confirmationDialog("Thay phiên Avatar đang mở bằng bản R8 vừa lưu?",isPresented:$confirmTransfer,titleVisibility:.visible) {
            Button("Nạp vào Avatar") { if let snapshot = model { adopt?(snapshot) } }
            Button("Hủy",role:.cancel) {}
        } message: { Text("Các chỉnh sửa chưa lưu và lịch sử hoàn tác của phiên hiện tại sẽ được thay thế. Phần đầu và cổ R8 được giữ lại.") }
        .alert("Avatar AIM R8",isPresented:Binding(get:{!problem.isEmpty},set:{if !$0 { problem = "" }})) {
            Button("Đóng",role:.cancel) {}
        } message: { Text(problem) }
    }
}
