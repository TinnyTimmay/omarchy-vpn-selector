import unittest
from unittest.mock import patch
import test_alpha4 as base
class RC(unittest.TestCase):
 def test_table_names(self):
  with patch.object(base.g,'nft',return_value='{"nftables":[{"table":{"family":"inet","name":"omarchy_vpn_guard"}}]}'):
   self.assertTrue(base.g.table_present('omarchy_vpn_guard'))
   self.assertFalse(base.g.armed())
 def test_ipv6_operation(self):
  with patch.object(base.g.sys,'argv',['vpn-guard','ipv6-disable']),patch('builtins.open',unittest.mock.mock_open()),patch.object(base.g.fcntl,'flock'),patch.object(base.g,'run') as run,patch.object(base.g,'armed',return_value=False),patch.object(base.g,'table_present',return_value=False):
   self.assertEqual(base.g.main(),{'armed':False,'ipv6_guard_present':False})
   run.assert_called_once_with('/usr/bin/systemctl','disable','--now','omarchy-vpn-ipv6-guard.service')
