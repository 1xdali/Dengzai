import subprocess,tempfile,json,queue,threading,pathlib,time

def start(name,root):
    p=subprocess.Popen([str(pathlib.Path('.build/plugins',name).resolve()),'--data-root',root],stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
    q=queue.Queue()
    def read():
        for line in p.stdout:
            try:q.put(json.loads(line))
            except Exception:q.put({'malformed':True})
    threading.Thread(target=read,daemon=True).start()
    return p,q

def until(q,predicate):
    deadline=time.monotonic()+12
    while time.monotonic()<deadline:
        item=q.get(timeout=max(.1,deadline-time.monotonic()))
        if predicate(item):return item
    raise RuntimeError('worker did not reach expected state')

def send(p,**kw):p.stdin.write(json.dumps(kw)+'\n');p.stdin.flush()
def stop(p):
    send(p,action='stop');p.wait(timeout=5)
    assert p.returncode==0

with tempfile.TemporaryDirectory(prefix='dengzai-worker-check-') as folder:
    p=None
    try:
        p,q=start('flight',folder)
        until(q,lambda s:not s['loading'])
        send(p,action='focus',number=31);send(p,action='rest',number=4);send(p,action='mode',value='scheduled')
        until(q,lambda s:s['ledger'].get('focusMinutes')==31 and s['ledger'].get('breakMinutes')==4 and s['ledger'].get('flightMode')=='scheduled')
        stop(p);p=None
        assert pathlib.Path(folder,'flights.json').exists()
        p,q=start('flight',folder)
        until(q,lambda s:not s['loading'] and s['ledger'].get('focusMinutes')==31 and s['ledger'].get('flightMode')=='scheduled')
        send(p,action='mode',value='automatic')
        until(q,lambda s:s['ledger'].get('flightMode')=='automatic')
        stop(p);p=None
        print('PASS: flight independent command handling, graceful save and restart')
    finally:
        if p and p.poll() is None:p.terminate();p.wait(timeout=3)

with tempfile.TemporaryDirectory(prefix='dengzai-snake-check-') as folder:
    p=None
    try:
        p,q=start('hissory',folder)
        s=until(q,lambda s:not s['loading'])
        assert s.get('history') is not None
        send(p,action='resting',flag=True)
        until(q,lambda s:s['mood']=='sleeping')
        stop(p);p=None
        assert pathlib.Path(folder,'daily-v1').exists()
        print('PASS: snake independent sampler, initial history, rest state and graceful save')
    finally:
        if p and p.poll() is None:p.terminate();p.wait(timeout=3)
