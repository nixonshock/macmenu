#!/usr/bin/env python3
"""Wait for the v0.1.0 asset, download it, verify the bundle, exit."""
import json, os, plistlib, re, subprocess, sys, time, urllib.request, zipfile

TOK = re.match(r'https://[^:]+:([^@]+)@github\.com',
               open(os.path.expanduser('~/.git-credentials')).read().strip()).group(1)
TAG = 'v0.1.0'
REPO = 'nixonshock/macmenu'
OUT = os.path.expanduser('~/macmenu/release/MacMenu-0.1.0.zip')


def api(path):
    req = urllib.request.Request('https://api.github.com' + path,
                                 headers={'Authorization': f'token {TOK}',
                                          'Accept': 'application/vnd.github+json',
                                          'User-Agent': 'hermes'})
    try:
        with urllib.request.urlopen(req) as r:
            return json.loads(r.read().decode() or '{}')
    except urllib.error.HTTPError as e:
        return {'_error': e.code}


asset = None
deadline = time.time() + 75 * 60
while time.time() < deadline:
    rel = api(f'/repos/{REPO}/releases/tags/{TAG}')
    if isinstance(rel, dict) and rel.get('assets'):
        asset = rel['assets'][0]
        break
    print(time.strftime('%H:%M:%S'), 'waiting for release asset', flush=True)
    time.sleep(20)

if not asset:
    print('TIMED OUT waiting for the release asset')
    sys.exit(2)

os.makedirs(os.path.dirname(OUT), exist_ok=True)
url = asset['browser_download_url']
print('downloading', url, asset['size'], 'bytes', flush=True)
req = urllib.request.Request(url, headers={'Authorization': f'token {TOK}', 'User-Agent': 'hermes'})
with urllib.request.urlopen(req) as r, open(OUT, 'wb') as fh:
    fh.write(r.read())
print('saved', OUT, os.path.getsize(OUT), 'bytes')

check = '/tmp/macmenu_check'
subprocess.run(['rm', '-rf', check], check=False)
with zipfile.ZipFile(OUT) as z:
    names = z.namelist()
    z.extractall(check)
print('entries:', len(names))
plist_path = os.path.join(check, 'MacMenu.app', 'Contents', 'Info.plist')
with open(plist_path, 'rb') as fh:
    info = plistlib.load(fh)
print('CFBundleShortVersionString:', info.get('CFBundleShortVersionString'))
print('CFBundleVersion:', info.get('CFBundleVersion'))
print('CFBundleIdentifier:', info.get('CFBundleIdentifier'))
print('LSUIElement:', info.get('LSUIElement'))
binary = os.path.join(check, 'MacMenu.app', 'Contents', 'MacOS', 'MacMenu')
icon = os.path.join(check, 'MacMenu.app', 'Contents', 'Resources', 'AppIcon.icns')
print('binary:', os.path.exists(binary), os.path.getsize(binary) if os.path.exists(binary) else 0, 'bytes')
print('icon:', os.path.exists(icon), os.path.getsize(icon) if os.path.exists(icon) else 0, 'bytes')
