import Foundation
import Combine
import CryptoKit

struct PluginListing:Codable,Identifiable,Sendable {
    let id:String
    let name:String
    let summary:String
    let version:String
    let url:URL
    let sha256:String
    var replaces:[PluginRevision]? = nil
    var experimental:Bool? = nil
    var isExperimental:Bool { experimental ?? (id == "agent-dispatch") }
}
struct PluginRevision:Codable,Sendable {
    let version:String
    let sha256:String
}
struct PluginPackage:Codable,Sendable {
    let id:String
    let version:String
    let api:Int
    let executable:Data
}
enum PluginFiles {
    static let api=1
    static let limit=20*1024*1024
    static let receiptName="signed-catalog.json"
    static func version(_ value:String)->[Int]? {
        let parts=value.split(separator:".",omittingEmptySubsequences:false)
        guard parts.count==3 else { return nil }
        let numbers=parts.compactMap { part -> Int? in
            guard let number=Int(part),number>=0,String(number)==part else { return nil }
            return number
        }
        return numbers.count==3 ? numbers : nil
    }
    static func newer(_ candidate:String,than installed:String)->Bool {
        guard let candidate=version(candidate),let installed=version(installed) else { return false }
        return installed.lexicographicallyPrecedes(candidate)
    }
    /// Catalog entries come from Plugins/Features/*/plugin.json; the id doubles as an install directory name, so it must stay a plain path component.
    static func isValidID(_ id:String)->Bool {
        id.range(of:"^[a-z][a-z0-9-]{1,31}$",options:.regularExpression) != nil
    }
    static func digest(_ data:Data)->String { SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined() }
    static func validate(_ data:Data,listing:PluginListing)throws->PluginPackage {
        guard data.count <= limit,digest(data)==listing.sha256 else { throw NoteError(message:"插件校验失败，未安装。") }
        let package=try JSONDecoder().decode(PluginPackage.self,from:data)
        guard package.id==listing.id,package.version==listing.version,package.api==api,!package.executable.isEmpty else { throw NoteError(message:"插件与灯仔版本不兼容。") }
        return package
    }
    static func verifiedWorker(listing:PluginListing,root:URL)throws->URL {
        try verifiedWorker(id:listing.id,revision:PluginRevision(version:listing.version,sha256:listing.sha256),root:root)
    }
    private static func verifiedWorker(id:String,revision:PluginRevision,root:URL)throws->URL {
        let listing=PluginListing(id:id,name:"",summary:"",version:revision.version,url:root,sha256:revision.sha256)
        let directory=root.appendingPathComponent(listing.id,isDirectory:true)
        let archive=directory.appendingPathComponent("package.dzplugin")
        let package=try validate(readPackage(archive),listing:listing)
        let worker=directory.appendingPathComponent("worker")
        let attributes=try worker.resourceValues(forKeys:[.isSymbolicLinkKey,.fileSizeKey])
        guard attributes.isSymbolicLink != true,attributes.fileSize==package.executable.count,
              try Data(contentsOf:worker)==package.executable else { throw NoteError(message:"插件文件已改变，请重新安装。") }
        return worker
    }
    static func readPackage(_ file:URL)throws->Data {
        guard (try file.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max)<=limit else { throw NoteError(message:"插件包过大。") }
        return try Data(contentsOf:file)
    }
    static func writePackage(_ data:Data,listing:PluginListing,root:URL,receipt:Data?=nil)throws {
        let package=try validate(data,listing:listing)
        let staging=root.appendingPathComponent("stage-"+UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:staging,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:staging) }
        try data.write(to:staging.appendingPathComponent("package.dzplugin"),options:.atomic)
        let worker=staging.appendingPathComponent("worker")
        try package.executable.write(to:worker,options:.atomic)
        try FileManager.default.setAttributes([.posixPermissions:0o755],ofItemAtPath:worker.path)
        if let receipt { try receipt.write(to:staging.appendingPathComponent(receiptName),options:.atomic) }
        let target=root.appendingPathComponent(listing.id,isDirectory:true)
        if FileManager.default.fileExists(atPath:target.path) { _=try FileManager.default.replaceItemAt(target,withItemAt:staging) }
        else { try FileManager.default.moveItem(at:staging,to:target) }
    }
    static func upgradeInstalled(_ listing:PluginListing,root:URL,bundledPackages:URL?)throws->Bool {
        guard let bundledPackages,let revisions=listing.replaces, !revisions.isEmpty,
              revisions.contains(where:{ (try? verifiedWorker(id:listing.id,revision:$0,root:root)) != nil }) else { return false }
        let file=bundledPackages.appendingPathComponent("\(listing.id)-\(listing.version).dzplugin")
        try writePackage(readPackage(file),listing:listing,root:root)
        return true
    }
}
@MainActor final class PluginManager:ObservableObject {
    static let shared=PluginManager(onlineSource:OnlinePluginCatalog.Source.bundled)
    typealias Download = @Sendable (URL,Int) async throws -> Data
    @Published private(set) var installed=Set<String>()
    @Published private(set) var busy=Set<String>()
    @Published private(set) var scanning=true
    @Published private(set) var refreshing=false
    @Published private(set) var catalogMessage:String?
    @Published private(set) var catalog:[PluginListing]
    @Published var runtime:[String:String]=[:]
    @Published private(set) var messages:[String:String]=[:]
    private var changedDuringScan=Set<String>()
    private var installedListings=[String:PluginListing]()
    private var replacing=Set<String>()
    private var online: (catalog:OnlinePluginCatalog,data:Data)?
    var beforeUninstall:((String) async throws->Void)?
    private let local:[PluginListing]
    private let bundledPackages:URL?
    private let onlineSource:OnlinePluginCatalog.Source?
    private let download:Download
    var onlineEnabled:Bool { onlineSource != nil }
    let root:URL
    nonisolated private static let cacheName = "online-catalog.json"

