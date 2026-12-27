import SwiftUI
import UniformTypeIdentifiers

private enum Overlay: String, Identifiable {
    case sources, scanner, peers, files, avatarFolder
    var id: String { rawValue }
}

@MainActor
struct InfinityWorkspace: View {
    let visible: Bool
    @StateObject private var music = InfintyMusic()
    @EnvironmentObject private var destination: AvatarDestination
    @EnvironmentObject private var host: PatchDraftCoordinator
    @EnvironmentObject private var store: StorageManager
    @StateObject private var session = FormaSession()
    @StateObject private var meter = FrameMeter()
    @StateObject private var weather = WeatherFeed()
    @State private var selected = Destination.home
    @State private var draft = CustomAvatarProfile.start
    @State private var page: Overlay?
    @State private var fromBrowser: FormaOutput?
    @State private var request: ImportAction?
    @State private var picking = false
    @State private var comparing = false
    @State private var externalURL: URL?
    @State private var importToBody = false
    @State private var busy = false
    @State private var transfer: FormaOutput?
    @State private var queuedProfile: CustomAvatarProfile?
    @State private var scanData = Data()
    @State private var scanName = ""
    @State private var r8Transfer: FormaOutput?
    @State private var surfaceMode = true
    @State private var toast = ""
    @State private var ticket = UUID()
    @Environment(\.scenePhase) private var phase
    @AppStorage("InfinityTab.showFPS") private var showFPS = true
    @AppStorage("InfinityTab.showWeather") private var showWeather = false
    @AppStorage("InfinityTab.weatherCity") private var city = "Hà Nội"
    @AppStorage("InfinityTab.color") private var tone = Ink.tones[0]

