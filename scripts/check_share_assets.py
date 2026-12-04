#!/usr/bin/env python3
"""Check logical share-slot names, image-set manifests and app resource membership."""
import json
from pathlib import Path
import yaml

root = Path(__file__).resolve().parents[1]
catalog = root / 'LifeBar/Assets.xcassets'
names = ('share_art_victory', 'share_art_ko', 'share_art_monthly', 'share_bg_minimalist', 'share_bg_pixel')
spec = yaml.safe_load((root / 'project.yml').read_text())
assert any(catalog.is_relative_to(root / source['path']) for source in spec['targets']['LifeBar']['sources'])
assert json.loads((catalog / 'Contents.json').read_text())['info']['version'] == 1
source = (root / 'Shared/Models/ShareCardPayload.swift').read_text() + (root / 'LifeBar/Features/Sharing/ShareCardView.swift').read_text()
for name in names:
    assert name in source and name in (root / 'SHARE_CARD_ASSETS.md').read_text()
    directory = catalog / (name + '.imageset')
    manifest = json.loads((directory / 'Contents.json').read_text())
    assert manifest['info']['version'] == 1
    for entry in manifest['images']:
        assert entry['idiom'] == 'universal'
        if 'filename' in entry:
            assert Path(entry['filename']).name == entry['filename']
            assert (directory / entry['filename']).is_file()
print('PASS: five named artwork/background slots, manifests, documentation and app resource membership.')
