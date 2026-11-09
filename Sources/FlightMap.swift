import SwiftUI
import MapKit

/// No external SDK, route service or location request: all coordinates are virtual.
enum FlightMapGeometry {
    static func airport(_ city:FlightCity) -> CLLocationCoordinate2D {
        let coordinates: [String:(Double,Double)] = [
            "DLC":(38.965,121.539),"PVG":(31.144,121.808),"HGH":(30.229,120.434),
            "NKG":(31.742,118.862),"HFE":(31.988,116.977),"WUH":(30.784,114.208),
            "TAO":(36.362,120.088),"PEK":(40.080,116.585),"CAN":(23.392,113.299),
            "SZX":(22.639,113.811),"XMN":(24.544,118.128),"TPE":(25.080,121.234),
            "ICN":(37.460,126.441),"KIX":(34.435,135.244),"NRT":(35.772,140.393),
            "CTU":(30.578,103.947),"BKK":(13.690,100.750),"SIN":(1.364,103.992),
            "DEL":(28.556,77.100),"DXB":(25.253,55.365),"LHR":(51.470,-0.454),"SFO":(37.619,-122.375)
        ]
        let point = coordinates[city.id] ?? (city.latitude,city.longitude)
        return CLLocationCoordinate2D(latitude:point.0,longitude:point.1)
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
    let time: String
    let timeLabel: String
    @State private var overview = true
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
                NativeFlightMap(origin:origin,destination:destination,elapsed:elapsed,duration:duration,overview:overview,tint:NSColor(tint),moving:moving,loaded:{ loaded = true },failed:{ failed = true })
                    .id(attempt)
                if !loaded {
                    HStack(spacing:6) { ProgressView().controlSize(.mini); Text("正在加载地图").font(.system(size:10)) }
                        .padding(8).background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:6)).frame(maxWidth:.infinity,maxHeight:.infinity)
                }
                Button { overview.toggle() } label: {
                    Image(systemName:overview ? "location.north.fill" : "map").font(.system(size:11)).foregroundStyle(tint)
                        .frame(width:27,height:27).background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:7))
                }.buttonStyle(.plain).padding(8).accessibilityLabel(overview ? "跟随飞机" : "航线全览")
                VStack {
                    Spacer()
                    HStack(alignment:.lastTextBaseline) {
                        Text(time).font(.system(size:28,weight:.medium,design:.monospaced))
                        Spacer()
                        Text(timeLabel).font(.system(size:11,weight:.medium))
                    }.foregroundStyle(.white).padding(.horizontal,14).padding(.top,24).padding(.bottom,32)
                        .background(LinearGradient(colors:[.clear,.black.opacity(0.8)],startPoint:.top,endPoint:.bottom))
                }.allowsHitTesting(false)

            }
        }.aspectRatio(16/9,contentMode:.fit).background(Color.black.opacity(0.12)).clipShape(RoundedRectangle(cornerRadius:10))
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
    let loaded: ()->Void
    let failed: ()->Void
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context:Context) -> MKMapView {
        let view = MKMapView(frame:.zero)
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
            guard let coordinator, !coordinator.didLoad else { return }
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
        c.elapsed = elapsed; c.anchor = Date(); c.moving = moving
        c.configureTimer()
        c.render()
    }
    static func dismantleNSView(_ view:MKMapView,coordinator:Coordinator) {
        coordinator.timer?.invalidate(); coordinator.timer = nil
        coordinator.timeout?.cancel(); coordinator.timeout = nil
        coordinator.loaded = nil; coordinator.failed = nil
        view.delegate = nil
        view.layer?.removeAllAnimations()
        view.removeOverlays(view.overlays)
        coordinator.map = nil
    }
    final class Coordinator: NSObject, MKMapViewDelegate {
        weak var map:MKMapView?
        var timeout:DispatchWorkItem?
        var loaded:(()->Void)?
        var failed:(()->Void)?
        var didLoad = false
        var signature = ""
        var tick = -1
        var tint = NSColor.systemGreen
        var timer:Timer?
        var origin = FlightCity.city("DLC")
        var destination = FlightCity.city("TAO")
        var duration:TimeInterval?
        var elapsed:TimeInterval = 0
        var anchor = Date()
        var moving = false
        var overview = true
        let plane = MKPointAnnotation()
        var lastFrame = Date.distantPast
        func configureTimer() {
            let interval:TimeInterval = moving && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 1/30 : 1
            guard timer?.timeInterval != interval else { return }
            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval:interval,repeats:true) { [weak self] _ in self?.render() }
        }
        func render() {
            guard let view = map, view.window != nil else { return }
            let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            if Date().timeIntervalSince(lastFrame) < (reduced || !moving ? 1 : 1/30) { return }
            lastFrame = Date()
            let seconds = elapsed + (moving ? max(0,Date().timeIntervalSince(anchor)) : 0)
            let start = FlightMapGeometry.airport(origin), target = FlightMapGeometry.airport(destination)
            let heading = FlightMapGeometry.bearing(from:start,to:target)
            let distance = CLLocation(latitude:start.latitude,longitude:start.longitude).distance(from:CLLocation(latitude:target.latitude,longitude:target.longitude))/1000
            let km = duration.map { distance*min(1,max(0,seconds/max(1,$0))) } ?? min(distance,max(0,seconds)/3600*750)
            let position = FlightMapGeometry.travel(from:start,bearing:heading,kilometers:km)
            if view.annotations.isEmpty { view.addAnnotation(plane) }
            plane.coordinate = position
            let nextSignature = origin.id+destination.id+String(overview)
            let changed = signature != nextSignature
            signature = nextSignature
            if changed, let marker = view.view(for:plane) { marker.image = aircraftImage(heading:overview ? heading : 0) }
            if changed || tick != Int(seconds) {
                tick = Int(seconds)
                view.removeOverlays(view.overlays)
                for (from,to,flown) in [(0.0,km,true),(km,distance,false)] {
                    var points = (0...48).map { FlightMapGeometry.travel(from:start,bearing:heading,kilometers:from+(to-from)*Double($0)/48) }
                    let line = MKGeodesicPolyline(coordinates:&points,count:points.count)
                    line.title = flown ? "flown" : "remaining"
                    view.addOverlay(line)
                }
            }
            if overview {
                if changed {
                    let line = MKGeodesicPolyline(coordinates:[start,target],count:2)
                    view.setVisibleMapRect(line.boundingMapRect,edgePadding:NSEdgeInsets(top:28,left:45,bottom:65,right:45),animated:false)
                }
            } else {
                view.setCamera(MKMapCamera(lookingAtCenter:position,fromDistance:20000,pitch:35,heading:heading),animated:false)
            }
        }
        func mapView(_ mapView:MKMapView,viewFor annotation:MKAnnotation) -> MKAnnotationView? {
            let marker = MKAnnotationView(annotation:annotation,reuseIdentifier:nil)
            let heading = FlightMapGeometry.bearing(from:FlightMapGeometry.airport(origin),to:FlightMapGeometry.airport(destination))
            marker.image = aircraftImage(heading:overview ? heading : 0)
            marker.canShowCallout = false
            return marker
        }
        private func aircraftImage(heading:Double) -> NSImage {
            NSImage(size:NSSize(width:52,height:52),flipped:false) { _ in
                let transform = NSAffineTransform()
                transform.translateX(by:26,yBy:26); transform.rotate(byDegrees:CGFloat(-heading)); transform.translateX(by:-19,yBy:-22); transform.concat()
                let shape = NSBezierPath()
                let points:[NSPoint] = [NSPoint(x:19,y:43),NSPoint(x:22,y:28),NSPoint(x:36,y:17),NSPoint(x:36,y:14),NSPoint(x:22,y:19),NSPoint(x:21,y:10),NSPoint(x:27,y:5),NSPoint(x:27,y:3),NSPoint(x:19,y:6),NSPoint(x:11,y:3),NSPoint(x:11,y:5),NSPoint(x:17,y:10),NSPoint(x:16,y:19),NSPoint(x:2,y:14),NSPoint(x:2,y:17),NSPoint(x:16,y:28)]
                shape.move(to:points[0]); for point in points.dropFirst() { shape.line(to:point) }; shape.close()
                NSColor(white:0.3,alpha:1).setStroke(); shape.lineWidth = 1.5; shape.stroke()
                NSGradient(starting:.white,ending:NSColor(white:0.65,alpha:1))?.draw(in:shape,angle:0)
                for x in [10.0,25.0] { NSColor.lightGray.setFill(); NSBezierPath(roundedRect:NSRect(x:x,y:16,width:3,height:7),xRadius:1,yRadius:1).fill() }
                NSColor.darkGray.setFill(); NSBezierPath(ovalIn:NSRect(x:17.5,y:35,width:3,height:2)).fill()
                return true
            }
        }
        func mapViewDidFinishLoadingMap(_ mapView:MKMapView) {
            guard !didLoad else { return }; didLoad = true; timeout?.cancel()
            DispatchQueue.main.async { [weak self] in self?.loaded?() }
        }
        func mapView(_ mapView:MKMapView,didFailLoadingMapWithError error:Error) {
            guard !didLoad else { return }
            DispatchQueue.main.async { [weak self] in self?.failed?() }
        }
        func mapView(_ mapView:MKMapView,rendererFor overlay:MKOverlay) -> MKOverlayRenderer {
            guard let line = overlay as? MKPolyline else { return MKOverlayRenderer(overlay:overlay) }
            let renderer = MKPolylineRenderer(polyline:line)
            renderer.strokeColor = line.title == "flown" ? .white : tint.withAlphaComponent(0.8)
            renderer.lineWidth = 2
            if line.title != "flown" { renderer.lineDashPattern = [5,5] }
            return renderer
        }
    }
}
