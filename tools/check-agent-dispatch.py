#!/usr/bin/env python3
"""Native AX integration check against our offscreen fixture; never sends to a real AI app."""
import json, os, signal, subprocess, time
from pathlib import Path
root=Path(__file__).resolve().parent.parent
os.chdir(root)
app=root/'.build/DispatchFixture.app'
(app/'Contents/MacOS').mkdir(parents=True,exist_ok=True)
(app/'Contents/Info.plist').write_text('''<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>local.dengzai.dispatch-fixture</string><key>CFBundleExecutable</key><string>Fixture</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>''')
subprocess.run(['swiftc','-parse-as-library','tools/probes/AgentDispatchFixture.swift','-o',str(app/'Contents/MacOS/Fixture')],check=True)
labels=root/'.build/dispatch-submit-labels.swift'
labels.write_text('import Foundation\n@main struct Check {\n static func main() {\n  let labels=AgentDispatchSubmitLabels.accepted(bundleID:"com.openai.codex")\n  precondition(labels.contains("引导") && labels.contains("排队") && labels.contains("Send"))\n  precondition(labels.isDisjoint(with:AgentDispatchSubmitLabels.stop))\n  precondition(!AgentDispatchSubmitLabels.accepted(bundleID:"other.app").contains("引导"))\n }\n}\n')
subprocess.run(['swiftc','-parse-as-library','Sources/Plugins/AgentDispatchProtocol.swift',str(labels),'-o',str(root/'.build/dispatch-submit-labels')],check=True)
subprocess.run([str(root/'.build/dispatch-submit-labels')],check=True)
result=Path('/tmp/dengzai-dispatch-fixture-result')
def check(args):
    subprocess.run(['open','-g','-n',str(app),'--args',*args],check=True)
    time.sleep(1)
    lines=subprocess.check_output(['ps','-axo','pid=,comm='],text=True).splitlines()
    pid=next(int(x.split()[0]) for x in lines if '/DispatchFixture.app/Contents/MacOS/Fixture' in x)
    try:
        target=dict(id='fixture',name='fixture',bundleID='local.dengzai.dispatch-fixture',enabled=True,windowTitle='Dengzai Dispatch Fixture',inputHint='',sendTitle='Send')
        def run(action,text=''):
            p=subprocess.run([os.environ.get('DENGZAI_DISPATCH_WORKER','.build/plugins/agent-dispatch')],input=json.dumps(dict(action=action,pid=pid,target=target,text=text,focused=False,prefilled=False))+'\n',capture_output=True,text=True,timeout=20,check=True)
            return json.loads(p.stdout)
        inspect=run('inspect')
        assert inspect['windows'],inspect
        target['windowTitle']='Wrong Window'
        assert not run('send','must not send')['submitted']
        assert not result.exists()
        target['windowTitle']='Dengzai Dispatch Fixture'
        reply=run('send','灯仔 synthetic test 你好')
        if '--draft' in args or '--stop' in args:
            assert not reply['submitted'] and not reply['uncertain'] and not result.exists(),reply
        elif '--keep' in args:
            assert not reply['submitted'] and reply['uncertain'],reply
            assert result.read_text()=='灯仔 synthetic test 你好'
        else:
            assert reply['submitted'] and not reply['uncertain'],reply
            assert result.read_text()=='灯仔 synthetic test 你好'
            target['sendTitle']='Wrong button'
            assert run('send','stale label fallback')['submitted']
            assert result.read_text()=='stale label fallback'
    finally:
        os.kill(pid,signal.SIGTERM)
        time.sleep(.2)
        result.unlink(missing_ok=True)
assert not result.exists(),'Fixture result already exists; refusing to overwrite it'
for args in ([],['--draft'],['--keep'],['--queue'],['--stop']):check(args)
print('PASS: native background write/press, submission evidence, wrong-window refusal, queue alongside stop, stop-only refusal, stale-label fallback, existing-draft protection, ambiguous result')
