import subprocess,tempfile,json,queue,threading,pathlib,time,uuid

def start(name,root):
    p=subprocess.Popen([str(pathlib.Path('.build/plugins',name).resolve()),'--data-root',root],stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
    q=queue.Queue()
    def read():
        for line in p.stdout:
            try:q.put(dict(json.loads(line),wireBytes=len(line.encode('utf-8'))))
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
        send(p,action='mode',value='scheduled')
        state=until(q,lambda s:not s['loading'])
        assert 'ledger' not in state and 'mood' in state
        stop(p);p=None
        assert pathlib.Path(folder,'daily-v1').exists()
        print('PASS: snake independent sampler, initial history, ignores flight commands, and graceful save')
    finally:
        if p and p.poll() is None:p.terminate();p.wait(timeout=3)

with tempfile.TemporaryDirectory(prefix='dengzai-flight-ipc-') as folder:
    p=None
    try:
        now=time.time()-978307200
        origin={'id':'DLC','name':'大连','latitude':38.91,'longitude':121.61}
        destination={'id':'TAO','name':'青岛','latitude':36.07,'longitude':120.38}
        tickets=[dict(id=str(uuid.uuid4()).upper(),origin=origin,destination=destination,
                      startedAt=now-2400*index-1800,endedAt=now-2400*index,focusedSeconds=1800)
                 for index in range(1000,0,-1)]
        cycle=dict(origin=origin,startedAt=now-1800,lastSeen=now,wasAvailable=False,workSeconds=1800,
                   restSeconds=0,workGoal=1800,restGoal=180,resting=False,phase='awaitingActivity')
        archive=pathlib.Path(folder,'flights.json')
        archive.write_text(json.dumps(dict(startingCityID='DLC',settingsVersion=1,flightMode='scheduled',tickets=tickets,cycle=cycle)))
        p,q=start('flight',folder)
        initial=until(q,lambda s:not s['loading'])
        assert 'ticketOffset' not in initial and initial['ledger']['tickets']==tickets
        heartbeat=until(q,lambda s:s.get('ticketOffset')==len(tickets))
        assert heartbeat['ledger']['tickets']==[]
        heartbeat_bytes=heartbeat['wireBytes']
        assert heartbeat_bytes<1024
        send(p,action='mode',value='automatic')
        delta=until(q,lambda s:s['ledger'].get('flightMode')=='automatic')
        assert delta['ticketOffset']==len(tickets) and len(delta['ledger']['tickets'])==1
        issued=delta['ledger']['tickets'][0]
        send(p,action='ticket-history')
        resync=until(q,lambda s:'ticketOffset' not in s)
        assert resync['ledger']['tickets']==tickets+[issued]
        stop(p);p=None
        assert json.loads(archive.read_text())['tickets']==tickets+[issued]
        p,q=start('flight',folder)
        restarted=until(q,lambda s:not s['loading'])
        assert 'ticketOffset' not in restarted and restarted['ledger']['tickets']==tickets+[issued]
        stop(p);p=None
        print(f'PASS: flight history once, {heartbeat_bytes} byte steady snapshot for {len(tickets)} tickets, one-ticket delta, resync and full restart')
    finally:
        if p and p.poll() is None:p.terminate();p.wait(timeout=3)
