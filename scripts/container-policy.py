#!/usr/bin/env python3
"""Fail closed on the container settings required by the lab."""
import json
import ipaddress
import pathlib
import re
import sys

config = json.load(sys.stdin)
services = config['services']
assert set(services) == {'app', 'db'}, 'unexpected services'
for name, service in services.items():
    image = service.get('image', '')
    assert ':' in image and not re.search(r':latest(?:@|$)', image), f'{name}: image must have a fixed tag'
    health = service.get('healthcheck', {})
    assert health.get('test') and health['test'][0] != 'NONE' and not health.get('disable'), f'{name}: healthcheck required'
    assert service.get('mem_limit') and service.get('cpus') and service.get('pids_limit'), f'{name}: resource limits required'
assert not services['db'].get('ports'), 'database port must not be published'
ports = services['app'].get('ports', [])
assert len(ports) == 1 and str(ports[0]['target']) == '3000', 'unexpected app ports'
host_ip = ipaddress.ip_address(ports[0].get('host_ip', '0.0.0.0'))
assert host_ip.version == 4 and host_ip.is_private and not host_ip.is_unspecified, 'app must bind to a specific private IPv4 address'
assert services['app'].get('depends_on', {}).get('db', {}).get('condition') == 'service_healthy', 'database readiness dependency required'
assert config.get('networks', {}).get('backend', {}).get('internal'), 'internal network required'
assert set(services['db'].get('networks', {})) == {'backend'}, 'database must use only the internal network'
assert services['db'].get('volumes'), 'database volume required'
assert '@sha256:' in services['db']['image'], 'database image digest required'
dockerfile = pathlib.Path('Dockerfile').read_text()
assert re.search(r'(?im)^FROM\s+\S+@sha256:[0-9a-f]{64}\s*$', dockerfile), 'base image digest required'
assert not re.search(r'(?im)^\s*FROM\s+\S*:latest(?:@\S+)?(?:\s|$)', dockerfile), 'latest base image forbidden'
assert re.search(r'(?im)^USER\s+node\s*$', dockerfile), 'app must use non-root node user'
assert not re.search(r'(?im)^\s*(ARG|ENV)\s+\w*(PASSWORD|SECRET|TOKEN|KEY)', dockerfile), 'secret in Dockerfile'
assert not re.search(r'(?im)^\s*COPY\s+(?:--\S+\s+)*\.(?:/)?\s+', dockerfile), 'broad COPY can include secrets'
allowed = {'*', '!package.json', '!package-lock.json', '!knexfile.js', '!src/', '!src/**', '!public/', '!public/**', '!migrations/', '!migrations/**', '!seeds/', '!seeds/**'}
assert set(pathlib.Path('.dockerignore').read_text().splitlines()) == allowed, 'unexpected build context'
print('Container policy: OK')
