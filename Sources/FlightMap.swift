import SwiftUI
import MapKit

/// No external SDK, route service or location request: all coordinates are virtual.
enum FlightMapGeometry {
    // The map labels and ticket names refer to cities, so connect their centers.
    // Airport coordinates (especially Qingdao Jiaodong) visibly miss these dots.
    static func cityCenter(_ city:FlightCity) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude:city.latitude,longitude:city.longitude)
    }
    /// Scheduled flights have a known arrival. Automatic sessions stay en route
    /// until focus ends; gently approach the provisional city instead of parking
    /// at it while the session is still running.
    static func flownKilometers(seconds:Double,distance:Double,duration:Double?) -> Double {
        guard distance > 0 else { return 0 }
        if let duration { return distance * min(1,max(0,seconds / max(1,duration))) }
        let cruise = max(0,seconds) / 3600 * 750
        let approach = distance * 0.8
        guard cruise > approach else { return cruise }
        return distance - distance * 0.2 * exp(-(cruise-approach)/(distance*0.2))
    }
    static func bearing(from a:CLLocationCoordinate2D,to b:CLLocationCoordinate2D) -> Double {
        let r = Double.pi/180, lat1 = a.latitude*r, lat2 = b.latitude*r, longitude = (b.longitude-a.longitude)*r
        return (atan2(sin(longitude)*cos(lat2),cos(lat1)*sin(lat2)-sin(lat1)*cos(lat2)*cos(longitude))/r+360).truncatingRemainder(dividingBy:360)
    }
    static func travel(from point:CLLocationCoordinate2D,bearing:Double,kilometers:Double) -> CLLocationCoordinate2D {
        let r = Double.pi/180, lat = point.latitude*r, lon = point.longitude*r, angle = bearing*r, distance = kilometers/6371
        let newLat = asin(sin(lat)*cos(distance)+cos(lat)*sin(distance)*cos(angle))
        let newLon = lon+atan2(sin(angle)*sin(distance)*cos(lat),cos(distance)-sin(lat)*sin(newLat))
        return CLLocationCoordinate2D(latitude:newLat/r,longitude:(newLon/r+540).truncatingRemainder(dividingBy:360)-180)
    }
}

struct FlightMapSurface: View {
    let origin: FlightCity
    let destination: FlightCity
    let elapsed: TimeInterval
    let duration: TimeInterval?
    let tint: Color
    let moving: Bool
    let active: Bool
    let time: String
    let timeLabel: String
    @State private var overview = false
    @State private var failed = false
    @State private var loaded = false
    @State private var attempt = 0
    var body: some View {
        ZStack(alignment:.topTrailing) {
            if failed {
                VStack(spacing:10) {
                    AnimatedFlightRoute(tint:tint).frame(height:50)
                    Text("地图暂不可用").font(.system(size:10)).foregroundStyle(.secondary)
                    Button("重新加载") { failed = false; loaded = false; attempt += 1 }.buttonStyle(.plain).font(.system(size:10)).foregroundStyle(tint)
                }.padding(16).frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                NativeFlightMap(origin:origin,destination:destination,elapsed:elapsed,duration:duration,overview:overview,tint:NSColor(tint),moving:moving,active:active,loaded:{ loaded = true },failed:{ failed = true })
                    .id(attempt)
                if !loaded {
                    HStack(spacing:6) { ProgressView().controlSize(.mini); Text("正在加载地图").font(.system(size:10)) }
                        .padding(8).background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:6)).frame(maxWidth:.infinity,maxHeight:.infinity)
                }
                Button { overview.toggle() } label: {
                    Image(systemName:overview ? "location.north.fill" : "map").font(.system(size:11)).foregroundStyle(tint)
                        .frame(width:27,height:27).background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:7))
                }.buttonStyle(.plain).padding(8).accessibilityLabel(overview ? "跟随飞机" : "航线全览")
                VStack(alignment:.leading,spacing:2) {
                    Text(time).font(.system(size:21,weight:.medium,design:.monospaced))
                    Text(timeLabel).font(.system(size:9,weight:.medium))
                }.foregroundStyle(.white).padding(.horizontal,8).padding(.vertical,6)
                    .background(FlightTimeGlass().clipShape(RoundedRectangle(cornerRadius:8)))
                    .padding(7).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).allowsHitTesting(false)

            }
        }.frame(minHeight:172,maxHeight:.infinity).background(Color.black.opacity(0.12)).clipShape(RoundedRectangle(cornerRadius:10))
    }
}

