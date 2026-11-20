import Foundation
import AppKit

func testHissoryDominantColors() {
    let red:[UInt8] = [255,0,0,255], blue:[UInt8] = [0,0,255,255]
    let majority = Array(repeating:red,count:75).flatMap { $0 } + Array(repeating:blue,count:25).flatMap { $0 }
    XCTAssertEqual(HissoryDominantColor.rgb(pixels:majority),0xFF0000)
    let neutral = Array(repeating:[UInt8](arrayLiteral:238,238,238,255),count:80).flatMap { $0 } + Array(repeating:red,count:20).flatMap { $0 }
    XCTAssertEqual(HissoryDominantColor.rgb(pixels:neutral),0xEEEEEE)
    XCTAssertEqual(HissoryDominantColor.rgb(pixels:Array(repeating:UInt8(0),count:100*4)+red),0xFF0000)
    XCTAssertTrue(HissoryDominantColor.rgb(pixels:[]) == nil)
    let image = NSImage(size:NSSize(width:48,height:48),flipped:false) { _ in
        NSColor.red.setFill(); NSRect(x:0,y:0,width:48,height:48).fill()
        NSColor.blue.setFill(); NSRect(x:0,y:0,width:12,height:48).fill()
        return true
    }
    let pixels = HissoryDominantColor.pixels(image:image)!
    XCTAssertEqual(HissoryDominantColor.rgb(pixels:pixels),0xFF0000)
}

func testHissoryAttributionAndPauses() {
    let start = Date(timeIntervalSince1970:1800000000)
    var ledger = HissoryLedger()
    func at(_ n:Double) -> Date { start.addingTimeInterval(n) }
    ledger.sample(at:at(0),app:"A",bundle:"a",available:true,idleSeconds:0)
    ledger.sample(at:at(2),app:"B",bundle:"b",available:true,idleSeconds:0)
    ledger.sample(at:at(4),app:"B",bundle:"b",available:true,idleSeconds:0)
    ledger.sample(at:at(6),app:"B",bundle:"b",available:false,idleSeconds:0)
    XCTAssertEqual(ledger.sessions[0].bundle,"a")
    XCTAssertEqual(ledger.sessions[0].duration,2)
    XCTAssertEqual(ledger.sessions[1].duration,4)
    ledger.sample(at:at(100),app:"B",bundle:"b",available:true,idleSeconds:0)
    ledger.sample(at:at(102),app:"B",bundle:"b",available:true,idleSeconds:0)
    XCTAssertEqual(ledger.sessions.count,3)
    XCTAssertEqual(ledger.sessions.last?.duration,2)
    ledger.sample(at:at(105),app:"B",bundle:"b",available:true,idleSeconds:125)
    XCTAssertEqual(ledger.sessions.last?.duration,2)
    ledger.sample(at:at(110),app:"B",bundle:"b",available:true,idleSeconds:0)
    ledger.sample(at:at(112),app:"B",bundle:"b",available:true,idleSeconds:0)
    XCTAssertEqual(ledger.sessions.count,4)
    ledger.sample(at:at(1000),app:"B",bundle:"b",available:true,idleSeconds:0)
    XCTAssertEqual(ledger.sessions.reduce(0) { $0+$1.duration },10)
    var calendar = Calendar(identifier:.gregorian); calendar.timeZone = TimeZone(secondsFromGMT:0)!
    let midnight = Date(timeIntervalSince1970:1800057600) // derive a real day boundary below
    let boundary = calendar.startOfDay(for:midnight)
    var crossing = HissoryLedger()
    crossing.sample(at:boundary.addingTimeInterval(-1),app:"A",bundle:"a",available:true,idleSeconds:0,calendar:calendar)
    crossing.sample(at:boundary.addingTimeInterval(1),app:"A",bundle:"a",available:true,idleSeconds:0,calendar:calendar)
    XCTAssertEqual(crossing.sessions.count,2)
    XCTAssertEqual(crossing.sessions[0].duration,1)
    XCTAssertEqual(crossing.sessions[1].duration,1)
}

