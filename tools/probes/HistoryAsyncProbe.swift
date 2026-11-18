import AppKit
@main struct HistoryAsyncProbe {
 @MainActor static func main() throws {
  _=NSApplication.shared
  let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
  defer { try? FileManager.default.removeItem(at:folder) }
  let old=Date().addingTimeInterval(-172800)
  let history=(0..<10000).map { i in HissorySession(app:"Old",bundle:"old",start:old.addingTimeInterval(Double(i)),end:old.addingTimeInterval(Double(i+1))) }
  let legacy=folder.appendingPathComponent("legacy.json")
  try JSONEncoder().encode(history).write(to:legacy)
  let started=ProcessInfo.processInfo.systemUptime
  let tracker=HissoryTracker(directory:folder.appendingPathComponent("usage"),legacyFile:legacy)
  precondition(tracker.isLoading)
  print("Usage constructor ms:",(ProcessInfo.processInfo.systemUptime-started)*1000)
  let now=Date()
  tracker.recordForeground(at:now,app:"New",bundle:"new",idleSeconds:0)
  tracker.recordForeground(at:now.addingTimeInterval(2),app:"New",bundle:"new",idleSeconds:0)
  tracker.save()
  let deadline=Date().addingTimeInterval(15)
  var turns=0
  while tracker.isLoading && Date()<deadline { RunLoop.main.run(until:Date().addingTimeInterval(0.01));turns += 1 }
  precondition(!tracker.isLoading && tracker.storageError == nil)
  precondition(turns > 0 && tracker.sessions.count==10001)
  precondition(tracker.total==2)
  tracker.stop()
  let restored=HissoryTracker(directory:folder.appendingPathComponent("usage"),legacyFile:legacy)
  restored.finishHistoryLoad()
  precondition(restored.sessions.count==10001)
  // Stop before completion must drain loading and preserve queued user settings.
  let flights=folder.appendingPathComponent("flights")
  try FileManager.default.createDirectory(at:flights,withIntermediateDirectories:true)
  var ledger=FlightLedger();ledger.recover();ledger.chooseStartingCity("NRT")
  try JSONEncoder().encode(ledger).write(to:flights.appendingPathComponent("flights.json"))
  let store=FlightStore(directory:flights)
  precondition(store.isLoading)
  store.setFocusMinutes(75)
  store.stop()
  let loaded=try JSONDecoder().decode(FlightLedger.self,from:Data(contentsOf:flights.appendingPathComponent("flights.json")))
  precondition(loaded.startingCityID=="NRT" && loaded.configuredFocus==75)
  let bad=folder.appendingPathComponent("bad")
  try FileManager.default.createDirectory(at:bad,withIntermediateDirectories:true)
  let corrupt=Data("invalid history".utf8)
  try corrupt.write(to:bad.appendingPathComponent("flights.json"))
  let failed=FlightStore(directory:bad);failed.stop()
  precondition(failed.storageError != nil)
  precondition(tryData(bad.appendingPathComponent("flights.json"))==corrupt)
  print("PASS: async main-loop completion, migration/indexing, concurrent sampling merge, early termination, queued flight edits and corrupt-source preservation")
 }
 static func tryData(_ url:URL)->Data { try! Data(contentsOf:url) }
}
