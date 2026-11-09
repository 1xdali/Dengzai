import Foundation
import MapKit

func testFlightMapGeometry() {
    let dalian = FlightMapGeometry.airport(FlightCity.city("DLC"))
    XCTAssertTrue(abs(dalian.latitude-38.965)<0.001)
    let qingdao = FlightMapGeometry.airport(FlightCity.city("TAO"))
    let bearing = FlightMapGeometry.bearing(from:dalian,to:qingdao)
    XCTAssertTrue(bearing>180 && bearing<210)
    let same = FlightMapGeometry.travel(from:dalian,bearing:bearing,kilometers:0)
    XCTAssertTrue(abs(same.latitude-dalian.latitude)<0.00001)
    let moved = FlightMapGeometry.travel(from:dalian,bearing:bearing,kilometers:100)
    let distance = CLLocation(latitude:dalian.latitude,longitude:dalian.longitude).distance(from:CLLocation(latitude:moved.latitude,longitude:moved.longitude))/1000
    XCTAssertTrue(abs(distance-100)<0.5)
    let across = FlightMapGeometry.travel(from:CLLocationCoordinate2D(latitude:35,longitude:179),bearing:90,kilometers:1000)
    XCTAssertTrue(across.longitude >= -180 && across.longitude <= 180)
    XCTAssertTrue(across.latitude.isFinite)
}