@MainActor func testHissoryMigration() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
    defer { try? FileManager.default.removeItem(at:folder) }
    let legacy = folder.appendingPathComponent("legacy.json"), destination = folder.appendingPathComponent("new")
    let session = HissorySession(app:"Safari",bundle:"com.apple.Safari",start:Date(timeIntervalSince1970:100),end:Date(timeIntervalSince1970:160))
    try JSONEncoder().encode([session]).write(to:legacy)
    let imported = HissoryTracker(directory:destination,legacyFile:legacy)
    imported.finishHistoryLoad()
    XCTAssertEqual(imported.sessions.first?.id,session.id)
    XCTAssertEqual(imported.sessions.first?.duration,60)
    XCTAssertEqual(imported.sessions.count,1)
    try JSONEncoder().encode([HissorySession]()).write(to:legacy)
    let restored = HissoryTracker(directory:destination,legacyFile:legacy)
    restored.finishHistoryLoad()
    XCTAssertEqual(restored.sessions.first?.id,session.id)
}

func testHissoryFreePanelGeometry() {
    let screen = NSRect(x:1440,y:0,width:1920,height:1080)
    let preferred = NSRect(x:2000,y:300,width:280,height:680)
    let free = HissoryDockGeometry.expanded(in:screen,preferred:preferred)
    XCTAssertEqual(free.minX,preferred.minX)
    XCTAssertEqual(free.minY,preferred.minY)
    // Off-screen preferences are pulled back inside the visible area.
    let clamped = HissoryDockGeometry.expanded(in:screen,preferred:NSRect(x:-500,y:5000,width:1,height:1))
    XCTAssertTrue(screen.contains(clamped))
}

func testHissorySnakeLoopGeometry() {
    let notch = HissorySnakeTrack.widePoints(size:CGSize(width:16,height:16))
    XCTAssertEqual(notch.first,notch.last)
    let routes = (0..<12).map { HissorySnakeTrack.widePoints(size:CGSize(width:16,height:16),round:$0) }
    XCTAssertTrue(routes.contains { $0 != notch })
    for route in routes {
        XCTAssertEqual(route.first,notch.first)
        XCTAssertEqual(route.last,notch.first)
        for (a,b) in zip(route,route.dropFirst()) {
            XCTAssertTrue(a.x == b.x || a.y == b.y)
        }
        XCTAssertTrue(route.allSatisfy { $0.x >= 2 && $0.x <= 14 && $0.y >= 2 && $0.y <= 14 })
    }
    XCTAssertGreaterThan(notch.map(\.x).max()! - notch.map(\.x).min()!,11)
    XCTAssertGreaterThan(notch.map(\.y).max()! - notch.map(\.y).min()!,11)
    let size = CGSize(width:28,height:68)
    let points = HissorySnakeTrack.points(size:size)
    XCTAssertEqual(points.first,points.last)
    XCTAssertEqual(HissorySnakeTrack.point(at:0,points:points),HissorySnakeTrack.point(at:1,points:points))
    XCTAssertNotEqual(HissorySnakeTrack.point(at:0.2,points:points),HissorySnakeTrack.point(at:0.4,points:points))
    for i in 0...100 {
        let point = HissorySnakeTrack.point(at:Double(i)/100,points:points)
        XCTAssertTrue(point.x >= 0 && point.x <= size.width && point.y >= 0 && point.y <= size.height)
    }
}

func testDailyHissoryPaths() {
    let day = Date(timeIntervalSince1970:1800000000)
    let size = CGSize(width:240,height:300)
    let a = hissorySnakePoints(size:size,day:day)
    let again = hissorySnakePoints(size:size,day:day)
    let next = hissorySnakePoints(size:size,day:day.addingTimeInterval(86400))
    XCTAssertEqual(a,again)
    XCTAssertEqual(a,next)
    XCTAssertEqual(a.count,80)
    XCTAssertEqual(Set(a.map { "\($0.x),\($0.y)" }).count,80)
    for (p,q) in zip(a,a.dropFirst()) {
        XCTAssertTrue((abs(p.x-q.x)<0.001) != (abs(p.y-q.y)<0.001))
    }
    XCTAssertTrue(hissoryNearestFraction(a[0],points:a)<0.001)
    XCTAssertTrue(hissoryNearestFraction(a.last!,points:a)>0.999)
}

