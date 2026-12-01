import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import unittest
from unittest.mock import patch

PLUGIN = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('backend', PLUGIN / 'backend.py')
backend = importlib.util.module_from_spec(spec)
spec.loader.exec_module(backend)


class BackendTests(unittest.TestCase):
    def test_exact_status_not_connected_is_not_connected(self):
        self.assertEqual(backend.normalize_state('NotConnected'), 'disconnected')
        self.assertEqual(backend.normalize_state('Connected'), 'connected')
        self.assertEqual(backend.normalize_state('WaitingForIdentity'), 'waiting')
        self.assertEqual(backend.normalize_state('SomethingNew'), 'unknown')

    def test_profiles_merge_with_aws_connection_status(self):
        with patch.object(backend, 'run_json', side_effect=[
            [{'profile-name': 'work'}, {'profile-name': 'other'}],
            [{'profile-name': 'work', 'connection-status': 'Connected'}]
        ]):
            status = backend.status()
        self.assertTrue(status['connected'])
        self.assertEqual(status['profiles'], [
            {'name': 'work', 'state': 'connected'},
            {'name': 'other', 'state': 'disconnected'}])

    def test_authentication_state_is_preserved(self):
        with patch.object(backend, 'run_json', side_effect=[
            [{'profile-name': 'work'}],
            [{'profile-name': 'work', 'connection-status': 'WaitingForIdentity'}]
        ]):
            status = backend.status()
        self.assertFalse(status['connected'])
        self.assertEqual(status['profiles'][0]['state'], 'waiting')

    def test_unknown_profile_cannot_change_connection(self):
        with patch.object(sys, 'argv', ['backend.py', 'disconnect', 'unknown']), \
             patch.object(backend, 'status', return_value={'profiles': [{'name': 'work'}]}), \
             patch.object(backend, 'run_json') as run:
            with self.assertRaises(RuntimeError):
                backend.main()
            run.assert_not_called()

    def test_profile_argument_is_literal(self):
        name = 'work; $(touch /tmp/should-never-exist) <img src="https://example.invalid">'
        with patch.object(sys, 'argv', ['backend.py', 'connect', name]), \
             patch.object(backend, 'status', return_value={'profiles': [{'name': name}]}), \
             patch.object(backend, 'run_json', return_value={}) as run:
            self.assertTrue(backend.main()['ok'])
            run.assert_called_once_with(['connect', '--profile-name', name], timeout=180)

    def test_markup_can_only_reach_plain_text(self):
        # All Text nodes explicitly opt out of QML AutoText. Shared tooltip
        # and button labels receive only fixed strings from our own catalog.
        qml = (PLUGIN / 'Panel.qml').read_text()
        import re
        for node in re.findall(r'(?m)^\s*Text \{(.*?)(?=\n\s*\})', qml, re.S):
            self.assertIn('textFormat: Text.PlainText', node)
        self.assertIn('tooltipText: "AWS VPN"', qml)
        for node in re.findall(r'(?m)^\s*Button \{(.*?)(?=\n\s*\})', qml, re.S):
            self.assertNotIn('text: modelData.name', node)

    def test_cli_errors_do_not_surface_sensitive_stderr(self):
        with patch.object(backend, 'cli_path', return_value='/opt/awsvpnclient/aws-vpn-client'), \
             patch.object(subprocess, 'run', return_value=subprocess.CompletedProcess([], 1)) as run:
            with self.assertRaisesRegex(RuntimeError, '^command$'):
                backend.run_json(['list-profiles'])
            self.assertEqual(run.call_args.kwargs['stderr'], subprocess.DEVNULL)
            self.assertNotIn('shell', run.call_args.kwargs)


if __name__ == '__main__':
    unittest.main()
