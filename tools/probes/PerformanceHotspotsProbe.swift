import AppKit

@main struct PerformanceHotspotsProbe {
 @MainActor static func main() {
  _=NSApplication.shared
  let start=Date(timeIntervalSince1970:0)
  let sessions=(0..<5000).map { i in HissorySession(app:"App",bundle:"app.\(i%12)",start:start.addingTimeInterval(Double(i*10)),end:start.addingTimeInterval(Double(i*10+10))) }
  let colors=HissoryAppColors()
  let rows=Array(sessions.suffix(80))
  func measure(_ action:()->Void)->Double { let began=ProcessInfo.processInfo.systemUptime;action();return (ProcessInfo.processInfo.systemUptime-began)*1000 }
  var oldValues:[UInt]=[],newValues:[UInt]=[]
  let old=measure { for row in rows { oldValues.append(colors.resolved(sessions)[row.id]!) } }
  let new=measure { let palette=colors.resolved(sessions);for row in rows { newValues.append(palette[row.id]!) } }
  precondition(oldValues==newValues)
  print(String(format:"Hissory 5,000 sessions / 80 row colors: repeated resolution %.2f ms; shared snapshot %.2f ms",old,new))
  for size in [CGSize(width:16,height:16),CGSize(width:28,height:56)] {
   let elapsed=measure { for i in 0..<96 { _=HissoryNotchAnimationView.frame(size:size,density:2,color:.white,phase:Double(i)/96,lap:42,scale:size.width == 16 ? 0.65 : 1,wideLoop:size.width == 16) } }
   print(String(format:"Snake %@: 96-frame lap preparation %.2f ms",NSStringFromSize(size),elapsed))
  }
 }
}
