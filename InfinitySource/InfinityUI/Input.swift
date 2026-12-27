import SwiftUI
import UIKit
import JavaScriptCore
import UniformTypeIdentifiers

enum AssetRead {
    struct Failure: LocalizedError {
        let problem: String
        var errorDescription: String? { problem }
    }
    static func read(_ url: URL) throws -> Data {
        let scope = url.startAccessingSecurityScopedResource()
        defer { if scope { url.stopAccessingSecurityScopedResource() } }
        var coordinatorError: NSError?
        var result: Result<Data,Error>?
        let coordinator = NSFileCoordinator(filePresenter:nil)
        coordinator.coordinate(readingItemAt:url,options:.withoutChanges,error:&coordinatorError) { actual in
            result = Result {
                let values = try actual.resourceValues(forKeys:[.fileSizeKey,.isDirectoryKey,.isRegularFileKey])
                guard values.isDirectory != true, values.isRegularFile != false else {
                    throw Failure(problem:"Hãy chọn một tệp thay vì thư mục.")
                }
                let limit = 32 * 1024 * 1024
                guard (values.fileSize ?? 0) <= limit else { throw Failure(problem:"Kích thước tối đa là 32 MB.") }
                let handle = try FileHandle(forReadingFrom:actual)
                defer { try? handle.close() }
                var data = Data()
                while let block = try handle.read(upToCount:262144), !block.isEmpty {
                    guard data.count + block.count <= limit else { throw Failure(problem:"Tệp vượt quá 32 MB.") }
                    data.append(block)
                }
                guard !data.isEmpty else { throw Failure(problem:"Tệp đang trống hoặc chưa tải xong từ iCloud.") }
                return data
            }
        }
        if let failure = coordinatorError { throw failure }
        guard let answer = result else { throw Failure(problem:"iOS không trả về dữ liệu. Hãy tải tệp về iPhone trước.") }
        return try answer.get()
    }
}
enum ImportAction {
    case tools, choose, compare, sample, original, saveOriginal, restoreDefault
    case stored(StoredFileItem)
}
@MainActor
struct ImportPanel: View {
    @ObservedObject var store: StorageManager
    let hasSource: Bool
    let perform: (ImportAction) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var restore = false
    @State private var assign = false
    @State private var shared: URL?
    @State private var remove: StoredFileItem?
    @State private var backups = false
    private var items: [StoredFileItem] { backups ? store.backupFiles : store.savedFiles }
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    Button { perform(.choose) } label: {
                        VStack(spacing:9) {
                            RoundIcon(name:"doc.badge.plus",size:56)
                            Text("Chọn tệp trên iPhone").font(.headline).foregroundColor(.white)
                            Text("assetindexer · GLB từ Infinty hoặc Forma · 32 MB").font(.caption).foregroundColor(Ink.muted)
                        }.multilineTextAlignment(.center).frame(maxWidth:.infinity).padding(.vertical,23)
                            .background(Color.accentColor.opacity(0.075)).cornerRadius(22)
                            .overlay(RoundedRectangle(cornerRadius:22).stroke(Color.accentColor.opacity(0.6),style:StrokeStyle(lineWidth:1.3,dash:[6,5])))
                    }.buttonStyle(.plain)
                    DetailLink(symbol:"folder.fill",title:"Quản lý tệp",detail:"Tìm, sửa HEX và mở bản sao lưu") { perform(.tools) }.surface()
                    sources
                    SectionLabel(name:"Bản sao trong app")
                    Picker("Loại bản sao",selection:$backups) {
                        Text("Đã lưu").tag(false)
                        Text("Sao lưu").tag(true)
                    }.pickerStyle(.segmented)
                    if items.isEmpty {
                        Text("Chưa có bản sao. Dùng Xuất tệp để lưu phiên bản mới.").hint().surface()
                    } else { ForEach(items) { item in copy(item) } }
                }.padding(16)
            }.background(Ink.canvas.ignoresSafeArea())
                .navigationTitle("Nạp tệp").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement:.cancellationAction){ Button("Đóng"){ dismiss() } } }
        }.navigationViewStyle(.stack)
        .onAppear { store.refreshFiles() }
        .sheet(isPresented:Binding(get:{ shared != nil },set:{ if !$0 { shared = nil } })) {
            if let url = shared { ActivityShareSheet(items:[url]) }
        }
        .confirmationDialog("Xóa bản sao này khỏi app?",isPresented:Binding(get:{ remove != nil },set:{ if !$0 { remove = nil } }),
                            titleVisibility:.visible,presenting:remove) { item in
            Button("Xóa bản sao",role:.destructive){ store.deleteStoredItem(item) }
        } message: { file in Text(file.name) }
    }
    private var sources: some View {
        VStack(alignment:.leading,spacing:11) {
            DetailLink(symbol:"arrow.counterclockwise",title:"Nạp lại gốc",detail:"Mở nguồn đã ghim hoặc mẫu mặc định") { perform(.original) }
            Divider()
            DetailLink(symbol:"cube",title:"Dùng mẫu có sẵn",detail:"Bộ mẫu UnityFS tích hợp trong app") { perform(.sample) }
            if hasSource {
                Divider()
                DetailLink(symbol:"arrow.left.arrow.right",title:"So sánh với bản xuất",detail:"Kiểm tra từng byte, giữ nguyên phiên đang mở") { perform(.compare) }
                Divider()
                Button("Đặt nguồn đang mở làm gốc") { assign = true }
                    .confirmationDialog("Thay bản gốc đã ghim bằng tệp nguồn đang mở?",isPresented:$assign,titleVisibility:.visible) {
                        Button("Đặt làm gốc"){ perform(.saveOriginal) }
                    }
            }
            if UnityFSEngine.hasCustomOriginalSlot(slot:"avatar") {
                Button("Bỏ ghim và khôi phục mẫu mặc định",role:.destructive) { restore = true }
                    .confirmationDialog("Xóa bản gốc đã ghim trong app?",isPresented:$restore,titleVisibility:.visible) {
                        Button("Bỏ ghim",role:.destructive){ perform(.restoreDefault) }
                    }
            }
        }.font(.subheadline).surface()
    }
    private func copy(_ item:StoredFileItem) -> some View {
        HStack(spacing:10) {
            Button { perform(.stored(item)) } label: {
                HStack {
                    RoundIcon(name:item.name.lowercased().hasSuffix(".glb") ? "cube" : "doc")
                    VStack(alignment:.leading,spacing:4) {
                        Text(item.name).font(.subheadline.weight(.semibold)).lineLimit(2).truncationMode(.middle)
                        Text(ByteCountFormatter.string(fromByteCount:Int64(item.size),countStyle:.file) + " · " + item.modifiedDate.formatted(date:.abbreviated,time:.shortened))
                            .font(.caption2).foregroundColor(Ink.muted)
                    }
                    Spacer(minLength:1)
                }.foregroundColor(.white).multilineTextAlignment(.leading)
            }
            Menu {
                Button("Mở") { perform(.stored(item)) }
                Button("Chia sẻ") { shared = item.url }
                Button("Xóa",role:.destructive) { remove = item }
            } label: { Image(systemName:"ellipsis.circle").frame(width:35,height:38) }
        }.surface(13)
    }
}
 