struct NativeFlightMap: NSViewRepresentable {
    let origin: FlightCity
    let destination: FlightCity
    let elapsed: TimeInterval
    let duration: TimeInterval?
    let overview: Bool
    let tint: NSColor
    let moving: Bool
    let active: Bool
    let loaded: ()->Void
    let failed: ()->Void
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context:Context) -> MKMapView {
        let view = MKMapView(frame:NSRect(x:0,y:0,width:276,height:172))
        view.alphaValue = 0
        let route = FlightRouteDrawing(frame:view.bounds)
        route.autoresizingMask = [.width,.height]
        view.addSubview(route)
        context.coordinator.route = route
        view.delegate = context.coordinator
        view.appearance = NSAppearance(named:.darkAqua)
        let configuration = MKStandardMapConfiguration(elevationStyle:.flat,emphasisStyle:.muted)
        configuration.pointOfInterestFilter = .excludingAll
        configuration.showsTraffic = false
        view.preferredConfiguration = configuration
        view.isScrollEnabled = false; view.isZoomEnabled = false; view.isRotateEnabled = false; view.isPitchEnabled = false
        view.showsCompass = false; view.showsScale = false; view.showsZoomControls = false; view.showsUserLocation = false
        context.coordinator.map = view
        context.coordinator.loaded = loaded; context.coordinator.failed = failed
        let timeout = DispatchWorkItem { [weak coordinator = context.coordinator] in
            guard let coordinator, !coordinator.cameraReady else { return }
            coordinator.failed?()
        }
        context.coordinator.timeout = timeout
        DispatchQueue.main.asyncAfter(deadline:.now()+12,execute:timeout)
        return view
    }
    func updateNSView(_ view:MKMapView,context:Context) {
        let c = context.coordinator
        c.loaded = loaded; c.failed = failed; c.tint = tint
        c.origin = origin; c.destination = destination; c.duration = duration; c.overview = overview
        c.elapsed = elapsed; c.anchor = Date(); c.moving = moving; c.active = active
        c.configureTimer()
        c.render()
    }
    static func dismantleNSView(_ view:MKMapView,coordinator:Coordinator) {
        coordinator.timer?.invalidate(); coordinator.timer = nil
        coordinator.timeout?.cancel(); coordinator.timeout = nil
        coordinator.loaded = nil; coordinator.failed = nil
        view.delegate = nil
        view.layer?.removeAllAnimations()
        coordinator.route?.removeFromSuperview(); coordinator.route = nil
        coordinator.map = nil
    }
    final class Coordinator: NSObject, MKMapViewDelegate {
        weak var map:MKMapView?
        weak var route:FlightRouteDrawing?
        var timeout:DispatchWorkItem?
        var loaded:(()->Void)?
        var failed:(()->Void)?
        var didLoad = false
        var cameraReady = false
        var signature = ""
        var tick = -1
        var tint = NSColor.systemGreen
        var timer:Timer?
        var origin = FlightCity.city("DLC")
        var destination = FlightCity.city("TAO")
        var duration:TimeInterval?
        var elapsed:TimeInterval = 0
        var anchor = Date()
        var active = true
        var moving = false
        var overview = true
        var lastFrame = Date.distantPast
        var lastCameraUpdate = Date.distantPast
        var rendering = false
        func configureTimer() {
            guard active else { timer?.invalidate(); timer = nil; route?.setMoving(false); return }
            route?.setMoving(moving && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
            let interval:TimeInterval = moving && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 1/12 : 1
            guard timer?.timeInterval != interval else { return }
            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval:interval,repeats:true) { [weak self] _ in self?.render() }
            timer?.tolerance = interval * 0.2
        }
        func render(force:Bool = false) {
            guard active, !rendering, let view = map, view.window != nil else { return }
            rendering = true
            defer { rendering = false }
            let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            if !force && Date().timeIntervalSince(lastFrame) < (reduced || !moving ? 1 : 1/12) { return }
            lastFrame = Date()
            let seconds = elapsed + (moving ? max(0,Date().timeIntervalSince(anchor)) : 0)
            let start = FlightMapGeometry.cityCenter(origin), target = FlightMapGeometry.cityCenter(destination)
            let heading = FlightMapGeometry.bearing(from:start,to:target)
            let distance = origin.distance(to:destination)
            let km = FlightMapGeometry.flownKilometers(seconds:seconds,distance:distance,duration:duration)
            let position = FlightMapGeometry.travel(from:start,bearing:heading,kilometers:km)
            let nextSignature = origin.id+destination.id+String(overview)
            let changed = signature != nextSignature
            signature = nextSignature
            let localHeading = km < distance - 0.01 ? FlightMapGeometry.bearing(from:position,to:target) : heading
            if overview {
                if changed {
                    let line = MKGeodesicPolyline(coordinates:[start,target],count:2)
                    view.setVisibleMapRect(line.boundingMapRect,edgePadding:NSEdgeInsets(top:35,left:35,bottom:25,right:35),animated:false)
                }
            } else {
                // Let the aircraft advance between camera adjustments. A camera locked
                // to its coordinate every frame made the aircraft look stationary.
                if changed || Date().timeIntervalSince(lastCameraUpdate) >= 5 {
                    lastCameraUpdate = Date()
                    view.setCamera(MKMapCamera(lookingAtCenter:position,fromDistance:8500,pitch:25,heading:localHeading),animated:!changed && !reduced && moving)
                }
            }
            route?.update(map:view,start:start,heading:heading,distance:distance,flown:km,tint:tint,
                          position:position,aircraft:aircraftImage(heading:localHeading-view.camera.heading))
            if cameraReady { view.alphaValue = 1 }
        }
        private var aircraftImages: [Int:NSImage] = [:]
        private func aircraftImage(heading:Double) -> NSImage {
            let key = Int((heading+360).truncatingRemainder(dividingBy:360).rounded()) % 360
            if let cached = aircraftImages[key] { return cached }
            let result = NSImage(size:NSSize(width:30,height:30),flipped:false) { _ in
                let transform = NSAffineTransform()
                transform.translateX(by:15,yBy:15); transform.scale(by:0.58); transform.rotate(byDegrees:CGFloat(-key)); transform.translateX(by:-19,yBy:-22); transform.concat()
                let shape = NSBezierPath()
                // 747 silhouette: broad swept wings, wide forward deck and four engines.
                let points:[NSPoint] = [NSPoint(x:19,y:44),NSPoint(x:21,y:42),NSPoint(x:22.5,y:36),NSPoint(x:22.5,y:28),NSPoint(x:37,y:17),NSPoint(x:37,y:14),NSPoint(x:22,y:20),NSPoint(x:21,y:10),NSPoint(x:28,y:5),NSPoint(x:28,y:3),NSPoint(x:19,y:6),NSPoint(x:10,y:3),NSPoint(x:10,y:5),NSPoint(x:17,y:10),NSPoint(x:16,y:20),NSPoint(x:1,y:14),NSPoint(x:1,y:17),NSPoint(x:15.5,y:28),NSPoint(x:15.5,y:36),NSPoint(x:17,y:42)]
                shape.move(to:points[0]); for point in points.dropFirst() { shape.line(to:point) }; shape.close()
                NSColor(white:0.3,alpha:1).setStroke(); shape.lineWidth = 1.5; shape.stroke()
                NSGradient(starting:.white,ending:NSColor(white:0.65,alpha:1))?.draw(in:shape,angle:0)
                for x in [5.5,11.0,24.0,29.5] { NSColor.lightGray.setFill(); NSBezierPath(roundedRect:NSRect(x:x,y:16,width:3,height:7),xRadius:1,yRadius:1).fill() }
                NSColor(white:0.9,alpha:1).setFill(); NSBezierPath(roundedRect:NSRect(x:17,y:28,width:4,height:11),xRadius:2,yRadius:2).fill()
                NSColor.darkGray.setFill(); NSBezierPath(ovalIn:NSRect(x:17.5,y:35,width:3,height:2)).fill()
                return true
            }
            aircraftImages[key] = result
            return result
        }
        func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
            // Screen-space route and aircraft must follow animated camera changes too.
            render(force:true)
        }
        func mapViewDidFinishLoadingMap(_ mapView:MKMapView) { didLoad = true }
        func mapViewDidFinishRenderingMap(_ mapView:MKMapView,fullyRendered:Bool) {
            guard fullyRendered, !cameraReady else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.cameraReady, self.map != nil else { return }
                self.cameraReady = true
                self.signature = ""
                self.render(force:true)
                self.timeout?.cancel()
                self.loaded?()
            }
        }
        func mapView(_ mapView:MKMapView,didFailLoadingMapWithError error:Error) {
            guard !cameraReady else { return }
            DispatchQueue.main.async { [weak self] in self?.failed?() }
        }
    }
}

