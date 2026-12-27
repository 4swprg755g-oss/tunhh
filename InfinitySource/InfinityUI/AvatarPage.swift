import SwiftUI

extension CustomAvatarProfile {
    static var start: CustomAvatarProfile {
        CustomAvatarProfile(name:"Avatar tùy chỉnh",posX:-0.32,posY:0,posZ:-0.01,scaleX:1.52,scaleY:1.55,scaleZ:1.52,
                            atena:false,handPillar:false,armLength:1.85,armThickness:1.45,bodyMultiplier:1,hitboxMultiplier:1)
    }
    var preset: AvatarPreset {
        let candidate = AvatarPreset(rawValue:presetID ?? 7) ?? .avatarCustom
        return candidate == .avatarR8 ? .avatarCustom : candidate
    }
    mutating func choose(_ new: AvatarPreset) {
        let d = new.defaults
        name = new.title
        presetID = new.id
        posX = d.px; posY = d.py; posZ = d.pz
        scaleX = d.sx; scaleY = d.sy; scaleZ = d.sz
        useAvatarHead = true
    }
    var safeToImport: Bool {
        let primary = [posX,posY,posZ,scaleX,scaleY,scaleZ,armLength,armThickness,bodyMultiplier,hitboxMultiplier]
        let extra = [chestPosX,chestPosY,chestScaleX,chestScaleY,chestScaleZ,hipsScale,headShiftVertical,headShiftHorizontal,headShiftDepth,neckScale,legScale]
        let validColumns: Set<String> = ["Lpole","Rpole","LlegPole","RlegPole","LshoulderPole","RshoulderPole"]
        let validDimensions: Set<String> = ["size","stature","breadth","bodyDepth","height","chest","thick","neck","neckW"]
        guard resolvedColumns.keys.allSatisfy({ validColumns.contains($0) }),
              (dimensions ?? [:]).allSatisfy({ validDimensions.contains($0.key) && $0.value.isFinite && $0.value >= 0.1 && $0.value <= 10 })
        else { return false }
        return name.utf8.count <= 512 && (primary + extra.compactMap { $0 }).allSatisfy { $0.isFinite && abs($0) <= 100 }
    }
    func patch(_ bytes: Data, name: String, preserveHead: Bool) -> PatchResult {
        UnityFSEngine.applyAvatarPatch(source:bytes,fileName:name,preset:preset,
            posX:posX,posY:posY,posZ:posZ,scaleX:scaleX,scaleY:scaleY,scaleZ:scaleZ,
            atenaEnabled:false,handPillarEnabled:false,armLength:1,armThickness:1,
            bodyMultiplier:1,hitboxMultiplier:1,preserveHead:preserveHead)
    }
}
@MainActor
struct AvatarPage: View {
    @ObservedObject var session: FormaSession
    @ObservedObject var store: StorageManager
    @Binding var draft: CustomAvatarProfile
    let load: () -> Void
    let r8: () -> Void
    let importAvatar: () -> Void
    let link: () -> Void
    let goBody: () -> Void
    @Binding var asSurface: Bool
    @State private var saving = false
    @State private var chooseHead = false
    @State private var title = ""
    @State private var result: PatchResult?
    var body: some View {
        ScrollView(showsIndicators:false) {
            VStack(alignment:.leading,spacing:16) {
                HStack {
                    PageTitle("Avatar","person.crop.square")
                    Spacer()
                    Button("Nhập mã",action:link)
                    Button("Lưu mẫu") { title = draft.name; saving = true }
                }.font(.subheadline.bold())
                FileBadge(name:session.state?.filename ?? "",load:load)
                HStack(spacing:10) {
                    Button(action:importAvatar) { Label("Nạp từ Tệp",systemImage:"doc.badge.plus") }
                    Spacer()
                    Button(action:r8) { Label("AIM R8",systemImage:"person.crop.circle") }
                }.buttonStyle(.bordered).font(.subheadline.weight(.semibold))
                presets
                if !store.customProfiles.isEmpty { saved }
                Group {
                    Toggle("Dùng đầu và cổ Avatar",isOn:Binding(get:{ draft.useAvatarHead != false },set:{ draft.useAvatarHead = $0 }))
                    .font(.subheadline.bold()).surface()
                    if draft.useAvatarHead != false { tuning }
                    columns
                    proportions
                    Button {
                        do { try session.previewAvatar(draft); goBody() }
                        catch { session.notice = error.localizedDescription }
                    } label: { Label("Áp dụng thanh chỉnh và cột vào Cơ thể",systemImage:"person.crop.square") }
                        .buttonStyle(AccentButton(filled:false)).disabled(session.source == nil)
                    Text("Cập nhật cả Nam và Nữ. Có thể hoàn tác trong Cơ thể. Góc riêng của mẫu chỉ áp dụng khi tạo tệp Avatar.").hint()
                    outputOptions
                }
                Button {
                    if draft.useAvatarHead == false { process(preserveHead:true) }
                    else if session.state?.headConflict == true || session.state?.headSpecial == true { chooseHead = true }
                    else { process(preserveHead:false) }
                } label: { Label("Tạo tệp Avatar đã chỉnh sửa",systemImage:"wand.and.stars") }
                    .buttonStyle(AccentButton()).disabled(session.source == nil)
                if let patch = result { resultPanel(patch) }
                Text("Nếu chỉ muốn chỉnh cột hoặc thân, hãy tắt Dùng đầu và cổ Avatar.").hint()
            }.padding(16)
        }
        .onChange(of:asSurface) { _ in result = nil }
        .onChange(of:draft.fingerprint) { _ in result = nil }
        .onChange(of:session.opened) { _ in result = nil }
        .sheet(isPresented:$saving) { saveForm }
        .confirmationDialog("Dùng phần đầu nào cho bản xuất?",isPresented:$chooseHead,titleVisibility:.visible) {
            Button("Giữ đầu và cổ Cơ thể") { process(preserveHead:true) }
            Button("Dùng đầu và cổ Avatar cho cả Nam và Nữ") { process(preserveHead:false) }
            Button("Hủy",role:.cancel) {}
        } message: { Text("Chọn Avatar để gắn lại đầu trên cổ, tắt Đầu cột và thay thông số đầu cho cả hai mẫu. Chọn Cơ thể để giữ phần đầu và cổ đã chỉnh.") }
    }
    private var presets: some View {
        VStack(alignment:.leading,spacing:12) {
            SectionLabel(name:"Chọn mẫu",trailing:"08 + R8")
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:10) {
                ForEach(AvatarPreset.allCases) { item in
                    let selected = draft.preset == item
                    Button {
                        if item == .avatarR8 { r8() } else { draft.choose(item) }
                    } label: {
                        VStack(alignment:.leading,spacing:7) {
                            HStack {
                                Text(item.code).font(.system(.caption,design:.monospaced).bold())
                                    .foregroundColor(.accentColor).padding(.horizontal,8).padding(.vertical,4)
                                    .background(Color.accentColor.opacity(0.12)).cornerRadius(8)
                                Spacer()
                                Image(systemName:selected ? "checkmark.circle.fill" : item == .avatarR8 ? "arrow.up.right" : "circle")
                                    .foregroundColor(selected ? Color.accentColor : Ink.muted)
                            }
                            Text(item.title).font(.caption.bold()).foregroundColor(.white)
                                .lineLimit(2).fixedSize(horizontal:false,vertical:true)
                            Text(item == .avatarR8 ? "Đầu và cổ · Float32" : String(format:"X %.5g · %.3g×",item.defaults.px,item.defaults.sx))
                                .font(.caption2.monospacedDigit()).foregroundColor(Ink.muted)
                        }.padding(12).frame(maxWidth:.infinity,minHeight:110,alignment:.topLeading)
                            .background(selected ? Color.accentColor.opacity(0.12) : Ink.panel)
                            .cornerRadius(17).overlay(RoundedRectangle(cornerRadius:17).stroke(selected ? Color.accentColor : Ink.stroke))
                    }.buttonStyle(.plain)
                }
            }
        }
    }
    private var saved: some View {
        VStack(alignment:.leading,spacing:10) {
            SectionLabel(name:"Mẫu đã lưu")
            ForEach(store.customProfiles) { profile in
                HStack {
                    Button { draft = profile } label: { Text(profile.name).lineLimit(2).foregroundColor(.white) }
                    Spacer()
                    Menu {
                        Button("Dùng mẫu") { draft = profile }
                        Button("Sao chép mã") { UIPasteboard.general.string = profile.exportShareCode() }
                        Button("Xóa mẫu",role:.destructive) {
                            if let i = store.customProfiles.firstIndex(where: { $0.id == profile.id }) {
                                store.deleteProfile(at:IndexSet(integer:i))
                            }
                        }
                    } label: { Image(systemName:"ellipsis.circle").frame(width:36,height:36) }
                }.font(.subheadline)
            }
        }.surface()
    }
    private var tuning: some View {
        VStack(alignment:.leading,spacing:13) {
            HStack {
                Text("Tinh chỉnh đầu Avatar").font(.headline)
                Spacer()
                Button("Mặc định") { let selected = draft.preset; draft.choose(selected) }.font(.caption.bold())
            }
            HStack {
                Button("↑ Nhẹ tâm") { draft.posX = max(-0.6,draft.posX - 0.025) }.buttonStyle(AccentButton(filled:false))
                Button("↓ Đầm tâm") { draft.posX = min(0.1,draft.posX + 0.025) }.buttonStyle(AccentButton(filled:false))
            }
            slider("Lên / Xuống tâm · X",$draft.posX,-0.6...0.1,0.005)
            slider("Trước / Sau · Y",$draft.posY,-0.6...0.6,0.001)
            slider("Lệch ngang · Z",$draft.posZ,-0.6...0.6,0.001)
            slider("Dài đầu · X",$draft.scaleX,0.8...3,0.02)
            slider("Sâu đầu · Y",$draft.scaleY,0.8...3,0.02)
            slider("Ngang đầu · Z",$draft.scaleZ,0.8...3,0.02)
        }.surface()
    }
    private func dimension(_ key:String) -> Binding<Float> {
        Binding(get:{
            if let value = draft.dimensions?[key] { return value }
            if key == "neck", let old = draft.neckScale, old != 1 { return old }
            if key == "size" && draft.bodyMultiplier != 1 { return draft.bodyMultiplier }
            return session.state?.avatarDimensions[key] ?? 1
        }, set:{ value in
            var fields = draft.dimensions ?? [:]
            fields[key] = value
            draft.dimensions = fields
        })
    }
    private var proportions: some View {
        VStack(alignment:.leading,spacing:13) {
            HStack {
                Text("Cổ và toàn thân").font(.headline)
                Spacer()
                Button("Theo tệp") {
                    draft.dimensions = nil
                    draft.neckScale = 1
                    draft.bodyMultiplier = 1
                }.font(.caption.bold())
            }
            if draft.useAvatarHead != false {
                slider("Dài cổ",dimension("neck"),0.2...4,0.05)
                slider("Dày cổ",dimension("neckW"),0.2...4,0.05)
                Divider()
            }
            slider("Kích cỡ toàn thân",dimension("size"),0.2...4,0.05)
            slider("Chiều cao",dimension("stature"),0.2...4,0.05)
            slider("Chiều rộng",dimension("breadth"),0.2...4,0.05)
            slider("Chiều sâu",dimension("bodyDepth"),0.2...4,0.05)
            DisclosureGroup("Thân trên") {
                VStack(spacing:12) {
                    slider("Dài thân",dimension("height"),0.2...4,0.05)
                    slider("Rộng thân",dimension("chest"),0.2...4,0.05)
                    slider("Dày thân",dimension("thick"),0.2...4,0.05)
                }.padding(.top,10)
            }
            Text("Thanh chưa chỉnh hiển thị mẫu đang chọn trong Cơ thể. Kéo để áp dụng cho cả Nam và Nữ. Bấm Theo tệp để bỏ các thay đổi này.").hint()
        }.surface()
    }
    private func column(_ label:String,_ key:String) -> some View {
        let initial = session.state?.avatarColumns[key] ?? 0
        let mixed = initial == -1 && draft.resolvedColumns[key] == nil
        let binding = Binding<Bool>(get:{
            draft.resolvedColumns[key] ?? (initial == 1)
        }, set:{ flag in
            var changes = draft.resolvedColumns
            changes[key] = flag
            draft.handPillar = false
            draft.columns = changes
        })
        return VStack(alignment:.leading,spacing:3) {
            Toggle(label,isOn:binding)
                .accessibilityLabel(label + " " + (key.hasPrefix("L") ? "trái" : "phải"))
            if mixed { Text("Nam và Nữ khác nhau").font(.caption2).foregroundColor(.orange) }
        }.frame(maxWidth:.infinity)
    }
    private func pair(_ name:String,_ key:String) -> some View {
        HStack(spacing:14) {
            column(name,"L" + key)
            Divider().frame(height:28)
            column(name,"R" + key)
        }
    }
    private var columns: some View {
        VStack(alignment:.leading,spacing:15) {
            HStack {
                Label("Cột tay, chân và vai",systemImage:"figure.stand").font(.headline)
                Spacer()
                Button("Theo tệp") { draft.columns = nil; draft.handPillar = false }.font(.caption.bold())
            }
            HStack {
                Text("TRÁI").frame(maxWidth:.infinity,alignment:.leading)
                Text("PHẢI").frame(maxWidth:.infinity,alignment:.leading)
            }.font(.caption.bold()).foregroundColor(.accentColor)
            pair("Tay","pole")
            Divider()
            pair("Chân","legPole")
            Divider()
            pair("Vai","shoulderPole")
            Button("Tắt cả 6 cột") {
                draft.handPillar = false
                draft.columns = ["Lpole":false,"Rpole":false,"LlegPole":false,"RlegPole":false,
                                 "LshoulderPole":false,"RshoulderPole":false]
            }.buttonStyle(AccentButton(filled:false))
            Text("Dùng cùng thông số cột với Cơ thể. Bên chưa chỉnh giữ nguyên. Tắt Dùng đầu và cổ Avatar nếu chỉ chỉnh cột.").hint()
        }.font(.subheadline).surface()
    }
    private var outputOptions: some View {
        VStack(alignment:.leading,spacing:12) {
            Text("Cách xuất đầu, cổ và thân").font(.headline)
            Picker("Cách ghi",selection:$asSurface) {
                Text("Xương").tag(false)
                Text("Lưới · Thử nghiệm").tag(true)
            }.pickerStyle(.segmented)
            if asSurface {
                Text("Chuyển thay đổi sang ma trận lưới để thử khi hoạt ảnh đặt lại xương. Giữ bản Xương để chỉnh tiếp. Tránh nạp lại bản lưới rồi áp dụng cùng tỉ lệ lần nữa.").hint()
            } else {
                Text("Ghi thông số xương vào bản sao có thể chỉnh tiếp.").hint()
            }
        }.surface()
    }
    private func slider(_ title:String, _ value:Binding<Float>, _ range:ClosedRange<Float>, _ step:Float) -> some View {
        let binding = Binding<Float>(get:{ min(range.upperBound,max(range.lowerBound,value.wrappedValue)) },set:{ value.wrappedValue = $0 })
        return VStack(spacing:3) {
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                Text(String(format:"%.6f",value.wrappedValue)).font(.caption.monospacedDigit()).foregroundColor(.accentColor)
            }
            Slider(value:binding,in:range,step:step).accessibilityLabel(title)
        }
    }
    private var saveForm: some View {
        NavigationView {
            Form {
                TextField("Tên mẫu",text:$title)
                Button("Lưu cấu hình") {
                    var saved = draft
                    saved.name = String(title.trimmingCharacters(in:.whitespacesAndNewlines).prefix(65))
                    saved.id = UUID()
                    store.saveProfile(saved)
                    saving = false
                }.disabled(title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            }.navigationTitle("Lưu mẫu").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement:.cancellationAction){ Button("Hủy"){ saving = false } } }
        }.navigationViewStyle(.stack)
    }
    private func process(preserveHead: Bool) {
        do {
            guard let source = session.source else { return }
            let prepared = try session.prepareAvatar(draft,keep:preserveHead)
            let name = session.state?.filename ?? "assetindexer"
            let patch = draft.patch(prepared,name:name,preserveHead:preserveHead)
            if patch.summary.contains("Không tìm thấy") { session.notice = patch.summary; return }
            let logical = patch.outputData
            let report = try session.audit(logical,preserveHead:preserveHead)
            var bytes = logical
            var readback = report
            if asSurface {
                let converted = try session.surfaceOutput(logical)
                bytes = converted.bytes
                readback = "Bản lưới · Đã đối chiếu ma trận\n" + converted.report + "\nThông số trước khi chuyển sang lưới\n" + report
            }
            guard bytes.count == source.count else {
                session.notice = "Kích thước tệp đã thay đổi. Đã dừng xuất."
                return
            }
            let count = zip(bytes,source).reduce(0) { n,pair in n + (pair.0 == pair.1 ? 0 : 1) }
            let label = preserveHead ? "Giữ đầu và cổ Cơ thể" : "Dùng đầu và cổ Avatar"
            result = PatchResult(outputData:logical,fileName:name,changedBytesCount:count,changes:patch.changes,
                                 summary:label + " · " + String(count) + " byte thay đổi\n" + readback)
            session.output = FormaOutput(name:name,bytes:bytes,isModel:false,headReadback:readback,editable:asSurface ? logical : nil)
        } catch { session.notice = error.localizedDescription }
    }
    private func resultPanel(_ patch:PatchResult) -> some View {
        VStack(alignment:.leading,spacing:12) {
            Text(patch.summary).font(.subheadline)
            Button("Chỉnh tiếp bản Xương trong Cơ thể") { session.adopt(patch.outputData,name:patch.fileName); goBody() }
                .buttonStyle(AccentButton(filled:false))
            DisclosureGroup("Chi tiết xương đầu") {
                ForEach(patch.changes) { row in
                    Text(row.field + " · " + row.beforeVal + " → " + row.afterVal).hint()
                }
            }
        }.surface()
    }
}
private extension CustomAvatarProfile {
    var fingerprint: Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(self)) ?? Data()
    }
}
