#!/usr/bin/env python3
"""Wait for the main-branch build, then publish a GitHub release from its artifacts.

The tag-triggered run keeps getting cancelled by the macOS runner pool, so the release
is assembled here instead: artifacts (zip + dmg) are downloaded from the green run and
uploaded as release assets through the API. Nothing is published off a red build.

    python3 release/ship.py v0.1.1
"""

import json
import os
import plistlib
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
import zipfile

TOK = re.match(r'https://[^:]+:([^@]+)@github\.com',
               open(os.path.expanduser('~/.git-credentials')).read().strip()).group(1)
OWNER, REPO = 'nixonshock', 'macmenu'
TAG = sys.argv[1] if len(sys.argv) > 1 else 'v0.1.1'
TITLE = f'MacMenu {TAG.lstrip("v")}'
LOCAL = os.path.expanduser('~/macmenu/release')


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


opener = urllib.request.build_opener(NoRedirect)


def api(method, path, body=None, host='api.github.com'):
    req = urllib.request.Request(
        f'https://{host}{path}', method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers={'Authorization': f'token {TOK}', 'Accept': 'application/vnd.github+json',
                 'User-Agent': 'hermes', 'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read().decode()
            return r.status, (json.loads(raw) if raw.strip() else {})
    except urllib.error.HTTPError as e:
        raw = e.read().decode()
        try:
            return e.code, json.loads(raw)
        except Exception:
            return e.code, {'raw': raw[:300]}


def download_artifact(artifact_id, dest):
    """Artifacts redirect to blob storage; the token must NOT follow the redirect."""
    url = f'https://api.github.com/repos/{OWNER}/{REPO}/actions/artifacts/{artifact_id}/zip'
    req = urllib.request.Request(url, headers={'Authorization': f'token {TOK}', 'User-Agent': 'hermes'})
    try:
        resp = opener.open(req)
        location = resp.headers.get('Location')
    except urllib.error.HTTPError as e:
        if e.code in (301, 302, 303, 307, 308):
            location = e.headers.get('Location')
        else:
            raise
    if not location:
        raise RuntimeError('no redirect location for artifact download')
    with urllib.request.urlopen(urllib.request.Request(location, headers={'User-Agent': 'hermes'})) as r, \
            open(dest, 'wb') as fh:
        fh.write(r.read())
    return os.path.getsize(dest)


# 1. find the run for current HEAD
head = subprocess.run(['git', '-C', os.path.expanduser('~/macmenu'), 'rev-parse', 'HEAD'],
                      capture_output=True, text=True).stdout.strip()
print('head', head[:8], flush=True)


def find_run(sha):
    """Newest run for this commit — reruns keep the same id but bump run_attempt."""
    status, runs = api('GET', f'/repos/{OWNER}/{REPO}/actions/runs?branch=main&per_page=10')
    best = None
    for candidate in runs.get('workflow_runs', []):
        if candidate['head_sha'] == sha:
            if best is None or candidate['id'] > best['id']:
                best = candidate
    return best


def wait_for_run(sha):
    deadline = time.time() + 70 * 60
    while time.time() < deadline:
        run = find_run(sha)
        if run and run['status'] == 'completed':
            return run
        print(time.strftime('%H:%M:%S'), run['status'] if run else 'no run yet',
              run.get('conclusion') if run else '',
              'attempt', run.get('run_attempt') if run else '', flush=True)
        time.sleep(20)
    return None


def runner_never_picked_it(run):
    """macOS runners frequently hit capacity: the job is cancelled before any step runs.
    That is not a build failure, so retry it instead of reporting a red build."""
    status, jobs = api('GET', f'/repos/{OWNER}/{REPO}/actions/runs/{run["id"]}/jobs')
    for job in jobs.get('jobs', []):
        if job.get('conclusion') == 'cancelled':
            return True
        for step in job.get('steps', []):
            if step.get('name') and step['name'] != 'Set up job' and step.get('conclusion') not in (None, 'success', 'skipped'):
                return False
    return False


run = None
for attempt in range(1, 6):
    run = wait_for_run(head)
    if not run:
        print('TIMED OUT waiting for the build')
        sys.exit(2)
    print('run', run['id'], run['conclusion'], 'attempt', run['run_attempt'], flush=True)
    if run['conclusion'] == 'success':
        break
    if runner_never_picked_it(run):
        print('runner capacity — re-running the same job', flush=True)
        api('POST', f'/repos/{OWNER}/{REPO}/actions/runs/{run["id"]}/rerun', {'enable_debug_logging': False})
        time.sleep(20)
        continue
    status, jobs = api('GET', f'/repos/{OWNER}/{REPO}/actions/runs/{run["id"]}/jobs')
    for job in jobs.get('jobs', []):
        for step in job.get('steps', []):
            if step['conclusion'] not in (None, 'success', 'skipped'):
                print('FAILED STEP:', step['name'], step['conclusion'])
    sys.exit(1)
else:
    print('build never went green')
    sys.exit(1)

# 2. pull the artifacts
status, arts = api('GET', f'/repos/{OWNER}/{REPO}/actions/runs/{run["id"]}/artifacts')
artifacts = arts.get('artifacts', [])
print('artifacts:', [a['name'] for a in artifacts], flush=True)
if not artifacts:
    print('NO ARTIFACTS')
    sys.exit(1)

os.makedirs(LOCAL, exist_ok=True)
zip_path = os.path.join(LOCAL, 'artifact.zip')
download_artifact(artifacts[0]['id'], zip_path)
print('downloaded artifact', os.path.getsize(zip_path), 'bytes', flush=True)

with zipfile.ZipFile(zip_path) as z:
    names = z.namelist()
    z.extractall(os.path.join(LOCAL, 'unpacked'))
print('artifact contents:', names, flush=True)

dmg = os.path.join(LOCAL, 'MacMenu.dmg')
appzip = os.path.join(LOCAL, 'MacMenu.zip')
for name in names:
    src = os.path.join(LOCAL, 'unpacked', name)
    if name.endswith('.dmg'):
        os.replace(src, dmg)
    elif name.endswith('.zip'):
        os.replace(src, appzip)
print('dmg:', os.path.exists(dmg), os.path.getsize(dmg) if os.path.exists(dmg) else 0, flush=True)

# A DMG only looks like an installer if it carries the .DS_Store window layout.
listing = subprocess.run(['7z', 'l', dmg], capture_output=True, text=True).stdout
styled = '.DS_Store' in listing
print('dmg styled (has .DS_Store):', styled, flush=True)
if not styled:
    print('WARNING: dmgbuild fell back to a plain image — install window is unstyled', flush=True)

# 3. verify the app inside the zip
check = os.path.join(LOCAL, 'appcheck')
subprocess.run(['rm', '-rf', check], check=False)
with zipfile.ZipFile(appzip) as z:
    z.extractall(check)
info = plistlib.load(open(os.path.join(check, 'MacMenu.app', 'Contents', 'Info.plist'), 'rb'))
print('bundle:', info['CFBundleShortVersionString'], info['CFBundleVersion'],
      info['CFBundleIdentifier'], 'LSUIElement=', info.get('LSUIElement'), flush=True)

# 4. publish (idempotent)
status, rel = api('GET', f'/repos/{OWNER}/{REPO}/releases/tags/{TAG}')
if status == 404:
    status, rel = api('POST', f'/repos/{OWNER}/{REPO}/releases', {
        'tag_name': TAG, 'name': TITLE, 'target_commitish': head,
        'body': 'Double chevron vault for the menu bar.\n\nDrag MacMenu into Applications to install.',
    })
    print('release created:', status, rel.get('id'), rel.get('html_url'), flush=True)
else:
    print('release exists:', status, rel.get('id'), flush=True)
if status not in (200, 201):
    print('release failed:', rel)
    sys.exit(1)

release_id = rel['id']
existing = {a['name'] for a in rel.get('assets', [])}
for path, name, ctype in ((dmg, 'MacMenu.dmg', 'application/octet-stream'),
                          (appzip, 'MacMenu.zip', 'application/zip')):
    if name in existing:
        print('asset already attached:', name, flush=True)
        continue
    body = open(path, 'rb').read()
    req = urllib.request.Request(
        f'https://uploads.github.com/repos/{OWNER}/{REPO}/releases/{release_id}/assets?name={name}',
        method='POST', data=body,
        headers={'Authorization': f'token {TOK}', 'Accept': 'application/vnd.github+json',
                 'User-Agent': 'hermes', 'Content-Type': ctype})
    try:
        with urllib.request.urlopen(req) as r:
            payload = json.loads(r.read().decode())
        print('uploaded', name, payload.get('size'), 'bytes', flush=True)
    except urllib.error.HTTPError as e:
        print('upload failed', name, e.code, e.read().decode()[:200], flush=True)

status, rel = api('GET', f'/repos/{OWNER}/{REPO}/releases/tags/{TAG}')
assets = [(a['name'], a['size'], a['browser_download_url']) for a in rel.get('assets', [])]
print('FINAL ASSETS:', json.dumps(assets, indent=2))