    init(root:URL?=nil,catalog:[PluginListing]?=nil,bundledPackages:URL?=Bundle.main.resourceURL?.appendingPathComponent("Plugins"),
         onlineSource:OnlinePluginCatalog.Source?=nil,download:@escaping Download={ try await OnlinePluginCatalog.download($0,limit:$1) }) {
        self.root=root ?? FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("DengzaiPlugins",isDirectory:true)
        self.local=(catalog ?? Bundle.main.url(forResource:"PluginCatalog",withExtension:"json").flatMap { try? Data(contentsOf:$0) }.flatMap { try? JSONDecoder().decode([PluginListing].self,from:$0) } ?? [])
            .filter { PluginFiles.isValidID($0.id) && $0.sha256.count==64 }
        self.catalog=local
        self.bundledPackages=bundledPackages;self.onlineSource=onlineSource;self.download=download
        let listings=self.local,directory=self.root
        let reserved=Set(listings.filter { $0.replaces?.isEmpty == false }.map(\.id))
        busy=reserved
        Task { [weak self] in
            let (valid,failures,cached)=await Task.detached(priority:.utility) {
                var valid=[String:PluginListing](), failures=[String:String]()
                var cached:(OnlinePluginCatalog,Data)?
                if let onlineSource {
                    func consider(_ url:URL) -> OnlinePluginCatalog? {
                        guard let data=try? OnlinePluginCatalog.read(url,limit:OnlinePluginCatalog.limit),
                              let signed=try? onlineSource.verify(data) else { return nil }
                        if signed.sequence > (cached?.0.sequence ?? 0) { cached=(signed,data) }
                        return signed
                    }
                    _=consider(directory.appendingPathComponent(Self.cacheName))
                    let ids=(try? FileManager.default.contentsOfDirectory(atPath:directory.path)) ?? []
                    for id in ids where PluginFiles.isValidID(id) {
                        let receipt=directory.appendingPathComponent(id).appendingPathComponent(PluginFiles.receiptName)
                        guard let signed=consider(receipt),let entry=signed.entries.first(where:{$0.listing.id==id}),onlineSource.supports(entry),
                              (try? PluginFiles.verifiedWorker(listing:entry.listing,root:directory)) != nil else { continue }
                        valid[id]=entry.listing
                    }
                }
                for entry in listings where valid[entry.id] == nil {
                    if (try? PluginFiles.verifiedWorker(listing:entry,root:directory)) != nil {
                        valid[entry.id]=entry
                    } else {
                        do { if try PluginFiles.upgradeInstalled(entry,root:directory,bundledPackages:bundledPackages) { valid[entry.id]=entry } }
                        catch { failures[entry.id]="插件更新失败，原安装保留：\(error.localizedDescription)" }
                    }
                }
                return (valid,failures,cached)
            }.value
            guard let self else { return }
            for (id,message) in failures { self.messages[id]=message }
            for (id,entry) in valid where !self.changedDuringScan.contains(id) { self.installedListings[id]=entry }
            self.online=cached
            self.rebuildCatalog()
            self.installed=Set(self.installedListings.keys)
            self.busy.subtract(reserved)
            self.changedDuringScan.removeAll()
            self.scanning=false
        }
    }
    private func rebuildCatalog() {
        var items=local
        if let onlineSource,let online {
            for entry in online.catalog.entries where onlineSource.supports(entry) {
                let listing=entry.listing
                if let index=items.firstIndex(where:{$0.id==listing.id}) {
                    if PluginFiles.newer(listing.version,than:items[index].version) { items[index]=listing }
                } else { items.append(listing) }
            }
        }
        for listing in installedListings.values.sorted(by:{$0.id<$1.id}) where !items.contains(where:{$0.id==listing.id}) { items.append(listing) }
        catalog=items
    }
    func requiresHostUpdate(_ id:String) -> Bool {
        guard let onlineSource,let entry=online?.catalog.entries.first(where:{$0.listing.id==id}),!onlineSource.supports(entry) else { return false }
        let current=installedListings[id]?.version ?? local.first(where:{$0.id==id})?.version
        return current.map { PluginFiles.newer(entry.listing.version,than:$0) } ?? true
    }
    var unavailableOnlinePlugins:[OnlinePluginCatalog.Entry] {
        online?.catalog.entries.filter { entry in requiresHostUpdate(entry.listing.id) && !catalog.contains(where:{$0.id==entry.listing.id}) } ?? []
    }
    func refreshOnlineCatalog() async {
        guard let onlineSource,!scanning,!refreshing else { return }
        refreshing=true;catalogMessage=nil
        defer { refreshing=false }
        do {
            let data=try await download(onlineSource.url,OnlinePluginCatalog.limit)
            let verified=try onlineSource.verify(data)
            if let online {
                guard verified.sequence >= online.catalog.sequence else { throw NoteError(message:"服务器返回了较旧的插件目录。") }
                if verified.sequence == online.catalog.sequence {
                    guard try JSONDecoder().decode(OnlinePluginCatalog.Envelope.self,from:data).payload == JSONDecoder().decode(OnlinePluginCatalog.Envelope.self,from:online.data).payload else {
                        throw NoteError(message:"插件目录序号相同但内容不同。")
                    }
                    catalogMessage="已检查插件更新。"
                    return
                }
            }
            let root=self.root
            try await Task.detached(priority:.utility) {
                try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
                try data.write(to:root.appendingPathComponent(Self.cacheName),options:.atomic)
            }.value
            online=(verified,data)
            rebuildCatalog()
            catalogMessage="已检查插件更新。"
        } catch { catalogMessage="无法刷新插件目录：\(error.localizedDescription)" }
    }
    func installedVersion(_ id:String) -> String? { installedListings[id]?.version }
    func installedListing(_ id:String) -> PluginListing? { replacing.contains(id) ? nil : installedListings[id] }
    func canUpdate(_ listing:PluginListing) -> Bool {
        installedVersion(listing.id).map { PluginFiles.newer(listing.version,than:$0) } ?? false
    }
    func localAlternative(to listing:PluginListing) -> PluginListing? {
        guard let entry=local.first(where:{$0.id==listing.id}),entry.sha256 != listing.sha256,
              entry.url.scheme == "dengzai-bundled" || entry.url.isFileURL else { return nil }
        return entry
    }
    func install(_ requested:PluginListing) async {
        let id=requested.id
        guard !busy.contains(id), !scanning || !onlineEnabled else { return }
        let bundled=local.first(where:{$0.id==id && $0.sha256==requested.sha256 && $0.url==requested.url})
        let entry=online?.catalog.entries.first(where:{$0.listing.id==id && $0.listing.sha256==requested.sha256 && $0.listing.url==requested.url})
        let listing:PluginListing
        let receipt:Data?
        if let bundled { listing=bundled;receipt=nil }
        else if let entry,onlineSource?.supports(entry)==true,let online { listing=entry.listing;receipt=online.data }
        else { return }
        let previous=installedListings[id]
        if let previous,previous.sha256 != listing.sha256,!PluginFiles.newer(listing.version,than:previous.version) { return }
        busy.insert(id);messages[id]=nil
        var quiesced=false
        defer {
            replacing.remove(id);busy.remove(id)
            // A stopped worker is restarted even when replacing the package failed.
            if quiesced { installed=Set(installedListings.keys) }
        }
        do {
            let root=self.root, bundledPackages=self.bundledPackages,download=self.download
            let data=try await Task.detached(priority:.utility) {
                let data:Data
                if receipt == nil,let bundled=bundledPackages?.appendingPathComponent("\(listing.id)-\(listing.version).dzplugin"),
                   FileManager.default.fileExists(atPath:bundled.path) {
                    data=try PluginFiles.readPackage(bundled)
                } else if listing.url.isFileURL && FileManager.default.fileExists(atPath:listing.url.path) {
                    data=try PluginFiles.readPackage(listing.url)
                } else if listing.url.scheme=="https" {
                    data=try await download(listing.url,PluginFiles.limit)
                } else { throw NoteError(message:"未找到插件安装包。") }
                _=try PluginFiles.validate(data,listing:listing)
                return data
            }.value
            if previous != nil {
                replacing.insert(id)
                if id=="exchange" { ExchangePluginRunner.stop() }
                try await beforeUninstall?(id)
                quiesced=true
            }
            try await Task.detached(priority:.utility) { try PluginFiles.writePackage(data,listing:listing,root:root,receipt:receipt) }.value
            if scanning { changedDuringScan.insert(id) }
            installedListings[id]=listing
            rebuildCatalog()
            if !quiesced { installed.insert(id) }
            messages[id]=previous == nil ? "已安装，功能已回到原位置。" : "已更新到 \(listing.version)。"
        } catch { messages[id]=error.localizedDescription }
    }
    func uninstall(_ id:String) async {
        guard installed.contains(id),!busy.contains(id) else { return }
        busy.insert(id);replacing.insert(id)
        var quiesced=false
        defer {
            busy.remove(id);replacing.remove(id)
            if quiesced { installed=Set(installedListings.keys) }
        }
        do {
            if id=="exchange" { ExchangePluginRunner.stop() }
            try await beforeUninstall?(id)
            quiesced=true
            let location=root.appendingPathComponent(id,isDirectory:true)
            try await Task.detached(priority:.utility) { try FileManager.default.removeItem(at:location) }.value
            if scanning { changedDuringScan.insert(id) }
            installedListings[id]=nil;rebuildCatalog();runtime[id]=nil;messages[id]="已卸载，历史缓存保留。"
        } catch { messages[id]=error.localizedDescription }
    }
    func exchangeLocation() throws->(PluginListing,URL) {
        guard let listing=installedListing("exchange") else { throw NoteError(message:"请先安装汇率插件。") }
        return (listing,root)
    }
}
