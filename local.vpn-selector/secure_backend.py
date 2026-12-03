#!/usr/bin/env python3
import argparse, json, os, re, subprocess, sys, tempfile, fcntl
from pathlib import Path
ROOT=Path.home()/'Development/omarchy-vpn-selector'
KEY=['application','omarchy-vpn-selector','provider','smartdns','credential','password']
PREFIX='SDP-'
LEGACY='SDP-AU-Sydney-UDP1194-SMART'

def run(args, **kw):
    p=subprocess.run(args, text=True, capture_output=True, timeout=kw.pop('timeout',75), **kw)
    if p.returncode: raise RuntimeError(f'{args[0]} failed: {p.stderr.strip()}')
    return p.stdout.strip()

def catalogue(root):
    result={}
    for p in sorted(root.glob('*/*.ovpn')):
        m=re.fullmatch(r'(.+)_(UDP|TCP)(\d+)(_SMART)?',p.stem)
        if not m: continue
        location,protocol,port,smart=m.groups()
        if p.parent.name!=f'{protocol}-{port}': continue
        sid=location+('_SMART' if smart else '')
        country,_,city=location.partition('-')
        item=result.setdefault(sid,dict(id=sid,country=country.replace('_',' '),city=re.sub(r'\d+$','',city or country).replace('_',' '),type='smartvpn' if smart else 'vpn',variants=[]))
        remote=next((line.split()[1] for line in p.read_text(errors='replace').splitlines() if line.startswith('remote ') and len(line.split())>=3),None)
        if remote: item['variants'].append(dict(protocol=protocol.lower(),port=int(port),host=remote,path=str(p.resolve())))
    return sorted(result.values(),key=lambda x:(x['country'],x['city'],x['id']))

def profiles(active=False):
    args=['nmcli','-t','--escape','no','-f','UUID,TYPE,NAME','connection','show']
    if active: args.append('--active')
    out=run(args)
    return [dict(uuid=u,name=n) for line in out.splitlines() if len(parts:=line.split(':',2))==3 for u,t,n in [parts] if t=='vpn' and (n==LEGACY or n.startswith('SDP-Managed-'))]

def status():
    active=profiles(True)
    return dict(status='connected' if active else 'disconnected',connections=active,ipv6_protected=False,warning='Consult privileged guard status for firewall protection')

def disconnect():
    for p in profiles(True): run(['nmcli','connection','down','uuid',p['uuid']])
    return status()

def connect(args, servers, prepare=None, finalize=None):
    if not re.fullmatch(r'[A-Za-z0-9_.@+-]+',args.username): raise ValueError('Unsupported username characters')
    s=next((x for x in servers if x['id']==args.server),None)
    if not s: raise ValueError('Unknown server ID')
    v=next((x for x in s['variants'] if x['protocol']==args.protocol and x['port']==args.port),None)
    if not v: raise ValueError('Unavailable protocol/port')
    password=run(['secret-tool','lookup',*KEY])
    if not password or '\n' in password: raise ValueError('Missing or invalid keyring password')
    name=f'SDP-Managed-{s["id"]}-{args.protocol.upper()}{args.port}'
    if s['id']=='Australia-Sydney_SMART' and args.protocol=='udp' and args.port==1194: name=LEGACY
    match=[p for p in profiles() if p['name']==name]
    if len(match)>1: raise RuntimeError('Duplicate profile names')
    if match: uuid=match[0]['uuid']
    else:
        before={p['uuid'] for p in profiles_all()}
        run(['nmcli','connection','import','type','openvpn','file',v['path']])
        new=[p for p in profiles_all() if p['uuid'] not in before and p['type']=='vpn']
        if len(new)!=1: raise RuntimeError('Could not uniquely identify imported VPN profile')
        uuid=new[0]['uuid']
        run(['nmcli','connection','modify','uuid',uuid,'connection.id',name,'connection.autoconnect','no'])
    run(['nmcli','connection','modify','uuid',uuid,'+vpn.data',f'username={args.username},password-flags=2'])
    if prepare:
        run(['nmcli','connection','modify','uuid',uuid,'ipv4.dns-priority','-100'])
        # Resolve before dropping the existing tunnel. Pin the chosen address for activation.
        import socket, ipaddress
        addresses=sorted({x[4][0] for x in socket.getaddrinfo(v['host'],None,socket.AF_INET) if ipaddress.IPv4Address(x[4][0]).is_global})
        if not addresses: raise RuntimeError('No public IPv4 endpoint found')
        endpoint=addresses[0]
        run(['nmcli','connection','modify','uuid',uuid,'+vpn.data',f'remote={endpoint}:{args.port}'])
        prepare(endpoint,args.protocol,str(args.port))
    else:
        run(['nmcli','connection','modify','uuid',uuid,'ipv4.dns-priority','0'])
        run(['nmcli','connection','modify','uuid',uuid,'+vpn.data',f'remote={v["host"]}:{args.port}'])
    disconnect()
    # Anonymous pipe: no password on disk or in command arguments.
    r,w=os.pipe()
    try:
        os.write(w,('vpn.secrets.password:'+password+'\n').encode()); os.close(w); w=None
        run(['nmcli','--wait','60','connection','up','uuid',uuid,'passwd-file',f'/proc/self/fd/{r}'],pass_fds=(r,))
    finally:
        os.close(r)
        if w is not None: os.close(w)
    if finalize: finalize()
    return status()

def profiles_all():
    return [dict(uuid=u,type=t,name=n) for line in run(['nmcli','-t','--escape','no','-f','UUID,TYPE,NAME','connection','show']).splitlines() if len(parts:=line.split(':',2))==3 for u,t,n in [parts]]

def main():
    p=argparse.ArgumentParser(); p.add_argument('--profiles',type=Path,default=ROOT/'profiles'); sub=p.add_subparsers(dest='cmd',required=True)
    for c in ['servers','status','disconnect','ip','diagnostics']: sub.add_parser(c)
    for c in ['connect','switch']:
        q=sub.add_parser(c); q.add_argument('server'); q.add_argument('--username',required=True); q.add_argument('--protocol',choices=['udp','tcp'],default='udp'); q.add_argument('--port',type=int,default=1194)
    a=p.parse_args()
    try:
        if a.cmd=='servers': result=catalogue(a.profiles)
        elif a.cmd=='status': result=status()
        elif a.cmd=='ip': result={'ipv4':run(['curl','-4','-fsS','--max-time','15','https://api.ipify.org'])}
        elif a.cmd=='diagnostics': result={'status':status(),'ipv4_routes':run(['ip','-4','route']),'ipv6_routes':run(['ip','-6','route']),'dns':run(['resolvectl','status'])}
        else:
            runtime=Path(os.environ['XDG_RUNTIME_DIR']); lock=runtime/'omarchy-vpn-selector.lock'
            with lock.open('a') as f:
                fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)
                result=disconnect() if a.cmd=='disconnect' else connect(a,catalogue(a.profiles))
        print(json.dumps(result,indent=2)); return 0
    except Exception as e:
        print(json.dumps({'status':'error','error':str(e)})); return 1
if __name__=='__main__': sys.exit(main())