/// Draw in screen points, so perspective and zoom cannot inflate the dash width.
final class FlightRouteDrawing: NSView {
    private let completed = CAShapeLayer()
    private let remaining = CAShapeLayer()
    private let aircraft = CALayer()
    private var lastGeometryUpdate = Date.distantPast
    private var routeDistance: Double = -1
    private var routeStart = CLLocationCoordinate2D(latitude:91,longitude:181)
    private var routeBounds = CGRect.zero
    override init(frame:NSRect) {
        super.init(frame:frame)
        wantsLayer = true
        for line in [completed,remaining] {
            line.fillColor = nil; line.lineWidth = 1.4; line.lineCap = .round
            line.actions = ["path":NSNull(),"strokeColor":NSNull(),"bounds":NSNull(),"position":NSNull()]
            layer?.addSublayer(line)
        }
        completed.strokeColor = NSColor.white.withAlphaComponent(0.52).cgColor
        remaining.lineDashPattern = [4,4]
        aircraft.bounds = CGRect(x:0,y:0,width:30,height:30)
        aircraft.contentsGravity = .resizeAspect
        aircraft.shadowColor = NSColor.black.cgColor
        aircraft.shadowOpacity = 0.3
        aircraft.shadowRadius = 2
        aircraft.shadowOffset = CGSize(width:0,height:-1)
        aircraft.actions = ["position":NSNull(),"contents":NSNull()]
        // A single layer stack guarantees the aircraft is always above both lines.
        layer?.addSublayer(aircraft)
    }
    required init?(coder:NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func hitTest(_ point:NSPoint) -> NSView? { nil }
    func setMoving(_ moving:Bool) {
        if moving && remaining.animation(forKey:"flightDash") == nil {
            let animation = CABasicAnimation(keyPath:"lineDashPhase")
            animation.fromValue = 0; animation.toValue = -8
            animation.duration = 0.7; animation.repeatCount = .infinity
            remaining.add(animation,forKey:"flightDash")
        } else if !moving { remaining.removeAnimation(forKey:"flightDash") }
    }
    func update(map:MKMapView,start:CLLocationCoordinate2D,heading:Double,distance:Double,flown:Double,tint:NSColor,
                position:CLLocationCoordinate2D,aircraft image:NSImage) {
        let now = Date()
        // Small, slow-moving routes need only 12 Hz plane updates and 6 Hz
        // projections; route changes and resizing still update immediately.
        if now.timeIntervalSince(lastGeometryUpdate) >= 1.0/6 || distance != routeDistance ||
            start.latitude != routeStart.latitude || start.longitude != routeStart.longitude || bounds != routeBounds {
            lastGeometryUpdate = now; routeDistance = distance; routeStart = start; routeBounds = bounds
        for (line,from,to) in [(completed,0.0,flown),(remaining,flown,distance)] {
            let path = CGMutablePath()
            if to-from > 0.001 {
                for i in 0...48 {
                    let coordinate = FlightMapGeometry.travel(from:start,bearing:heading,kilometers:from+(to-from)*Double(i)/48)
                    let point = map.convert(coordinate,toPointTo:self)
                    if i == 0 { path.move(to:point) } else { path.addLine(to:point) }
                }
            }
            line.path = path
        }
        }
        remaining.strokeColor = tint.withAlphaComponent(0.7).cgColor
        aircraft.position = map.convert(position,toPointTo:self)
        aircraft.contents = image
        // MapKit may add internal views after initialization; retain this overlay on top.
        if map.subviews.last !== self { map.addSubview(self,positioned:.above,relativeTo:nil) }
    }
}

/// Frost the map beneath the small label. Two stacked in-window effect views
/// compound into a stronger blur than one material gives on its own, and the
/// label stays see-through because neither layer adds an opaque tint.
struct FlightTimeGlass: NSViewRepresentable {
    func makeNSView(context:Context) -> StackedGlass {
        let view = StackedGlass()
        view.first.blendingMode = .withinWindow
        view.first.material = .hudWindow
        view.first.state = .active
        view.first.isEmphasized = false
        view.second.blendingMode = .withinWindow
        view.second.material = .hudWindow
        view.second.state = .active
        view.second.isEmphasized = false
        return view
    }
    func updateNSView(_ view:StackedGlass,context:Context) {
        let solid = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        view.first.alphaValue = solid ? 1 : 0.9
        view.second.alphaValue = solid ? 0 : 0.9
        view.usesSolidFallback = solid
    }
}

final class StackedGlass: NSView {
    let first = NSVisualEffectView()
    let second = NSVisualEffectView()
    var usesSolidFallback = false { didSet { needsDisplay = true } }
    init() {
        super.init(frame:.zero)
        wantsLayer = true
        for effect in [first,second] {
            effect.autoresizingMask = [.width,.height]
            effect.frame = bounds
            addSubview(effect)
        }
    }
    required init?(coder:NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        first.frame = bounds
        second.frame = bounds
    }
    override func draw(_ dirtyRect:NSRect) {
        guard usesSolidFallback else { return }
        NSColor.windowBackgroundColor.setFill()
        dirtyRect.fill()
    }
}
