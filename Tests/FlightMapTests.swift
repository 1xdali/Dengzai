import Foundation
import MapKit
import SwiftUI

func testFlightMapGeometry() {
    let dalian = FlightMapGeometry.cityCenter(FlightCity.city("DLC"))
    XCTAssertTrue(abs(dalian.latitude-38.91)<0.001)
    let qingdao = FlightMapGeometry.cityCenter(FlightCity.city("TAO"))
    let arrival = FlightMapGeometry.travel(from:dalian,
        bearing:FlightMapGeometry.bearing(from:dalian,to:qingdao),
        kilometers:FlightCity.city("DLC").distance(to:.city("TAO")))
    XCTAssertTrue(abs(arrival.latitude-qingdao.latitude)<0.000001)
    XCTAssertTrue(abs(arrival.longitude-qingdao.longitude)<0.000001)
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

func testPunchedTicketMask() {
    let shape = PunchedTicketShape().path(in:CGRect(x:0,y:0,width:276,height:196))
    XCTAssertFalse(shape.contains(CGPoint(x:1,y:195),eoFill:true))
    XCTAssertFalse(shape.contains(CGPoint(x:275,y:195),eoFill:true))
    XCTAssertTrue(shape.contains(CGPoint(x:138,y:195),eoFill:true))
    XCTAssertTrue(shape.contains(CGPoint(x:1,y:180),eoFill:true))
    XCTAssertTrue(shape.contains(CGPoint(x:138,y:90),eoFill:true))
    let lower = FoldLineLowerShape().path(in:CGRect(x:0,y:0,width:276,height:86))
    XCTAssertFalse(lower.contains(CGPoint(x:1,y:1)))
    XCTAssertFalse(lower.contains(CGPoint(x:275,y:1)))
    XCTAssertTrue(lower.contains(CGPoint(x:1,y:85)))
}

func testFlightProgressStaysMoving() {
    let before = FlightMapGeometry.flownKilometers(seconds:3000,distance:590,duration:nil)
    let after = FlightMapGeometry.flownKilometers(seconds:3010,distance:590,duration:nil)
    XCTAssertGreaterThan(after,before)
    XCTAssertTrue(after < 590)
    XCTAssertEqual(FlightMapGeometry.flownKilometers(seconds:3600,distance:590,duration:3600),590)
    XCTAssertEqual(FlightMapGeometry.flownKilometers(seconds:0,distance:590,duration:nil),0)
}