func testHissorySquareBoard() {
 let size = CGSize(width:200,height:170)
 let points = hissoryBoardPoints(size:size,day:Date(timeIntervalSince1970:1800000000))
 XCTAssertEqual(points.count,80)
 let pitch = min(size.width/8,size.height/10)
 for point in points { XCTAssertTrue(point.x >= 0 && point.y >= 0 && point.x <= size.width && point.y <= size.height) }
 for (a,b) in zip(points,points.dropFirst()) {
  XCTAssertTrue(abs(hypot(a.x-b.x,a.y-b.y)-pitch)<0.001)
 }
}

func testInstalledHissoryPalette() {
 let colors = HissoryInstalledAppPalette.colors
 XCTAssertGreaterThan(colors.count,100)
 XCTAssertEqual(Set(colors.values).count,colors.count)
 XCTAssertEqual(HissoryBrightColors.rgb("com.apple.Safari"),colors["com.apple.Safari"]!)
 XCTAssertNotEqual(HissoryBrightColors.rgb("com.apple.Safari"),HissoryBrightColors.rgb("com.t3tools.t3code"))
 for rgb in colors.values {
  XCTAssertGreaterThan(max((rgb>>16)&255,(rgb>>8)&255,rgb&255),130)
 }
}

@MainActor func testHissoryNeutralSecondaryColors() {
 let white:[UInt8] = [245,245,245,255],red:[UInt8] = [200,40,40,255]
 let ranked = HissoryDominantColor.ranked(pixels:Array(repeating:white,count:75).flatMap{$0}+Array(repeating:red,count:25).flatMap{$0})
 XCTAssertEqual(ranked.first,0xF5F5F5)
 XCTAssertEqual(ranked.dropFirst().first,0xC82828)
 XCTAssertEqual(HissoryDominantColor.neutral(0xF5F5F5),1)
 XCTAssertEqual(HissoryDominantColor.neutral(0x111111),-1)
 let points = hissorySnakePoints(size:CGSize(width:200,height:240))
 XCTAssertEqual(points.first,CGPoint(x:8,y:8))
 XCTAssertTrue(points[1].x > points[0].x)
 XCTAssertEqual(points[7].x,points[8].x)
 XCTAssertTrue(points[8].y > points[7].y)
}

@MainActor func testHissoryExplicitAppColors() {
 XCTAssertEqual(HissoryAppColors.override(bundle:"notion.id"),0xFFFFFF)
 XCTAssertEqual(HissoryAppColors.override(bundle:"com.apple.Safari"),0x3287D9)
 XCTAssertEqual(HissoryAppColors.override(bundle:"com.tencent.xinWeChat"),0x30B854)
 XCTAssertEqual(HissoryAppColors.override(bundle:"com.t3tools.t3code"),0x8C8C8C)
 XCTAssertEqual(HissoryAppColors.override(bundle:"",name:"未知应用"),0x000000)
}

func testHissorySinglePellet() {
 let distant = HissorySnakeTrack.pellet(after:0,round:1,farther:true)!
 XCTAssertGreaterThan(distant,0.4)
 let distantNext = HissorySnakeTrack.pellet(after:distant,round:1,farther:true)!
 XCTAssertGreaterThan(distantNext-distant,0.35)
 let first = HissorySnakeTrack.pellet(after:0,round:1)!
 XCTAssertEqual(first,HissorySnakeTrack.pellet(after:0.05,round:1))
 let next = HissorySnakeTrack.pellet(after:first,round:1)!
 XCTAssertGreaterThan(next,first)
 XCTAssertNotEqual(first,HissorySnakeTrack.pellet(after:0,round:2)!)
 XCTAssertTrue(HissorySnakeTrack.pellet(after:0.99,round:1) == nil)
}