    var body: some View {
        workspace.environmentObject(session).environmentObject(destination).environmentObject(music).environmentObject(store)
            .onChange(of:session.output?.id) { _ in
                guard let file = session.output, !file.isModel else { return }
                destination.exported(name:file.name,data:file.bytes,source:session.source)
            }
    }
    private var workspace: some View {
        ZStack(alignment:.top) {
            Ink.canvas.ignoresSafeArea()
            LinearGradient(colors:[Ink.rgb(tone).opacity(0.055),Color.clear],startPoint:.topLeading,endPoint:.bottom)
                .ignoresSafeArea().allowsHitTesting(false)
            infinityWorkspace
                .frame(maxWidth:.infinity,maxHeight:.infinity)
            if busy {
                Color.black.opacity(0.52).ignoresSafeArea()
                ProgressView("Đang đọc tệp…").padding(24).background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:20))
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            }
            if !toast.isEmpty {
                Label(toast,systemImage:"checkmark.circle.fill").font(.subheadline.bold())
                    .padding(13).background(.regularMaterial,in:Capsule()).padding(.top,8).allowsHitTesting(false)
            }
        }.accentColor(Ink.rgb(tone)).tint(Ink.rgb(tone))
        .onAppear { start(); acceptRequest() }
        .onChange(of:host.openEditor?.id) { _ in acceptRequest() }
        .onChange(of:visible) { _ in sensors() }
        .onDisappear { music.scene(false); meter.enable(false); weather.stop() }
        .onChange(of:phase) { _ in sensors() }
        .onChange(of:showFPS) { _ in sensors() }
        .onChange(of:showWeather) { _ in sensors() }
        .onChange(of:session.opened) { number in
            if selected == .aim { switchTo(.aim) }
            if number > 1 { confirm("Đã nạp \(session.source?.count ?? 0) byte") }
        }
        .onChange(of:session.openModel) { _ in openInfinity(.bodyTab); confirm("Đã nạp mẫu 3D") }
        .sheet(item:$page,onDismiss:afterPanel) { item in panel(item).accentColor(Ink.rgb(tone)).tint(Ink.rgb(tone)) }
        .sheet(item:$session.output,onDismiss:adoptOutput) { file in
            FormaExportSheet(file:file,store:store) { transfer = file }.accentColor(Ink.rgb(tone))
        }
        .sheet(isPresented:$picking,onDismiss:finishPick) {
            InfinityDocumentPicker { url in
                externalURL = url
                picking = false
            }
        }
        .alert("Infinity",isPresented:Binding(get:{session.notice != nil},set:{ if !$0 {session.notice = nil} })) {
            Button("Đóng",role:.cancel) {}
        } message: { Text(session.notice ?? "") }
        .confirmationDialog("Bạn muốn nạp tệp mới thế nào?",isPresented:Binding(
            get:{session.pending != nil},set:{ if !$0 {session.pending = nil} }),titleVisibility:.visible,presenting:session.pending) { file in
            Button("Dùng thông số trong tệp mới"){ session.resolve(file,keep:false) }
            Button("Áp dụng thêm các thay đổi hiện tại"){ session.resolve(file,keep:true) }
            Button("Hủy",role:.cancel){ session.pending = nil }
        } message: { file in Text(file.name) }
    }
    private func acceptRequest() {
        guard let ticket = host.openEditor else { return }
        host.openEditor = nil
        switch ticket.action {
        case .show(let next): switchTo(next)
        case .avatarImport: importAvatar()
        case .r8(let snapshot):
            switchTo(.avatar)
            if let snapshot = snapshot {
                scanData = snapshot.bytes
                scanName = snapshot.name
                page = .scanner
            } else { scanner() }
        case .load(let bytes,let name):
            session.open(bytes,name:name)
            switchTo(.bodyTab)
        case .open(let url):
            read(url,compare:false,body:true)
        case .importAction(let action):
            request = action
            afterPanel()
        }
    }
    private func openInfinity(_ next:Destination) {
        switchTo(next)
    }
    private var infinityWorkspace: some View {
        VStack(spacing:0) {
            screen.frame(maxWidth:.infinity,maxHeight:.infinity)
            Dock(active:selected,select:switchTo)
        }.frame(maxWidth:780)
    }
    @ViewBuilder private var screen: some View {
        switch selected {
        case .home:
            InfintyHome(session:session,weather:weather,meter:meter,load:sources,importAvatar:importAvatar,navigate:switchTo,r8:scanner,link:peers)
        case .avatar:
            AvatarPage(session:session,store:store,draft:$draft,load:sources,r8:scanner,importAvatar:importAvatar,link:peers,
                       goBody:{switchTo(.bodyTab)},asSurface:$surfaceMode)
        case .aim:
            AimPage(session:session,load:sources,r8:scanner) { region in
                session.send("tab",region)
                selected = .bodyTab
            }
        case .bodyTab:
            FormaBodyTab(session:session,openFile:bodyImport,more:sources,
                         compare:{chooseExternal(true,false)})
        case .settings:
            PreferencesPage(meter:meter,weather:weather,store:store,connect:peers,copies:sources,importFile:bodyImport,
                            notify:{session.notice = $0})
        }
    }
    @ViewBuilder private func panel(_ item:Overlay) -> some View {
        switch item {
        case .files,.avatarFolder:
            InfintyBrowser(startAtAvatar:item == .avatarFolder) { bytes,name in
                fromBrowser = FormaOutput(name:name,bytes:bytes,isModel:false)
                page = nil
            }
        case .sources: ImportPanel(store:store,hasSource:session.source != nil) { action in request = action; page = nil }
        case .scanner: R8Editor(initial:scanData,initialName:scanName) { value in
            r8Transfer = FormaOutput(name:value.name,bytes:value.bytes,isModel:false)
            page = nil
        }
        case .peers: ConnectionPage(draft:draft) { queuedProfile = $0 }
        }
    }
    private func sources() { page = .sources }
    private func peers() {
        let info = Bundle.main.infoDictionary
        guard let usage = info?["NSLocalNetworkUsageDescription"] as? String, !usage.isEmpty,
              let types = info?["NSBonjourServices"] as? [String], types.contains("_infinty-share._tcp") else {
            session.notice = "Bản ứng dụng này chưa khai báo quyền kết nối mạng cục bộ cho Infinity."
            return
        }
        page = .peers
    }
    private func importAvatar() {
        switchTo(.avatar)
        DispatchQueue.main.async { chooseExternal(false,false) }
    }
    private func scanner() {
        do {
            scanName = session.state?.filename ?? "assetindexer"
            if session.source == nil { scanData = Data() } else { scanData = try session.asset() }
            page = .scanner
        } catch { session.notice = error.localizedDescription }
    }
    private func confirm(_ text:String) {
        let id = UUID()
        ticket = id
        toast = text
        DispatchQueue.main.asyncAfter(deadline:.now()+1.8) {
            if ticket == id { toast = "" }
        }
    }
    private func switchTo(_ next:Destination) {
        if next == .aim, let s = session.state, s.hasHands, s.tab != "aim" {
            let side = s.side == "R" ? "R" : "L"
            session.send("tab","aim",0,side)
        } else if next == .bodyTab && (session.state?.tab == "aim" || session.state?.tab == "float") {
            session.send("tab","head")
        }
        selected = next
    }
    private func sensors() {
        music.scene(visible && phase == .active)
        meter.enable(showFPS && visible && phase == .active)
        if showWeather && visible && phase == .active { weather.refresh(city) } else { weather.stop() }
    }
    private func start() {
        if Province.resolve(city) == nil { city = "Hà Nội" }
        sensors()
        if session.state == nil {
            let sample = UnityFSEngine.loadBundledAvatarDefault()
            session.start(sample?.data,name:sample?.name ?? BundledInfo.defaultAvatarFileName)
        }
    }
    private func adoptOutput() {
        if let next = transfer {
            transfer = nil
            session.adopt(next.editable ?? next.bytes,name:next.name)
        }
    }
    private func afterPanel() {
        scanData = Data()
        store.refreshFiles()
        if let edited = r8Transfer {
            r8Transfer = nil
            let opened = session.opened
            session.adopt(edited.bytes,name:edited.name)
            if session.opened != opened {
                surfaceMode = false
                draft.useAvatarHead = false
                draft.dimensions?.removeValue(forKey:"neck")
                draft.dimensions?.removeValue(forKey:"neckW")
                draft.neckScale = nil
                confirm("Đã nạp đầu và cổ R8")
            }
            openInfinity(.avatar)
            return
        }
        if let chosen = fromBrowser {
            fromBrowser = nil
            session.open(chosen.bytes,name:chosen.name)
            openInfinity(.home)
            return
        }
        if let profile = queuedProfile {
            queuedProfile = nil
            draft = profile
            openInfinity(.avatar)
            confirm("Đã nhận cấu hình")
        }
        guard let action = request else { return }
        request = nil
        switch action {
        case .tools: DispatchQueue.main.async { page = .files }
        case .choose: DispatchQueue.main.async { chooseExternal(false,selected == .bodyTab) }
        case .compare: DispatchQueue.main.async { chooseExternal(true,false) }
        case .original:
            if let sample = UnityFSEngine.loadBundledAvatarDefault(){ session.open(sample.data,name:sample.name) }
            else { session.notice = "Thiếu tệp gốc." }
        case .sample: defaultFile()
        case .stored(let item): read(item.url,compare:false)
        case .saveOriginal:
            if let data = session.source {
                do {
                    try UnityFSEngine.saveAsOriginalSlot(slot:"avatar",data:data,fileName:session.state?.filename ?? "assetindexer")
                    confirm("Đã ghim tệp nguồn")
                } catch { session.notice = error.localizedDescription }
            }
        case .restoreDefault: UnityFSEngine.clearOriginalSlot(slot:"avatar"); defaultFile()
        }
    }
    private func defaultFile() {
        if let url = Bundle.main.url(forResource:"avatar_default",withExtension:"bin") {
            read(url,compare:false,alias:BundledInfo.defaultAvatarFileName)
        } else { session.notice = "Thiếu mẫu tích hợp." }
    }
    private func chooseExternal(_ compare: Bool, _ body: Bool) {
        guard !busy && !picking else { return }
        comparing = compare
        importToBody = body
        externalURL = nil
        picking = true
    }
    private func bodyImport() { chooseExternal(false,true) }
    private func finishPick() {
        guard let url = externalURL else { return }
        externalURL = nil
        read(url,compare:comparing,body:importToBody)
    }
    private func read(_ url:URL,compare:Bool,alias:String? = nil,body:Bool = false) {
        guard !busy else { session.notice = "Đang nạp tệp khác. Hãy thử lại sau khi hoàn tất.";return }
        busy = true
        let name = alias ?? url.lastPathComponent
        Task { @MainActor in
            defer { busy = false }
            do {
                let input = try await Task.detached(priority:.userInitiated) {
                    let bytes = try AssetRead.read(url)
                    if compare { return InfinityInput(bytes:bytes,name:name) }
                    return try InfinityInput.decode(bytes,name:name)
                }.value
                if compare { session.compare(input.bytes); return }
                let previous = session.opened
                session.open(input.bytes,name:input.name)
                if body && (session.opened != previous || session.pending != nil) {
                    openInfinity(.bodyTab)
                }
            } catch { session.notice = error.localizedDescription }
        }
    }
}
