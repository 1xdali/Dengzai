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
                NativeFlightMap(origin:origin,destination:destination,elapsed:elapsed,duration:duration,overview:overview,tint:NSColor(tint),loaded:{ loaded = true },failed:{ failed = true })
                    .id(attempt)
                if !loaded {
                    HStack(spacing:6) { ProgressView().controlSize(.mini); Text("正在加载地图").font(.system(size:10)) }
                        .padding(8).background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:6)).frame(maxWidth:.infinity,maxHeight:.infinity)
                }
                Button { overview.toggle() } label: {
                    Image(systemName:overview ? "location.north.fill" : "map").font(.system(size:11)).foregroundStyle(tint)
                        .frame(width:27,height:27).background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:7))
                }.buttonStyle(.plain).padding(8).accessibilityLabel(overview ? "跟随飞机" : "航线全览")
                if !overview {
                    Image(systemName:"airplane").font(.system(size:24,weight:.medium)).rotationEffect(.degrees(-90))
                        .foregroundStyle(tint).shadow(color:.black.opacity(0.6),radius:3)
                        .frame(maxWidth:.infinity,maxHeight:.infinity).allowsHitTesting(false).accessibilityLabel("模拟飞机位置")
                }
            }
        }.frame(height:210).background(Color.black.opacity(0.12)).clipShape(RoundedRectangle(cornerRadius:10))
    }
}

struct NativeFlightMap: NSViewRepresentable {
    let origin: FlightCity
    let destination: FlightCity
    let elapsed: TimeInterval
    let duration: TimeInterval?
    let overview: Bool
    let tint: NSColor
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
        let start = FlightMapGeometry.airport(origin)
        // A timed flight has a fixed destination; open-ended flights keep one heading
        // instead of jumping each time the nearest destination changes.
        let targetCity = duration == nil ? origin.destination(seconds:1800) : destination
        let target = FlightMapGeometry.airport(targetCity)
        let heading = FlightMapGeometry.bearing(from:start,to:target)
        let distance = CLLocation(latitude:start.latitude,longitude:start.longitude).distance(from:CLLocation(latitude:target.latitude,longitude:target.longitude))/1000
        let kilometers = duration.map { distance*min(1,max(0,elapsed/max(1,$0))) } ?? max(0,elapsed)/3600*750
        let position = FlightMapGeometry.travel(from:start,bearing:heading,kilometers:kilometers)
        let signature = origin.id+targetCity.id+String(overview)
        let tick = Int(elapsed/5)
        guard c.signature != signature || c.tick != tick else { return }
        let first = c.signature.isEmpty
        c.signature = signature; c.tick = tick
        view.removeOverlays(view.overlays)
        var points = (0...48).map { i in FlightMapGeometry.travel(from:start,bearing:heading,kilometers:(overview ? max(distance,kilometers) : kilometers)*Double(i)/48) }
        let line = MKGeodesicPolyline(coordinates:&points,count:points.count)
        view.addOverlay(line)
        if overview {
            view.setVisibleMapRect(line.boundingMapRect,edgePadding:NSEdgeInsets(top:24,left:24,bottom:24,right:24),animated:!first)
        } else {
            let camera = MKMapCamera(lookingAtCenter:position,fromDistance:20000,pitch:35,heading:heading)
            view.setCamera(camera,animated:!first && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        }
    }
    static func dismantleNSView(_ view:MKMapView,coordinator:Coordinator) {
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
            renderer.strokeColor = tint; renderer.lineWidth = 2
            return renderer
        }
    }
}