@MainActor func testHissoryLiveForeground() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at:folder) }
    let tracker = HissoryTracker(directory:folder,legacyFile:folder.appendingPathComponent("absent"))
    tracker.finishHistoryLoad()
    let now = Date()
    tracker.recordForeground(at:now,app:"A",bundle:"a",idleSeconds:0)
    XCTAssertEqual(tracker.currentSession?.bundle,"a")
    XCTAssertTrue(tracker.previousSession == nil)
    tracker.recordForeground(at:now.addingTimeInterval(2),app:"B",bundle:"b",idleSeconds:0)
    XCTAssertEqual(tracker.currentSession?.bundle,"b")
    XCTAssertEqual(tracker.previousSession?.bundle,"a")
    tracker.recordForeground(at:now.addingTimeInterval(4),app:"B",bundle:"b",idleSeconds:0)
    XCTAssertEqual(tracker.currentSession?.duration,2)
    tracker.recordForeground(at:now.addingTimeInterval(6),app:"B",bundle:"b",idleSeconds:121)
    XCTAssertTrue(tracker.currentSession == nil)
    tracker.stop()
}

func testNotchSnakeSpriteBudget() throws {
    let size = CGSize(width:16,height:16)
    let first = try XCTUnwrap(HissoryNotchAnimationView.frame(size:size,density:2,color:.white,phase:0.1,lap:42))
    let next = try XCTUnwrap(HissoryNotchAnimationView.frame(size:size,density:2,color:.white,phase:0.6,lap:42))
    XCTAssertEqual(first.width,32)
    XCTAssertEqual(first.height,32)
    XCTAssertTrue(first.bytesPerRow*first.height*96 <= 512*1024)
    let a = try XCTUnwrap(first.dataProvider?.data) as Data
    let b = try XCTUnwrap(next.dataProvider?.data) as Data
    XCTAssertNotEqual(a,b)
    XCTAssertTrue(a.contains { $0 != 0 })
    let side = try XCTUnwrap(HissoryNotchAnimationView.frame(size:CGSize(width:28,height:56),density:2,color:.black,phase:0.4,lap:42,scale:1,wideLoop:false,accent:.white))
    XCTAssertEqual(side.width,56)
    XCTAssertEqual(side.height,112)
    XCTAssertTrue(side.bytesPerRow*side.height*96 <= 3*1024*1024)
}

func testHissoryDominantCellOwnership() {
 let base = Date(timeIntervalSince1970:1800000000)
 func session(_ bundle:String,_ from:Double,_ to:Double) -> HissorySession {
  HissorySession(app:bundle,bundle:bundle,start:base.addingTimeInterval(from),end:base.addingTimeInterval(to))
 }
 // Midpoint belongs to B, but repeated A segments win by cumulative duration.
 let repeated = hissoryDominantCellOwners(sessions:[session("a",0,3),session("b",3,7),session("a",7,10)],capacity:10,boardCount:1)
 XCTAssertEqual(repeated[0]?.session.bundle,"a")
 XCTAssertEqual(repeated[0]?.duration,6)
 XCTAssertEqual(repeated[0]?.start,base)
 XCTAssertEqual(repeated[0]?.end,base.addingTimeInterval(10))
 // Boundary clipping, stable ties, and a partial final cell with wall-clock gaps.
 let clipped = hissoryDominantCellOwners(sessions:[session("a",0,6),session("b",6,15),session("a",100,104)],capacity:30,boardCount:3)
 XCTAssertEqual(clipped.count,2)
 XCTAssertEqual(clipped[0]?.session.bundle,"a")
 XCTAssertEqual(clipped[0]?.duration,6)
 XCTAssertEqual(clipped[1]?.session.bundle,"b")
 XCTAssertEqual(clipped[1]?.duration,5)
 XCTAssertEqual(clipped[1]?.start,base.addingTimeInterval(10))
 XCTAssertEqual(clipped[1]?.end,base.addingTimeInterval(104))
 let tie = hissoryDominantCellOwners(sessions:[session("b",0,5),session("a",5,10)],capacity:10,boardCount:1)
 XCTAssertEqual(tie[0]?.session.bundle,"b")
 let partial = hissoryDominantCellOwners(sessions:[session("a",0,10),session("b",10,12)],capacity:30,boardCount:3)
 XCTAssertEqual(partial.count,2)
 XCTAssertEqual(partial[1]?.session.bundle,"b")
 XCTAssertEqual(partial[1]?.duration,2)
 XCTAssertTrue(hissoryDominantCellOwners(sessions:[],capacity:10,boardCount:80).isEmpty)
 XCTAssertTrue(hissoryDominantCellOwners(sessions:[session("a",0,0)],capacity:10,boardCount:80).isEmpty)
 XCTAssertTrue(hissoryDominantCellOwners(sessions:[session("a",0,1)],capacity:0,boardCount:80).isEmpty)
 XCTAssertTrue(hissoryDominantCellOwners(sessions:[session("a",0,1)],capacity:10,boardCount:0).isEmpty)
}

