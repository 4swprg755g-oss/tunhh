import Foundation

/// Only child directories of this app's Documents and Application Support.
struct DeviceSpace {
    let documents: URL
    let support: URL
    static var current: DeviceSpace {
        let fm = FileManager.default
        return DeviceSpace(documents:fm.urls(for:.documentDirectory,in:.userDomainMask)[0],
                           support:fm.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0])
    }
    private var fm: FileManager { .default }
    private func folder(_ parent:URL,_ name:String) throws -> URL {
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/") else { throw ToolboxError.outsideRoot }
        let url = parent.appendingPathComponent(name,isDirectory:true)
        if !fm.fileExists(atPath:url.path) {
            do { try fm.createDirectory(at:url,withIntermediateDirectories:false) }
            catch { if !fm.fileExists(atPath:url.path) { throw error } }
        }
        try ToolboxIO.safe(url,root:parent.standardizedFileURL.path)
        guard try url.resourceValues(forKeys:[.isDirectoryKey]).isDirectory == true else { throw ToolboxError.outsideRoot }
        return url
    }
    func device() throws -> URL { try folder(documents,"Device Storage") }
    func results() throws -> URL { try folder(device(),"AIM") }
    private func vault() throws -> URL {
        if !fm.fileExists(atPath:support.path) { try fm.createDirectory(at:support,withIntermediateDirectories:true) }
        return try folder(support,"InfinityR8")
    }
    struct Item: Identifiable, Codable {
        let id: String
        let name: String
        let date: Date
        let digest: String
        let original: String
        let restored: Bool
        let edits: Int
    }
    private func valid(_ name:String) -> Bool {
        !name.isEmpty && !name.hasPrefix(".") && !name.contains("/") && !name.contains("\\") &&
        name.utf8.count <= 240 && name.rangeOfCharacter(from:.controlCharacters) == nil
    }
    private func checkedRead(_ file:URL, root:URL, max:Int = 32*1024*1024) throws -> Data {
        try ToolboxIO.ensureSafeFile(file,root:root.standardizedFileURL.path)
        let stream = try FileHandle(forReadingFrom:file)
        defer { try? stream.close() }
        guard let bytes = try stream.read(upToCount:max+1), bytes.count <= max, !bytes.isEmpty else { throw ToolboxError.corrupt }
        return bytes
    }
    private func receipt(_ item: Item,at base:URL) -> URL {
        base.appendingPathComponent(item.id + ".json")
    }
    func history() throws -> [Item] {
        let base = try vault()
        let files = try fm.contentsOfDirectory(at:base,includingPropertiesForKeys:nil,options:.skipsHiddenFiles)
        return files.compactMap { file -> Item? in
            guard file.pathExtension == "json", let data = try? checkedRead(file,root:base,max:8192),
                  let item = try? JSONDecoder().decode(Item.self,from:data),
                  item.id + ".json" == file.lastPathComponent, valid(item.name), valid(item.id) else { return nil }
            return item
        }.sorted { $0.date > $1.date }
    }
    private func output(_ item:Item) throws -> URL {
        guard valid(item.id),valid(item.name) else { throw ToolboxError.outsideRoot }
        return try results().appendingPathComponent(item.id,isDirectory:true).appendingPathComponent(item.name)
    }
    func checkedURL(_ item:Item) throws -> URL {
        let url = try output(item)
        let bytes = try checkedRead(url,root:documents)
        guard AvatarVault.hash(bytes) == item.digest else { throw ToolboxError.changed }
        return url
    }
    func read(_ item:Item) throws -> R8Scan.Snapshot {
        let url = try output(item)
        let data = try checkedRead(url,root:documents)
        guard AvatarVault.hash(data) == item.digest else { throw ToolboxError.changed }
        return try R8Scan.Snapshot(data,name:item.name)
    }
    func save(_ model:R8Scan.Snapshot, drafts:[Int:String]) throws -> Item {
        let bytes = try model.export(drafts)
        let count = try model.changes(drafts).count
        return try publish(name:model.name,bytes:bytes,source:model.bytes,edits:count,restored:false)
    }
    func restore(_ item:Item) throws -> Item {
        guard valid(item.id),valid(item.name), !item.restored else { throw ToolboxError.unsupported }
        let base = try vault()
        let url = base.appendingPathComponent(item.id + ".source")
        let bytes = try checkedRead(url,root:base)
        guard AvatarVault.hash(bytes) == item.original else { throw ToolboxError.corrupt }
        _ = try R8Scan.Snapshot(bytes,name:item.name)
        return try publish(name:item.name,bytes:bytes,source:bytes,edits:0,restored:true)
    }
    private func publish(name:String,bytes:Data,source:Data,edits:Int,restored:Bool) throws -> Item {
        let base = try vault()
        let root = try results()
        let date = Date()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier:"en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH-mm-ss"
        let id = (restored ? "Goc " : "R8 ") + formatter.string(from:date) + " " + UUID().uuidString.prefix(8)
        let item = Item(id:String(id),name:valid(name) ? name : "assetindexer",date:date,
                        digest:AvatarVault.hash(bytes),original:AvatarVault.hash(source),restored:restored,edits:edits)
        let backup = base.appendingPathComponent(item.id+".source")
        let dir = root.appendingPathComponent(item.id,isDirectory:true)
        let file = dir.appendingPathComponent(item.name)
        var createdBackup = false, createdDir = false, createdFile = false
        do {
            if !restored {
                try source.write(to:backup,options:.withoutOverwriting)
                createdBackup = true
                guard try checkedRead(backup,root:base) == source else { throw ToolboxError.backupFailure }
            }
            try fm.createDirectory(at:dir,withIntermediateDirectories:false)
            createdDir = true
            try ToolboxIO.safe(dir,root:documents.standardizedFileURL.path)
            try bytes.write(to:file,options:.withoutOverwriting)
            createdFile = true
            guard try checkedRead(file,root:documents) == bytes else { throw ToolboxError.corrupt }
            try JSONEncoder().encode(item).write(to:receipt(item,at:base),options:.withoutOverwriting)
            return item
        } catch {
            if createdFile, (try? ToolboxIO.ensureSafeFile(file,root:documents.path)) != nil { try? fm.removeItem(at:file) }
            if createdDir, (try? ToolboxIO.safe(dir,root:documents.path)) != nil,
               (try? fm.contentsOfDirectory(atPath:dir.path).isEmpty) == true { try? fm.removeItem(at:dir) }
            if createdBackup { try? fm.removeItem(at:backup) }
            throw error
        }
    }
}
