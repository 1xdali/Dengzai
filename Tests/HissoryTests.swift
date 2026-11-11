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

func testHissoryDockAndFreePanelGeometry() {
    let screen = NSRect(x:1440,y:0,width:1920,height:1080)
    let dock = HissoryDockGeometry.docked(in:screen,centerY:540)
    XCTAssertEqual(dock.minX,screen.minX)
    XCTAssertTrue(dock.width < 80)
    XCTAssertTrue(dock.height > dock.width*2)
    let preferred = NSRect(x:2000,y:300,width:280,height:680)
    let free = HissoryDockGeometry.expanded(in:screen,preferred:preferred)
    XCTAssertEqual(free.minX,preferred.minX)
    XCTAssertEqual(free.minY,preferred.minY)
    XCTAssertNotEqual(free.minX,dock.minX)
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

func testHissoryNotchDockTargets() {
    let screen = NSRect(x:0,y:0,width:1440,height:900)
    let notch = NSRect(x:800,y:865,width:30,height:20)
    XCTAssertTrue(HissoryDockTarget.side(point:NSPoint(x:810,y:880),screen:screen,notch:notch) == .notch)
    XCTAssertTrue(HissoryDockTarget.side(point:NSPoint(x:100,y:100),screen:screen,notch:notch) == .left)
    XCTAssertTrue(HissoryDockTarget.side(point:NSPoint(x:1300,y:100),screen:screen,notch:notch) == .right)
    let edge = HissoryDockTarget.edgeFrame(screen:screen,visible:screen,side:.right,y:20)
    XCTAssertEqual(edge.maxX,screen.maxX)
    XCTAssertTrue(edge.minY < screen.midY)
    XCTAssertTrue(edge.minY >= screen.minY)
    for x in [1.0,500,1439] {
        XCTAssertTrue(HissoryDockTarget.side(point:NSPoint(x:x,y:890),screen:screen,notch:notch) == .notch)
    }
    XCTAssertTrue(HissoryDockTarget.side(point:NSPoint(x:1300,y:850),screen:screen,notch:notch) == .right)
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