func testHissoryBundleFilter() {
 let base = Date(timeIntervalSince1970:1800000000)
 func session(_ name:String,_ bundle:String,_ from:Double,_ to:Double) -> HissorySession {
  HissorySession(app:name,bundle:bundle,start:base.addingTimeInterval(from),end:base.addingTimeInterval(to))
 }
 let records = [session("Shared","a",0,3),session("Shared","b",3,7),session("Renamed","a",20,25),session("Zero","zero",25,25)]
 let all = HissoryDayFilter(sessions:records,bundle:nil)
 XCTAssertEqual(all.apps.map(\.bundle),["a","b"])
 XCTAssertEqual(all.apps.map(\.duration),[8,4])
 XCTAssertEqual(all.apps.first?.name,"Renamed")
 XCTAssertEqual(all.total,12)
 let selected = HissoryDayFilter(sessions:records,bundle:"a")
 XCTAssertEqual(selected.visible.map(\.bundle),["a","a"])
 XCTAssertEqual(selected.total,8)
 XCTAssertFalse(selected.isSelectionEmpty)
 let sameNames = HissoryDayFilter(sessions:[session("Shared","a",0,3),session("Shared","b",3,7)],bundle:nil)
 XCTAssertEqual(sameNames.apps.map(\.bundle),["b","a"])
 let nextDay = HissoryDayFilter(sessions:[session("Shared","b",86400,86410)],bundle:"a")
 XCTAssertEqual(nextDay.bundle,"a")
 XCTAssertEqual(nextDay.total,0)
 XCTAssertTrue(nextDay.visible.isEmpty)
 XCTAssertTrue(nextDay.isSelectionEmpty)
 XCTAssertFalse(nextDay.isDayEmpty)
 let emptyDay = HissoryDayFilter(sessions:[],bundle:"a")
 XCTAssertEqual(emptyDay.total,0)
 XCTAssertTrue(emptyDay.isDayEmpty)
 XCTAssertFalse(emptyDay.isSelectionEmpty)
 XCTAssertEqual(HissoryDayFilter(sessions:records,bundle:nil).total,12)
}

@MainActor func testHissoryBoardCache() {
    let start = Date(timeIntervalSince1970: 0)
    let first = HissorySession(app: "A", bundle: "test.a", start: start, end: start.addingTimeInterval(180))
    let second = HissorySession(app: "B", bundle: "test.b", start: first.end, end: first.end.addingTimeInterval(240))
    let cache = HissoryBoardCache()
    var records = [first, second]
    let initial = cache.projection(sessions: records, count: 80, bundle: nil)
    XCTAssertEqual(initial.owners.compactMap { $0?.session.bundle }, ["test.a", "test.b"])
    let filtered = cache.projection(sessions: records, count: 80, bundle: "test.b")
    XCTAssertEqual(filtered.owners, initial.owners)
    XCTAssertEqual(filtered.matches.compactMap { $0?.duration }, [180, 60])
    records[1].end = records[1].end.addingTimeInterval(400)
    XCTAssertEqual(cache.projection(sessions: records, count: 80, bundle: "test.b").matches.compactMap { $0?.duration }, [180, 360, 100])
    XCTAssertEqual(cache.projection(sessions: records, count: 40, bundle: nil).owners.count, 2)
    XCTAssertTrue(cache.projection(sessions: [], count: 40, bundle: nil).owners.isEmpty)
}

