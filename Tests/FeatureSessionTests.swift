import Foundation

final class FeatureSessionTests:XCTestCase {
 @MainActor func testQueuedCommandsAndGracefulUninstall() async throws {
  let root=FileManager.default.temporaryDirectory.appendingPathComponent("plugin-session-"+UUID().uuidString)
  try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
  defer { try? FileManager.default.removeItem(at:root) }
  let script=Data("""
  #!/bin/sh
  while IFS= read -r line; do
   case "$line" in *disconnect*) exit 0;; esac
   printf '%s\\n' "$line"
   case "$line" in *pause-reading*) sleep 1;; esac
  done

  """.utf8)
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
  session.send(FeatureCommand(action:"after-disconnect", value:String(repeating:"x",count:256*1024)))
  for _ in 0..<100 { if session.canStart {break};try await Task.sleep(nanoseconds:20_000_000) }
  XCTAssertEqual(received,expected)
  XCTAssertTrue(session.canStart)
  session.start(id:"flight",as:FeatureCommand.self) { state in received.append(state.action) }
  session.send(FeatureCommand(action:"mode"))
  for _ in 0..<100 { if received.last == "mode" {break};try await Task.sleep(nanoseconds:20_000_000) }
  XCTAssertEqual(received.last,"mode")
  session.send(FeatureCommand(action:"pause-reading"))
  for _ in 0..<100 { if received.last == "pause-reading" {break};try await Task.sleep(nanoseconds:20_000_000) }
  XCTAssertEqual(received.last,"pause-reading")
  // The child is no longer reading and this line exceeds the pipe's capacity.
  let largeCommand = FeatureCommand(action:"after-pause", value:String(repeating:"x",count:256*1024))
  let started = ProcessInfo.processInfo.systemUptime
  session.send(largeCommand)
  XCTAssertTrue(ProcessInfo.processInfo.systemUptime - started < 0.5)
  for _ in 0..<150 { if received.last == "after-pause" {break};try await Task.sleep(nanoseconds:20_000_000) }
  XCTAssertEqual(received.last,"after-pause")
  manager.registerRemoval(for: item.id) { try await session.stop() }
  await manager.uninstall("flight")
  XCTAssertFalse(manager.installed.contains("flight"))
 }
}