/// A copy stays accessible after the provider dismisses, including unregistered file extensions.
struct InfinityDocumentPicker: UIViewControllerRepresentable {
    let selected: (URL?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(selected) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let controller = UIDocumentPickerViewController(forOpeningContentTypes:[UTType.item],asCopy:true)
        controller.allowsMultipleSelection = false
        controller.shouldShowFileExtensions = true
        controller.delegate = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller:UIDocumentPickerViewController, context:Context) {}
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private var completion: ((URL?) -> Void)?
        init(_ completion: @escaping (URL?) -> Void) { self.completion = completion }
        private func finish(_ url:URL?) {
            let next = completion
            completion = nil
            next?(url)
        }
        func documentPicker(_ controller:UIDocumentPickerViewController,didPickDocumentsAt urls:[URL]) {
            finish(urls.first)
        }
        func documentPickerWasCancelled(_ controller:UIDocumentPickerViewController) { finish(nil) }
    }
}

struct InfinityInput {
    static func avatarCandidates(_ input: Data) throws -> [InfintyFiles.Entry] {
        let all = try codec(InfintyFiles.Archive(archive:input)).entries ?? []
        return all.filter { item in
            !item.path.hasPrefix("__MACOSX/") && (item.content.starts(with:Data("UnityFS\0".utf8)) || item.content.starts(with:Data("glTF".utf8)))
        }
    }
    private static func codec(_ request:InfintyFiles.Archive) throws -> InfintyFiles.Archive {
        guard let js = JSContext(), let url = Bundle.main.url(forResource:"FormaCore",withExtension:"js") else { throw ToolboxError.unsupported }
        js.evaluateScript(try String(contentsOf:url,encoding:.utf8))
        let input = String(decoding:try JSONEncoder().encode(request),as:UTF8.self)
        guard let api = js.objectForKeyedSubscript("FormaNative"),
              let value = api.invokeMethod("archive",withArguments:[input]), !value.isUndefined,
              let json = value.toString() else { throw ToolboxError.unsupported }
        let output = try JSONDecoder().decode(InfintyFiles.Archive.self,from:Data(json.utf8))
        if let problem = output.failure { throw AvatarVault.Failure(problem) }
        return output
    }

    let bytes:Data
    let name:String
    static func decode(_ data:Data, name:String) throws -> InfinityInput {
        if data.starts(with:Data([0x50,0x4b,0x03,0x04])) {
            guard data.count <= 16 * 1024 * 1024 else {
                throw AssetRead.Failure(problem:"ZIP lớn hơn 16 MiB. Hãy giải nén rồi chọn trực tiếp assetindexer.")
            }
            let candidates = try avatarCandidates(data)
            guard candidates.count == 1, let chosen = candidates.first else {
                throw AssetRead.Failure(problem:candidates.isEmpty ? "ZIP cần chứa assetindexer UMA hoặc GLB từ Infinity." : "ZIP có nhiều mẫu. Hãy giải nén trong Tệp rồi chọn một mẫu.")
            }
            return InfinityInput(bytes:chosen.content,name:(chosen.path as NSString).lastPathComponent)
        }
        guard data.starts(with:Data("UnityFS\0".utf8)) || data.starts(with:Data("glTF".utf8)) else {
            throw AssetRead.Failure(problem:"Định dạng không phù hợp. Chọn assetindexer UMA, GLB xuất từ Infinity hoặc ZIP chứa một mẫu.")
        }
        return InfinityInput(bytes:data,name:name)
    }
}