func testHissoryMinorityAppCells() {
 let base = Date(timeIntervalSince1970:1800000000)
 func session(_ bundle:String,_ from:Double,_ to:Double) -> HissorySession {
  HissorySession(app:bundle,bundle:bundle,start:base.addingTimeInterval(from),end:base.addingTimeInterval(to))
 }
 // Active time, not wall time: B occupies the end of cell 0 and start of cell 1.
 let records = [session("a",0,9),session("b",100,102),session("a",102,109),session("b",200,201),session("a",201,212)]
 let original = hissoryDominantCellOwners(sessions:records,capacity:40,boardCount:4)
 let selected = hissoryDominantCellOwners(sessions:records,capacity:40,boardCount:4,bundle:"b")
 XCTAssertEqual(original.count,3)
 XCTAssertEqual(selected.count,original.count)
 XCTAssertEqual(original.compactMap { $0?.session.bundle },["a","a","a"])
 XCTAssertEqual(selected[0]?.session.bundle,"b")
 XCTAssertEqual(selected[0]?.duration,1)
 XCTAssertEqual(selected[0]?.start,base.addingTimeInterval(100))
 XCTAssertEqual(selected[0]?.end,base.addingTimeInterval(101))
 XCTAssertEqual(selected[1]?.duration,2)
 XCTAssertEqual(selected[1]?.start,base.addingTimeInterval(101))
 XCTAssertEqual(selected[1]?.end,base.addingTimeInterval(201))
 XCTAssertTrue(selected[2] == nil)
 XCTAssertEqual(selected.compactMap { $0?.duration }.reduce(0,+),3)
 let absent = hissoryDominantCellOwners(sessions:records,capacity:40,boardCount:4,bundle:"missing")
 XCTAssertEqual(absent.count,original.count)
 XCTAssertTrue(absent.allSatisfy { $0 == nil })
 // Filtering must not replace the original owners used for dim background icons.
 XCTAssertEqual(hissoryDominantCellOwners(sessions:records,capacity:40,boardCount:4).compactMap { $0?.session.id },original.compactMap { $0?.session.id })
}

@MainActor func testHissoryRecentAcrossMidnight() throws {
 let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
 defer { try? FileManager.default.removeItem(at:root) }
 let tracker=HissoryTracker(directory:root,legacyFile:root.appendingPathComponent("missing.json"))
 let midnight=Calendar.current.startOfDay(for:Date())
 func record(_ offset:Double,_ bundle:String) {
  tracker.recordForeground(at:midnight.addingTimeInterval(offset),app:bundle,bundle:bundle,idleSeconds:0)
 }
 record(-4,"before");record(-2,"before")
 tracker.finishHistoryLoad()
 let original=try XCTUnwrap(tracker.sessions.last)
 record(2,"after");record(4,"after");record(6,"after")
 let before=tracker.recentSessions(on:midnight.addingTimeInterval(-1),limit:2)
 let after=tracker.recentSessions(on:midnight,limit:2)
 XCTAssertEqual(before.map(\.id),[original.id])
 XCTAssertEqual(before.map(\.duration),[4])
 XCTAssertEqual(after.map(\.bundle),["before","after"])
 XCTAssertEqual(after.map(\.duration),[2,4])
 XCTAssertEqual(tracker.previousSession?.id,after.first?.id)
 XCTAssertEqual(tracker.currentSession?.id,after.last?.id)
 XCTAssertEqual(tracker.sessions,before+after)
 tracker.stop()
 let restored=HissoryTracker(directory:root,legacyFile:root.appendingPathComponent("missing.json"))
 restored.finishHistoryLoad()
 XCTAssertEqual(restored.sessions,before+after)
}

