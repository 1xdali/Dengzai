import Foundation

final class FeatureSessionTests:XCTestCase {
 @MainActor func testQueuedCommandsAndGracefulUninstall() async throws {
  let root=FileManager.default.temporaryDirectory.appendingPathComponent("plugin-session-"+UUID().uuidString)
  try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
  defer { try? FileManager.default.removeItem(at:root) }
  let script=Data("#!/bin/sh\nwhile IFS= read -r line; do\n case \"$line\" in *disconnect*) exit 0;; esac\n printf '%s\\n' \"$line\"\ndone\n".utf8)
  let package=try JSONEncoder().encode(PluginPackage(id:"flight",version:"1",api:1,executable:script))
  let source=root.appendingPathComponent("fixture.dzplugin");try package.write(to:source)
  let item=PluginListing(id:"flight",name:"fixture",summary:"",version:"1",url:source,sha256:PluginFiles.digest(package))
  let manager=PluginManager(root:root.appendingPathComponent("installed"),catalog:[item])
  await manager.install(item)
  XCTAssertTrue(manager.installed.contains("flight"))
  let session=FeaturePluginSession(manager:manager)
  var received:[String]=[]
  session.start(id:"flight",as:FeatureCommand.self) { state in received.append(state.action) }
  let expected=(0..<12).map { "queued-\($0)" }
  for action in expected { session.send(FeatureCommand(action:action)) }
  session.send(FeatureCommand(action:"disconnect"))
  for _ in 0..<100 { if session.canStart {break};try await Task.sleep(nanoseconds:20_000_000) }
  XCTAssertEqual(received,expected)
  XCTAssertTrue(session.canStart)
  session.start(id:"flight",as:FeatureCommand.self) { state in received.append(state.action) }
  session.send(FeatureCommand(action:"mode"))
  for _ in 0..<100 { if received.last == "mode" {break};try await Task.sleep(nanoseconds:20_000_000) }
  XCTAssertEqual(received.last,"mode")
  manager.registerRemoval(for: item.id) { try await session.stop() }
  await manager.uninstall("flight")
  XCTAssertFalse(manager.installed.contains("flight"))
 }
}
