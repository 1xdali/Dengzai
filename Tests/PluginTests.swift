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
    @MainActor func testPreferencesNavigationDoesNotMutateWorkingMode() {
        let navigation=PreferencesNavigation()
        navigation.select(.creation);navigation.select(.plugins)
        navigation.previous();XCTAssertEqual(navigation.page,.dispatch)
        navigation.next();XCTAssertEqual(navigation.page,.plugins)
        navigation.previous();navigation.select(.companion)
        // Arrows step through sidebar order; a direct selection leaves no history to replay.
        XCTAssertEqual(navigation.page,.companion)
        XCTAssertTrue(navigation.canGoBack)
        navigation.next();XCTAssertEqual(navigation.page,.clock)
        let modes=ModeState()
        var chosen: PreferencesPage?
        modes.preferencesHandler = { chosen = $0 }
        modes.openPreferences(.creation)
        XCTAssertEqual(chosen,.creation)
        XCTAssertEqual(modes.mode,.clock)
    }
}
