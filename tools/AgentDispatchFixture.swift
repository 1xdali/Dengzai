import AppKit
@main final class Fixture:NSObject,NSApplicationDelegate {
 let window=NSWindow(contentRect:NSRect(x:-10000,y:-10000,width:400,height:200),styleMask:[.titled],backing:.buffered,defer:false)
 let input=NSTextView(frame:NSRect(x:10,y:60,width:370,height:120))
 static func main(){let app=NSApplication.shared;let delegate=Fixture();app.delegate=delegate;app.setActivationPolicy(.accessory);app.run()}
 func applicationDidFinishLaunching(_ n:Notification){
  window.title="Dengzai Dispatch Fixture";window.contentView?.addSubview(input)
  if CommandLine.arguments.contains("--draft") {input.string="existing draft"}
  let title=CommandLine.arguments.contains("--queue") ? "Queue message" : CommandLine.arguments.contains("--stop") ? "Stop" : "Send"
  let button=NSButton(title:title,target:self,action:#selector(send));button.frame=NSRect(x:10,y:10,width:80,height:30);window.contentView?.addSubview(button)
  if CommandLine.arguments.contains("--queue") {
   let stop=NSButton(title:"Stop",target:self,action:#selector(stopped));stop.frame=NSRect(x:110,y:10,width:80,height:30);window.contentView?.addSubview(stop)
  }
  window.orderBack(nil)
 }
 @objc func stopped(){try? "STOP PRESSED".write(toFile:"/tmp/dengzai-dispatch-fixture-result",atomically:true,encoding:.utf8)}
 @objc func send(){try? input.string.write(toFile:"/tmp/dengzai-dispatch-fixture-result",atomically:true,encoding:.utf8);if !CommandLine.arguments.contains("--keep") {input.string=""}}
}
