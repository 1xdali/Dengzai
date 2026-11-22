import Foundation

final class PluginTests:XCTestCase {
    @MainActor func testIndependentPackageLifecycle() async throws {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent("DengzaiPluginTests-"+UUID().uuidString)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:directory) }
        let quote=ForeignExchangeQuote(rate:7.12,timestamp:Date(),reference:true)
        let reply=try JSONEncoder().encode(ExchangePluginReply(quote:quote))
        let script=Data(("#!/bin/sh\nprintf '%s' '"+String(decoding:reply,as:UTF8.self)+"'\n").utf8)
        let package=PluginPackage(id:"exchange",version:"1.0.0",api:1,executable:script)
        let data=try JSONEncoder().encode(package)
        let file=directory.appendingPathComponent("exchange.dzplugin")
        try data.write(to:file)
        let listing=PluginListing(id:"exchange",name:"测试汇率",summary:"",version:"1.0.0",url:file,sha256:PluginFiles.digest(data))
        let root=directory.appendingPathComponent("installed")
        let manager=PluginManager(root:root,catalog:[listing])
        XCTAssertFalse(manager.installed.contains("exchange"))
        for unsafe in ["../exchange","Exchange","x","a/b",""] {
            let entry=PluginListing(id:unsafe,name:"",summary:"",version:"1.0.0",url:file,sha256:listing.sha256)
            XCTAssertTrue(PluginManager(root:root,catalog:[entry]).catalog.isEmpty)
        }
        XCTAssertEqual(PluginManager(root:root,catalog:[PluginListing(id:"eye-rest",name:"",summary:"",version:"1.0.0",url:file,sha256:listing.sha256)]).catalog.count,1)
        await manager.install(listing)
        XCTAssertTrue(manager.installed.contains("exchange"))
        let worker=try PluginFiles.verifiedWorker(listing:listing,root:root)
        let result=try await ExchangePluginRunner.run(worker)
        XCTAssertEqual(result.quote,quote)
        try Data("tampered".utf8).write(to:worker)
        XCTAssertThrowsError(try PluginFiles.verifiedWorker(listing:listing,root:root))
        await manager.install(listing)
        XCTAssertTrue((try? PluginFiles.verifiedWorker(listing:listing,root:root)) != nil)
        // Uninstall touches only its own package, never another data directory.
        let history=directory.appendingPathComponent("history.json")
        try Data("keep".utf8).write(to:history)
        await manager.uninstall("exchange")
        XCTAssertFalse(manager.installed.contains("exchange"))
        XCTAssertFalse(FileManager.default.fileExists(atPath:worker.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath:history.path))
        let corrupt=Data("invalid".utf8)
        XCTAssertThrowsError(try PluginFiles.validate(corrupt,listing:listing))
        let wrong=PluginListing(id:"exchange",name:"",summary:"",version:"9",url:file,sha256:PluginFiles.digest(data))
        XCTAssertThrowsError(try PluginFiles.validate(data,listing:wrong))
        let missingFile = directory.appendingPathComponent("nonexistent.dzplugin")
        let missingListing = PluginListing(id:"flight",name:"航程",summary:"",version:"1.0.0",url:missingFile,sha256:"0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef")
        let missingMgr = PluginManager(root:root,catalog:[missingListing])
        await missingMgr.install(missingListing)
        XCTAssertFalse(missingMgr.installed.contains("flight"))
        XCTAssertEqual(missingMgr.messages["flight"],"未找到插件安装包。")
    }
    @MainActor func testBundledUpgrade() async throws {
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let bundle=folder.appendingPathComponent("bundled"), root=folder.appendingPathComponent("installed")
        try FileManager.default.createDirectory(at:bundle,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:folder) }
        func fixture(_ id:String,_ version:String) throws -> (Data,PluginListing) {
            let file=bundle.appendingPathComponent("\(id)-\(version).dzplugin")
            let package=PluginPackage(id:id,version:version,api:1,executable:Data("fixture \(id) \(version)".utf8))
            let data=try JSONEncoder().encode(package)
            try data.write(to:file)
            return (data,PluginListing(id:id,name:id,summary:"",version:version,url:file,sha256:PluginFiles.digest(data)))
        }
        var catalog=[PluginListing]()
        for id in ["flight","hissory","missing","corrupt"] {
            let (data,old)=try fixture(id,"1.0.0")
            let (_,next)=try fixture(id,"1.1.0")
            catalog.append(next)
            if id != "missing" { try PluginFiles.writePackage(data,listing:old,root:root) }
            if id == "hissory" { try Data("edited worker".utf8).write(to:root.appendingPathComponent("hissory/worker")) }
            if id == "corrupt" { try Data("untrusted new package".utf8).write(to:next.url) }
        }
        let history=folder.appendingPathComponent("flights.json")
        try Data("keep".utf8).write(to:history)
        let manager=PluginManager(root:root,catalog:catalog,bundledPackages:bundle)
        let deadline=Date().addingTimeInterval(3)
        while !manager.busy.isEmpty && Date()<deadline { try await Task.sleep(nanoseconds:1_000_000) }
        XCTAssertTrue(manager.busy.isEmpty)
        XCTAssertEqual(manager.installed,["flight", "hissory"])
        let worker=try PluginFiles.verifiedWorker(listing:catalog[0],root:root)
        XCTAssertEqual(try String(contentsOf:worker,encoding:.utf8),"fixture flight 1.1.0")
        XCTAssertEqual(try String(contentsOf:root.appendingPathComponent("corrupt/worker"),encoding:.utf8),"fixture corrupt 1.0.0")
        XCTAssertEqual(try String(contentsOf:history,encoding:.utf8),"keep")
        XCTAssertTrue(manager.messages["corrupt"]?.contains("无法载入内置插件") == true)
        let repaired=try PluginFiles.verifiedWorker(listing:catalog[1],root:root)
        XCTAssertEqual(try String(contentsOf:repaired,encoding:.utf8),"fixture hissory 1.1.0")
    }
    @MainActor func testDispatchPreflightFailureDoesNotLockDraft() async throws {
        let id=UUID().uuidString, defaults=UserDefaults(suiteName:id)!
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent(id)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        defer { defaults.removePersistentDomain(forName:id);try? FileManager.default.removeItem(at:directory) }
        let package=PluginPackage(id:"agent-dispatch",version:"0.2.0",api:1,executable:Data("#!/bin/sh\nexit 1\n".utf8))
        let data=try JSONEncoder().encode(package), url=directory.appendingPathComponent("fixture.dzplugin")
        try data.write(to:url)
        let entry=PluginListing(id:package.id,name:"Fixture",summary:"",version:package.version,url:url,sha256:PluginFiles.digest(data))
        let plugins=PluginManager(root:directory.appendingPathComponent("installed"),catalog:[entry])
        await plugins.install(entry)
        let store=AgentDispatchStore(defaults:defaults,plugins:plugins,discoversApps:false)
        var target=AgentDispatchTarget(name:"Missing",bundleID:"local.dengzai.missing.\(id)")
        target.windowTitle="Fixture"
        store.draft="Local draft"
        store.dispatch(target)
        let end=Date().addingTimeInterval(3)
        while store.busy && Date()<end { try await Task.sleep(nanoseconds:1_000_000) }
        XCTAssertFalse(store.busy)
        XCTAssertEqual(store.message,"未找到目标 App，请重新选择。")
        XCTAssertEqual(store.draft,"Local draft")
        XCTAssertEqual(store.pending,nil)
        XCTAssertEqual(AgentDispatchStore(defaults:defaults,plugins:plugins,discoversApps:false).pending,nil)
    }
    @MainActor func testPreferencesNavigationDoesNotMutateWorkingMode() {
        func listing(_ id:String,experimental:Bool=false)->PluginListing {
            .init(id:id,name:id,summary:"",version:"1.0.0",url:URL(fileURLWithPath:"/fixture"),sha256:"",experimental:experimental)
        }
        let navigation=PreferencesNavigation(installed:["agent-dispatch"],
            catalog:[listing("agent-dispatch",experimental:true),listing("water-drop"),listing("answer-book")])
        navigation.select(.creation);navigation.select(.plugins)
        navigation.previous();XCTAssertEqual(navigation.page,.clock)
        navigation.next();XCTAssertEqual(navigation.page,.plugins)
        navigation.next();XCTAssertEqual(navigation.page,.dispatch)
        navigation.next();XCTAssertEqual(navigation.page,.about)
        navigation.previous();navigation.select(.companion)
        // Arrows step through sidebar order; a direct selection leaves no history to replay.
        XCTAssertEqual(navigation.page,.companion)
        XCTAssertTrue(navigation.canGoBack)
        navigation.next();XCTAssertEqual(navigation.page,.clock)
        navigation.next();XCTAssertEqual(navigation.page,.plugins)
        navigation.next();XCTAssertEqual(navigation.page,.dispatch)
        navigation.updateInstalled(["agent-dispatch","answer-book","water-drop"])
        XCTAssertEqual(navigation.page,.dispatch)
        navigation.previous();XCTAssertEqual(navigation.page,.answerBook)
        navigation.previous();XCTAssertEqual(navigation.page,.waterDrop)
        navigation.next();XCTAssertEqual(navigation.page,.answerBook)
        navigation.updateInstalled(["agent-dispatch"])
        XCTAssertEqual(navigation.page,.plugins)
        navigation.select(.answerBook);XCTAssertEqual(navigation.page,.plugins)
        navigation.previous();XCTAssertEqual(navigation.page,.clock)
        let modes=ModeState()
        var chosen: PreferencesPage?
        modes.preferencesHandler = { chosen = $0 }
        modes.openPreferences(.creation)
        XCTAssertEqual(chosen,.creation)
        XCTAssertEqual(modes.mode,.clock)
    }
}
