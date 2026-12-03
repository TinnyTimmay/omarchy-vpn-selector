import json, os, re, subprocess, sys, tempfile, fcntl
from types import SimpleNamespace
import secure_backend as secure
from pathlib import Path
base=Path.home()/ 'Development/omarchy-vpn-selector'
path=Path(os.environ.get('XDG_CONFIG_HOME',str(Path.home()/'.config')))/'omarchy-vpn-selector/settings.json'
def backend(*args):
    p=subprocess.run([sys.executable,str(Path(__file__).with_name('secure_backend.py')),*args],capture_output=True,text=True,timeout=90)
    result=json.loads(p.stdout)
    if p.returncode: raise RuntimeError(result.get('error','Backend failed'))
    return result
def settings():
    return dict(username='',protocol='udp',port=1194,favourites=[],last_server='',sort_mode='country',bar_mode='text',kill_mode='manual') | (json.loads(path.read_text()) if path.exists() else {})
def save(c):
    path.parent.mkdir(mode=0o700,parents=True,exist_ok=True)
    with tempfile.NamedTemporaryFile(mode='w',dir=path.parent,delete=False) as f:
        json.dump(c,f); tmp=f.name
    os.replace(tmp,path)
    return c
def guard(op='status',*args):
    p=subprocess.run(['sudo','-n','/usr/local/libexec/omarchy-vpn-guard',op,*args],capture_output=True,text=True,timeout=40)
    if p.returncode: raise RuntimeError(p.stdout.strip() or p.stderr.strip() or 'Guard unavailable')
    return json.loads(p.stdout)
def main():
    op,*args=sys.argv[1:]; c=settings()
    if op=='servers': return dict(servers=backend('servers'),config=c)
    if op=='settings':
        username,protocol,port,favs=args
        if not re.fullmatch(r'[A-Za-z0-9_.@+-]+',username): raise ValueError('Invalid VPN username')
        if protocol not in ('udp','tcp') or int(port) not in (1194,1195,443,444,53,54,80,81): raise ValueError('Invalid connection settings')
        favourites=json.loads(favs)
        if not isinstance(favourites,list) or not all(isinstance(x,str) for x in favourites): raise ValueError('Invalid favourites')
        c.update(username=username,protocol=protocol,port=int(port),favourites=favourites)
        return save(c)
    if op=='preferences':
        sort_mode,bar_mode=args
        if sort_mode not in ('country','city') or bar_mode not in ('text','flag','shield'): raise ValueError('Invalid display preferences')
        c.update(sort_mode=sort_mode,bar_mode=bar_mode)
        return save(c)
    if op=='kill_mode':
        mode,=args
        if mode not in ('manual','automatic'): raise ValueError('Invalid protection mode')
        if mode=='automatic' and backend('status')['status']=='connected' and not guard()['armed']: guard('arm')
        c['kill_mode']=mode
        return save(c)
    if op in ('arm','disarm'): return guard(op)
    if op=='ipv6':
        action,=args
        if action not in ('enable','disable'): raise ValueError('Invalid IPv6 operation')
        return guard('ipv6-'+action)
    if op=='connect':
        if c['kill_mode']=='automatic':
            runtime=Path(os.environ['XDG_RUNTIME_DIR'])
            with (runtime/'omarchy-vpn-selector.lock').open('a') as f:
                fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)
                result=secure.connect(SimpleNamespace(server=args[0],username=c['username'],protocol=c['protocol'],port=c['port']),secure.catalogue(base/'profiles'),lambda *a:guard('prepare',*a),lambda:guard('arm'))
        else:
            if guard()['armed']: raise RuntimeError('Guard armed: disarm before switching in Manual mode')
            # Use bundled backend to restore hostname if automatic mode pinned this profile.
            runtime=Path(os.environ['XDG_RUNTIME_DIR'])
            with (runtime/'omarchy-vpn-selector.lock').open('a') as f:
                fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)
                result=secure.connect(SimpleNamespace(server=args[0],username=c['username'],protocol=c['protocol'],port=c['port']),secure.catalogue(base/'profiles'))
        if result.get('status')=='connected':
            c['last_server']=args[0]; save(c)
        result['kill_switch_armed']=guard()['armed']
        result['guard_active']=guard()['ipv6_guard_present']
        return result
    if op=='diagnostics':
        d=backend('diagnostics')
        active=guard()['ipv6_guard_present']
        summary=['VPN: '+d['status']['status'], 'IPv6 guard table: '+('present (packet test still required)' if active else 'inactive'), 'IPv4 session guard: '+('armed' if guard()['armed'] else 'off'), 'Local DNS configuration (not a leak test):', d['dns'], 'IPv4 routes:', d['ipv4_routes'], 'IPv6 routes:', d['ipv6_routes']]
        return dict(summary='\n'.join(summary), **d)
    if op in ('status','disconnect','ip'):
        result=backend(op)
        if op == 'disconnect': guard('disarm')
        if op != 'ip':
            result['kill_switch_armed']=guard()['armed']
            result['guard_active']=guard()['ipv6_guard_present']
        return result
    raise ValueError('Unknown operation')
if __name__=='__main__':
    try:
        with (Path(os.environ['XDG_RUNTIME_DIR'])/'omarchy-vpn-ui.lock').open('a') as f:
            fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)
            print(json.dumps(main()))
    except Exception as e: print(json.dumps({'error':str(e)})); sys.exit(1)
