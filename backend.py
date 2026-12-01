#!/usr/bin/env python3
"""Bounded JSON adapter for the official local AWS Client VPN CLI.

No credentials, SAML messages, or endpoints are logged or stored by the widget.
Only the official CLI initiates authentication or changes VPN connections.
"""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

LIMIT = 1024 * 1024


def cli_path():
    for candidate in (shutil.which('aws-vpn-client'), '/opt/awsvpnclient/aws-vpn-client'):
        if candidate and os.access(candidate, os.X_OK):
            return candidate
    raise RuntimeError('missing')


def run_json(args, timeout=12):
    # Disk-backed output keeps an unexpected daemon response out of shell memory.
    with tempfile.TemporaryFile() as output:
        result = subprocess.run([cli_path(), *args], stdout=output,
                                stderr=subprocess.DEVNULL, timeout=timeout)
        if result.returncode:
            raise RuntimeError('command')
        if output.tell() > LIMIT:
            raise RuntimeError('response')
        output.seek(0)
        raw = output.read().decode('utf-8')
    return json.loads(raw) if raw.strip() else {}


def rows(value, keys):
    if isinstance(value, dict):
        for key in keys:
            if isinstance(value.get(key), list):
                value = value[key]
                break
    return value[:100] if isinstance(value, list) else []


def clean(value):
    return ''.join(c for c in str(value)[:256] if c.isprintable())


def name_of(row):
    return clean(row.get('profile-name', row.get('profileName', row.get('name', ''))))


def normalize_state(value):
    value = str(value).lower().replace('-', '').replace('_', '').replace(' ', '')
    if value == 'connected':
        return 'connected'
    if value in ('waitingforidentity', 'waitingforcredentials', 'authenticating'):
        return 'waiting'
    if value in ('connecting', 'reconnecting', 'disconnecting'):
        return 'connecting'
    if value in ('notconnected', 'disconnected', 'idle'):
        return 'disconnected'
    return 'unknown'


def status():
    profiles = rows(run_json(['list-profiles']), ('profiles', 'vpn-profiles'))
    connections = rows(run_json(['list-connections']), ('connections', 'active-connections'))
    states = {name_of(c): normalize_state(c.get('connection-status', c.get('status', '')))
              for c in connections if isinstance(c, dict)}
    result = []
    for profile in profiles:
        if not isinstance(profile, dict):
            continue
        name = name_of(profile)
        if not name:
            continue
        state = states.get(name, 'disconnected')
        result.append({'name': name, 'state': state})
    return {'ok': True, 'profiles': result, 'connected': any(p['state'] == 'connected' for p in result)}


def show_gui():
    launcher = Path('/opt/awsvpnclient/launch-vpn-client.sh')
    if not launcher.exists():
        raise RuntimeError('missing')
    subprocess.Popen([str(launcher)], stdout=subprocess.DEVNULL,
                     stderr=subprocess.DEVNULL, start_new_session=True)
    return {'ok': True}


def main():
    action = sys.argv[1] if len(sys.argv) > 1 else 'status'
    if action == 'status':
        return status()
    if action == 'gui':
        return show_gui()
    if action in ('connect', 'disconnect') and len(sys.argv) == 3:
        name = sys.argv[2]
        # Reject unknown profiles and pass the name as a literal argument.
        if name not in [p['name'] for p in status()['profiles']]:
            raise RuntimeError('profile')
        run_json([action, '--profile-name', name], timeout=180)
        return {'ok': True}
    raise RuntimeError('action')


if __name__ == '__main__':
    try:
        print(json.dumps(main()))
    except (RuntimeError, OSError, ValueError, subprocess.SubprocessError) as error:
        code = str(error) if isinstance(error, RuntimeError) else 'command'
        print(json.dumps({'ok': False, 'error': code if code in ('missing', 'profile') else 'command'}))
        sys.exit(1)
