"""Check Android plugin registration, offline self-care assets and the API URL."""
import argparse
import hashlib
import json
from pathlib import Path
import zipfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('apk', type=Path)
parser.add_argument('--api-url', default='https://femwise-api-oregon.onrender.com',
                    help='Backend URL expected in the compiled app')
args = parser.parse_args()
apk = args.apk
expected_url = args.api_url.rstrip('/').encode()
prefix = 'assets/flutter_assets/'
with zipfile.ZipFile(apk) as archive:
    names = set(archive.namelist())
    references = {'assets/music.mp3', 'assets/models/movenet_lightning.tflite'}
    for symptom in ('stress', 'anxiety', 'insomnia', 'fatigue', 'cramps'):
        guides = json.loads(archive.read(prefix + f'assets/jsons/{symptom}.json'))
        for guide in guides:
            for step in guide['steps']:
                references.add(step['image'])
    for asset in references:
        assert prefix + asset in names, f'Missing guide asset: {asset}'
        assert archive.getinfo(prefix + asset).file_size > 0, asset
    fonts = [name for name in names if name.startswith(prefix + 'assets/fonts/') and name.endswith('.ttf')]
    assert len(fonts) == 11, f'Expected 11 offline fonts, found {len(fonts)}'
    assert not any(name.endswith('/.env') for name in names), 'Environment secrets must not ship'
    dex_files = sorted(name for name in names if name.startswith('classes') and name.endswith('.dex'))
    assert any(b'Lio/flutter/plugins/GeneratedPluginRegistrant;' in archive.read(name)
               for name in dex_files), 'Android plugin registrant missing. Run flutter pub get before building.'
    kernel = prefix + 'kernel_blob.bin'
    code_files = ([kernel] if kernel in names else
                  sorted(name for name in names if name.startswith('lib/') and name.endswith('/libapp.so')))
    assert code_files, 'Compiled Flutter app missing'
    for name in code_files:
        code = archive.read(name)
        assert expected_url in code, 'Expected backend URL missing'
        assert b'http://10.60.73.214' not in code, 'Obsolete laptop URL found'
        if 'scanner' in apk.name.lower():
            assert b'/extract_ingredients' in code, 'Scanner route missing'
            assert b'Scan Ingredients' in code, 'Scanner entry missing'
            assert b'demo_tracking_data_v1' in code, 'Separate demo dataset missing'
print(f'Verified Android plugin registration, {len(references)} self-care assets, {len(fonts)} fonts and deployed HTTPS URL.')
print(f'APK: {apk.resolve()}')
print(f'Size: {apk.stat().st_size / (1024 * 1024):.1f} MiB')
print(f'SHA-256: {hashlib.file_digest(apk.open("rb"), "sha256").hexdigest()}')