@MainActor func testHissorySystemAssistants() throws {
 let base = Date()
 for bundle in HissoryAppPolicy.excludedBundles {
  XCTAssertTrue(HissoryAppPolicy.excludes(bundle:bundle))
 }
 let path = "/System/Library/Frameworks/LocalAuthentication.framework/Support/coreautha.bundle/Contents/MacOS/coreautha"
 XCTAssertTrue(HissoryAppPolicy.excludes(bundle:nil,executablePath:path))
 XCTAssertTrue(!HissoryAppPolicy.excludes(bundle:"org.example.coreautha",executablePath:"/Applications/coreautha.app/Contents/MacOS/coreautha"))
 for bundle in ["com.apple.finder","com.apple.Safari","com.apple.systempreferences","org.example.SecurityAgentHelper","SecurityAgentHelper","coreautha"] {
  XCTAssertTrue(!HissoryAppPolicy.excludes(bundle:bundle))
 }
 let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
 try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
 defer { try? FileManager.default.removeItem(at:folder) }
 let noise = HissoryAppPolicy.excludedBundles.sorted().map { HissorySession(app:"System helper",bundle:$0,start:base.addingTimeInterval(-86400),end:base.addingTimeInterval(-86390)) }
 let valid = HissorySession(app:"Finder",bundle:"com.apple.finder",start:base,end:base.addingTimeInterval(5))
 let legacy = folder.appendingPathComponent("synthetic.json")
 let original = try JSONEncoder().encode(noise+[valid])
 try original.write(to:legacy)
 let destination = folder.appendingPathComponent("history")
 let tracker = HissoryTracker(directory:destination,legacyFile:legacy,legacyApplicationURL: {
  $0 == "com.apple.finder" ? URL(fileURLWithPath:"/Applications/Example.app") : nil
 })
 tracker.finishHistoryLoad()
 XCTAssertEqual(tracker.sessions.map(\.id),[valid.id])
 XCTAssertTrue(tracker.sessions(on:noise[0].start).isEmpty)
 XCTAssertEqual(tracker.visible.map(\.id),[valid.id])
 XCTAssertEqual(tracker.total,5)
 XCTAssertEqual(tracker.totals.count,1)
 let filter = HissoryDayFilter(sessions:noise+[valid],bundle:nil)
 XCTAssertEqual(filter.apps.map(\.bundle),["com.apple.finder"])
 XCTAssertEqual(filter.total,5)
 XCTAssertTrue(HissoryDayFilter(sessions:noise,bundle:nil).isDayEmpty)
 XCTAssertEqual(try Data(contentsOf:legacy),original)
 // dayFile expects the local midnight used by the storage index.
 let raw = try Data(contentsOf:HissoryTracker.dayFile(Calendar.current.startOfDay(for:noise[0].start),in:destination))
 XCTAssertEqual(try JSONDecoder().decode([HissorySession].self,from:raw).count,noise.count)
 var ledger = HissoryLedger()
 func sample(_ offset:Double,_ bundle:String,_ path:String? = nil) {
  ledger.sample(at:base.addingTimeInterval(offset),app:bundle,bundle:bundle,available:true,idleSeconds:0,executablePath:path)
 }
 sample(0,"com.apple.finder"); sample(2,"com.apple.finder")
 sample(4,"com.apple.SecurityAgent"); sample(6,"com.apple.SecurityAgent")
 sample(8,"com.apple.finder"); sample(10,"com.apple.finder")
 sample(12,"unknown",path); sample(14,"unknown",path)
 sample(16,"com.apple.finder"); sample(18,"com.apple.finder")
 XCTAssertEqual(ledger.sessions.map(\.duration),[4,4,2])
 XCTAssertTrue(ledger.sessions.allSatisfy { $0.bundle == "com.apple.finder" })
 tracker.recordForeground(at:base.addingTimeInterval(20),app:"Finder",bundle:"com.apple.finder",idleSeconds:0)
 tracker.recordForeground(at:base.addingTimeInterval(22),app:"coreautha",bundle:nil,idleSeconds:0,executablePath:path)
 XCTAssertTrue(tracker.idle)
 XCTAssertTrue(tracker.currentSession == nil)
 XCTAssertTrue(tracker.currentBundle == nil)
 tracker.recordForeground(at:base.addingTimeInterval(28),app:"Finder",bundle:"com.apple.finder",idleSeconds:0)
 XCTAssertEqual(tracker.currentSession?.start,base.addingTimeInterval(28))
 XCTAssertEqual(tracker.currentSession?.duration,0)
}

