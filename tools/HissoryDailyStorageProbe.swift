import AppKit
@main struct HissoryDailyStorageProbe {
 @MainActor static func main() throws {
  _=NSApplication.shared
  let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
  defer { try? FileManager.default.removeItem(at:folder) }
  let legacy=folder.appendingPathComponent("legacy.json"),destination=folder.appendingPathComponent("records")
  let midnight=Calendar.current.startOfDay(for:Date())
  let historical=HissorySession(app:"Old",bundle:"old",start:midnight.addingTimeInterval(-172800+10),end:midnight.addingTimeInterval(-172800+70))
  let original=try JSONEncoder().encode([historical]);try original.write(to:legacy)
  let tracker=HissoryTracker(directory:destination,legacyFile:legacy)
  tracker.finishHistoryLoad()
  precondition(tracker.storageError == nil)
  precondition(tracker.sessions(on:historical.start).count==1)
  let files=try FileManager.default.contentsOfDirectory(at:destination.appendingPathComponent("days"),includingPropertiesForKeys:nil)
  let oldFile=files[0],oldData=try Data(contentsOf:oldFile)
  tracker.recordForeground(at:midnight.addingTimeInterval(-2),app:"A",bundle:"a",idleSeconds:0)
  tracker.recordForeground(at:midnight.addingTimeInterval(2),app:"B",bundle:"b",idleSeconds:0)
  tracker.recordForeground(at:midnight.addingTimeInterval(4),app:"B",bundle:"b",idleSeconds:0)
  tracker.save();tracker.stop()
  let restored=HissoryTracker(directory:destination,legacyFile:legacy)
  restored.finishHistoryLoad()
  precondition(restored.storageError == nil)
  precondition(tryData(oldFile)==oldData,"Unchanged history must not be rewritten")
  precondition(tryData(legacy)==original,"Migration must retain original")
  precondition(restored.sessions(on:midnight).reduce(0) { $0+$1.duration }==4)
  restored.day=midnight
  precondition(restored.total==4)
  precondition(restored.totals.reduce(0) { $0+$1.1 }==restored.total)
  precondition(Set(restored.sessions.map(\.id)).count==restored.sessions.count)
  print("PASS: migration, source preservation, unchanged-day files, midnight split, incremental totals and reload without duplicates")
 }
 static func tryData(_ url:URL)->Data { try! Data(contentsOf:url) }
}
