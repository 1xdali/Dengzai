import AppKit

// No tracker, preferences or real history. Compile with Sources/**/*.swift -D UNIT_TEST.
// Outputs only to .build/snake-motion; pass --live for a synthetic native loop.
// swiftc -parse-as-library -D UNIT_TEST -target arm64-apple-macos13.0 -module-cache-path .build/clang Sources/**/*.swift tools/probes/SnakeMotionProbe.swift -o .build/snake-motion-probe
// .build/snake-motion-probe --live
@main struct SnakeMotionProbe {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let output = URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent(".build/snake-motion")
        try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
        let sizes = [CGSize(width:16,height:56),CGSize(width:26,height:46),CGSize(width:16,height:16)]
        let times = [0.0,0.25,0.55,0.95,1.4,1.6,1.8]
        for (mood,returning) in [(SnakeMood.sleeping,false),(.peeking,false),(.sleeping,true),(.peeking,true)] {
            let sheet = NSImage(size:NSSize(width:1120,height:600))
            sheet.lockFocus()
            NSColor(calibratedWhite:0.13,alpha:1).setFill(); NSRect(x:0,y:0,width:1120,height:600).fill()
            for (row,size) in sizes.enumerated() {
                let m = SnakeMotion(size:size,scale:row == 2 ? 0.65 : 1,wide:row == 2)
                let start = m.roam(2.37)
                let stoppedDistance = 2.37+0.55/16
                let terminal = m.enter(mood,from:start,distance:2.37,traveling:true,time:1.8)
                let samples = returning ? [0.0,0.35,0.8,1.15,1.5,1.85,2.2] : times
                var poses = samples.map { returning ? m.wake(from:terminal,distance:stoppedDistance,time:$0) : m.enter(mood,from:start,distance:2.37,traveling:true,time:$0) }
                var labels = samples.map { String(format:"%.2fs",$0) }
                if returning {
                    poses += [m.roam(stoppedDistance+0.30),m.roam(stoppedDistance+0.35)]
                    labels += ["roam +.4s","roam +.8s"]
                } else if mood == .peeking {
                    poses += [-1.0,1.0].map { m.looking(from:poses.last!,look:$0) }
                    labels += ["look left","look right"]
                } else {
                    poses += [m.rest(.settled,near:start),m.wake(from:poses.last!,distance:2.37+0.55/16,time:0.5)]
                    labels += ["quiet / open","wake .5s"]
                }
                for (column,pose) in poses.enumerated() {
                    let x = CGFloat(column)*123+12,y = CGFloat(2-row)*195+8
                    ("\(Int(size.width))×\(Int(size.height)) \(labels[column])" as NSString).draw(at:NSPoint(x:x,y:y+170),withAttributes:[.font:NSFont.monospacedSystemFont(ofSize:10,weight:.regular),.foregroundColor:NSColor.white])
                    let image = m.image(pose,density:2,color:NSColor.systemGreen)!
                    let ns = NSImage(cgImage:image,size:size)
                    NSColor.black.setFill(); NSRect(x:x,y:y+100,width:size.width,height:size.height).fill()
                    ns.draw(in:NSRect(x:x,y:y+100,width:size.width,height:size.height))
                    NSGraphicsContext.current?.imageInterpolation = .none
                    let factor:CGFloat = row == 2 ? 4 : 1.5
                    NSColor.black.setFill(); NSRect(x:x+34,y:y+10,width:size.width*factor,height:size.height*factor).fill()
                    ns.draw(in:NSRect(x:x+34,y:y+10,width:size.width*factor,height:size.height*factor))
                }
            }
            sheet.unlockFocus()
            let retina = NSBitmapImageRep(data:sheet.tiffRepresentation!)!
            let context = CGContext(data:nil,width:1120,height:600,bitsPerComponent:8,bytesPerRow:1120*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.interpolationQuality = .high
            context.draw(retina.cgImage!,in:CGRect(x:0,y:0,width:1120,height:600))
            let bitmap = NSBitmapImageRep(cgImage:context.makeImage()!)
            try bitmap.representation(using:.png,properties:[:])!.write(to:output.appendingPathComponent("\(mood.rawValue)\(returning ? "-return" : "")-sequence.png"))
        }
        // Geometry at multiple actual route positions, all transitions and interruptions.
        for (row,size) in sizes.enumerated() {
            let m = SnakeMotion(size:size,scale:1,wide:row == 2)
            for d in [0.01,0.24,0.51,0.98,1.37,2.7] {
                let source = m.roam(d)
                for mood in [SnakeMood.sleeping,.peeking,.settled] {
                    var previous = source
                    for i in 0...54 {
                        let pose = m.enter(mood,from:source,distance:d,traveling:true,time:Double(i)/30)
                        for p in pose.body {
                            precondition(p.x >= m.margin-0.01 && p.x <= size.width-m.margin+0.01)
                            precondition(p.y >= m.margin-0.01 && p.y <= size.height-m.margin+0.01)
                        }
                        if i == 0 { precondition(pose.body == source.body) }
                        // Sleeping always closes after the body has stopped folding.
                        if mood == .sleeping && i <= 42 { precondition(pose.eyes == 1) }
                        let jump = zip(previous.body,pose.body).map { hypot($0.x-$1.x,$0.y-$1.y) }.max()!
                        precondition(jump < 7,"Discontinuous fold: \(jump)")
                        previous = pose
                    }
                    let wake = m.wake(from:previous,distance:d,time:0)
                    precondition(wake.body == previous.body && wake.eyes == previous.eyes)
                    for i in 0...44 {
                        let p = m.wake(from:previous,distance:d,time:Double(i)/20)
                        let length = zip(p.body,p.body.dropFirst()).reduce(CGFloat.zero) { $0+hypot($1.0.x-$1.1.x,$1.0.y-$1.1.y) }
                        precondition(length > (row == 2 ? 3 : 5),"Body collapsed during return")
                        precondition(p.body.allSatisfy { $0.x >= m.margin-0.01 && $0.x <= size.width-m.margin+0.01 && $0.y >= m.margin-0.01 && $0.y <= size.height-m.margin+0.01 })
                    }
                    let end = m.wake(from:previous,distance:d,time:2.2)
                    precondition(zip(end.body,m.roam(d+0.25).body).allSatisfy { hypot($0.x-$1.x,$0.y-$1.y) < 0.01 })
                }
                let a = m.roam(floor(d)+1-0.000001), b = m.roam(floor(d)+1)
                precondition(zip(a.body,b.body).allSatisfy { hypot($0.x-$1.x,$0.y-$1.y) < 0.01 })
            }
        }
        let panel = NSPanel(contentRect:NSRect(x:200,y:200,width:16,height:56),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        let view = HissoryNotchAnimationView(frame:NSRect(x:0,y:0,width:16,height:56))
        panel.contentView = view; panel.orderFrontRegardless()
        func configure(_ mood:SnakeMood,_ active:Bool = true,_ reduced:Bool = false) {
            view.configure(color:.systemGreen,accent:.white,scale:1,wideLoop:false,active:active,reduced:reduced,mood:mood)
        }
        configure(.roaming)
        precondition(view.hasScheduledWork)
        let generation = view.sequenceGeneration
        configure(.roaming)
        precondition(view.sequenceGeneration == generation,"Same mood restarted playback")
        for _ in 0..<12 { configure(.peeking); configure(.sleeping); configure(.roaming) }
        // Let CA advance before redirecting; compare actual discrete pose handoffs.
        for next in [SnakeMood.sleeping,.peeking,.sleeping,.roaming] {
            RunLoop.main.run(until:Date().addingTimeInterval(0.72))
            let before = view.displayedPose
            configure(next)
            let after = view.displayedPose
            precondition(zip(before.body,after.body).allSatisfy { hypot($0.x-$1.x,$0.y-$1.y) < 0.01 },"Interrupted transition jumped")
            precondition(abs(before.eyes-after.eyes) < 0.01)
            precondition((view.layer?.animationKeys()?.count ?? 0) <= 1)
            let colourGeneration = view.sequenceGeneration, colourPose = view.displayedPose
            view.configure(color:.black,accent:.white,scale:1,wideLoop:false,active:true,reduced:false,mood:next)
            precondition(view.sequenceGeneration == colourGeneration,"Recolour restarted an action")
            precondition(view.displayedPose.body == colourPose.body)
        }
        configure(.sleeping)
        RunLoop.main.run(until:Date().addingTimeInterval(1.95))
        let sleep = view.displayedPose
        precondition(sleep.eyes < 0.01 && !view.hasScheduledWork)
        configure(.sleeping,false)
        configure(.sleeping)
        precondition(view.displayedPose.body == sleep.body,"Hidden sleep drifted")
        configure(.sleeping,false)
        precondition(!view.hasScheduledWork)
        let hidden = view.sequenceGeneration
        configure(.peeking,false); configure(.settled,false)
        precondition(!view.hasScheduledWork)
        precondition(view.sequenceGeneration > hidden)
        configure(.sleeping,true,true)
        precondition(!view.hasScheduledWork)
        for mood in [SnakeMood.roaming,.peeking,.settled,.sleeping] {
            configure(mood,true,true); precondition(!view.hasScheduledWork)
        }
        configure(.roaming)
        precondition(view.hasScheduledWork)
        panel.contentView = nil
        precondition(!view.hasScheduledWork)
        panel.contentView = view
        precondition(view.hasScheduledWork,"Fast reattachment failed to resume")
        view.stop(); precondition(!view.hasScheduledWork)
        panel.orderOut(nil)
        // State signals stay independent of the drawing system.
        var signals = SnakePresence()
        let date = Date(timeIntervalSince1970:1000)
        precondition(signals.sample(at:date,bundle:"synthetic",idle:0,available:true,resting:false) == .peeking)
        precondition(signals.sample(at:date.addingTimeInterval(4),bundle:"synthetic",idle:0,available:true,resting:false) == .roaming)
        precondition(signals.sample(at:date.addingTimeInterval(600),bundle:"synthetic",idle:0,available:true,resting:false) == .settled)
        precondition(signals.sample(at:date.addingTimeInterval(601),bundle:"other",idle:120,available:true,resting:false) == .sleeping)
        print("PASS: four sequence sheets, bounds/seams, no collapsed return, closure timing, same-state reentry, 36 rapid + 4 timed interruptions, recolour continuity, hidden cancellation/restore, reduced motion, fast reattachment, signal priority")
        if CommandLine.arguments.contains("--live") {
            let livePanel = NSPanel(contentRect:NSRect(x:200,y:200,width:190,height:100),styleMask:[.titled,.nonactivatingPanel],backing:.buffered,defer:false)
            livePanel.title = "Synthetic snake · 18 / 36 / Notch"
            let host = NSView(frame:NSRect(x:0,y:0,width:190,height:100)); livePanel.contentView = host
            var views:[HissoryNotchAnimationView] = []
            for (index,size) in sizes.enumerated() {
                let v = HissoryNotchAnimationView(frame:NSRect(x:20+index*55,y:20,width:Int(size.width),height:Int(size.height)))
                host.addSubview(v); views.append(v)
            }
            livePanel.backgroundColor = .black; livePanel.orderFrontRegardless()
            let moods:[SnakeMood] = [.roaming,.sleeping,.roaming,.peeking,.roaming,.settled]
            var step = 0
            func update() {
                for (i,v) in views.enumerated() { v.configure(color:.systemGreen,accent:.white,scale:i == 2 ? 0.65 : 1,wideLoop:i == 2,active:true,reduced:false,mood:moods[step % moods.count]) }
                step += 1
            }
            update()
            let timer = Timer.scheduledTimer(withTimeInterval:4,repeats:true) { _ in MainActor.assumeIsolated { update() } }
            RunLoop.main.run(until:Date().addingTimeInterval(48))
            timer.invalidate(); views.forEach { $0.stop() }; livePanel.orderOut(nil)
        }
    }
}