@MainActor func testHissoryInstalledApplications() throws {
 func url(_ path:String) -> URL { URL(fileURLWithPath:path) }
 let app = url("/Applications/Utilities/Example.app")
 XCTAssertTrue(HissoryAppPolicy.isInstalledApp(app,executableURL:app.appendingPathComponent("Contents/MacOS/Example")))
 XCTAssertTrue(HissoryAppPolicy.isInstalledApp(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Example.app")))
 XCTAssertTrue(HissoryAppPolicy.isInstalledApp(url("/System/Applications/Example.app")))
 for path in ["/Applications Backup/Example.app", "/tmp/Example.app", "/Applications/book-metrics", "/Applications/Example.app/Contents/Helpers/Helper.app", "/Applications/../tmp/Example.app", "/System/Library/CoreServices/Finder.app"] {
  XCTAssertFalse(HissoryAppPolicy.isInstalledApp(url(path)))
 }
 XCTAssertFalse(HissoryAppPolicy.isInstalledApp(app,executableURL:url("/tmp/another-binary")))
 XCTAssertFalse(HissoryAppPolicy.isInstalledApp(nil))

 let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
 try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
 defer { try? FileManager.default.removeItem(at:directory) }
 let base=Date()
 let legacy=directory.appendingPathComponent("legacy.json")
 let records=[
  HissorySession(app:"Chrome",bundle:"installed",start:base.addingTimeInterval(-20),end:base.addingTimeInterval(-15)),
  HissorySession(app:"Probe",bundle:"probe",start:base.addingTimeInterval(-15),end:base.addingTimeInterval(-12)),
  HissorySession(app:"Former App",bundle:"formerly-installed",start:base.addingTimeInterval(-12),end:base.addingTimeInterval(-10),recordedInApplications:true)
 ]
 try JSONEncoder().encode(records).write(to:legacy)
 let root=directory.appendingPathComponent("tracker")
 let tracker=HissoryTracker(directory:root,legacyFile:legacy,legacyApplicationURL: { id in
  id == "installed" ? URL(fileURLWithPath:"/Applications/Utilities/Example.app") : nil
 })
 tracker.finishHistoryLoad()
 XCTAssertEqual(tracker.visible.map(\.bundle),["installed","formerly-installed"])
 XCTAssertEqual(tracker.recentSessions(on:base,limit:2).map(\.bundle),["installed","formerly-installed"])
 XCTAssertEqual(tracker.total,7)
 func record(_ offset:Double,_ app:String,_ installed:Bool) {
  tracker.recordForeground(at:base.addingTimeInterval(offset),app:app,bundle:app,idleSeconds:0,installedApp:installed)
 }
 record(0,"installed",true); record(2,"probe",false)
 XCTAssertTrue(tracker.currentSession == nil)
 record(4,"probe",false); record(6,"installed",true); record(8,"installed",true)
 XCTAssertEqual(tracker.visible.suffix(2).map(\.duration),[2,2])
 XCTAssertEqual(tracker.total,11)
 tracker.stop()
 let day=HissoryTracker.dayFile(Calendar.current.startOfDay(for:base),in:root)
 XCTAssertTrue(try JSONDecoder().decode([HissorySession].self,from:Data(contentsOf:day)).contains(records[1]))
}
