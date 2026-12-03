import importlib.machinery, importlib.util, unittest, sys
from unittest.mock import patch
from pathlib import Path
from types import SimpleNamespace
loader=importlib.machinery.SourceFileLoader('guard','vpn-guard'); spec=importlib.util.spec_from_loader(loader.name,loader); g=importlib.util.module_from_spec(spec); loader.exec_module(g)
sys.path.insert(0,str(Path('local.vpn-selector').resolve()))
import secure_backend as b
class Tests(unittest.TestCase):
 def test_atomic_transition(self):
  with patch.object(g,'armed',return_value=True),patch.object(g.subprocess,'run') as run:
   g.apply('wlan0','192.168.50.0/24','93.184.216.34','udp',1194)
   rules=run.call_args.kwargs['input']; self.assertTrue(rules.startswith('delete table inet')); self.assertNotIn('oifname "tun0"',rules); self.assertEqual(run.call_count,2)
 def test_reject_invalid_endpoint(self):
  for ip,proto,port in [('127.0.0.1','udp','1194'),('93.184.216.34','bad','1194'),('93.184.216.34','udp','22')]:
   with self.assertRaises(ValueError): g.prepare(ip,proto,port)
 def test_tunnel_rules(self):
  with patch.object(g,'armed',return_value=False),patch.object(g.subprocess,'run') as run:
   g.apply('wlan0','192.168.50.0/24','93.184.216.34','udp',1194,'tun0')
   rules=run.call_args.kwargs['input']; self.assertIn('oifname "tun0" accept',rules); self.assertLess(rules.index('dport { 53, 853 }'),rules.index('ip daddr 192.168.50.0/24'))
 def test_connection_order(self):
  import socket
  events=[]
  def run(a,**kw):
   if a[0]=='secret-tool': return 'test-password'
   if 'up' in a: events.append('up')
   return ''
  args=SimpleNamespace(username='user',server='Australia-Sydney_SMART',protocol='udp',port=1194)
  servers=[dict(id=args.server,variants=[dict(protocol='udp',port=1194,host='test.example',path='/unused')])]
  with patch.object(b,'run',side_effect=run),patch.object(b,'profiles',return_value=[dict(uuid='uuid',name=b.LEGACY)]),patch.object(b,'disconnect',side_effect=lambda:events.append('down')),patch.object(b,'status',return_value={'status':'connected'}),patch.object(socket,'getaddrinfo',return_value=[(0,0,0,'',('93.184.216.34',0))]):
   b.connect(args,servers,lambda *a:events.append('prepare'),lambda:events.append('finalize'))
  self.assertEqual(events,['prepare','down','up','finalize'])
if __name__=='__main__': unittest.main()
