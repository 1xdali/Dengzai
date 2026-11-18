import Foundation
@main struct HissoryBoardPerformanceProbe {
 static func main() {
  let start=Date(timeIntervalSince1970:0)
  let sessions=(0..<5000).map { index in
   HissorySession(app:"App",bundle:"test.app",start:start.addingTimeInterval(Double(index*10)),end:start.addingTimeInterval(Double((index+1)*10)))
  }
  let total=sessions.reduce(0) { $0+$1.duration },capacity=max(28800,total*1.15)
  let count=min(80,Int(ceil(total/capacity*80)))
  let owners=hissoryCellOwners(sessions:sessions,total:total,capacity:capacity,count:count,boardCount:80)
  for cell in 0..<count {
   let target=min(total,(Double(cell)+0.5)/80*capacity)
   var elapsed=0.0
   let expected=sessions.first { elapsed += $0.duration; return elapsed >= target }
   precondition(owners[cell]?.id == expected?.id)
  }
  precondition(hissoryCellOwners(sessions:[],total:0,capacity:28800,count:0,boardCount:80).isEmpty)
  let began=Date()
  for _ in 0..<1000 { _=hissoryCellOwners(sessions:sessions,total:total,capacity:capacity,count:count,boardCount:80) }
  print("PASS: 5,000-session cell ownership matches previous mapping; 1,000 passes: \(Date().timeIntervalSince(began))s")
 }
}
