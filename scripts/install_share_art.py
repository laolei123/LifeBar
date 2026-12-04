#!/usr/bin/env python3
"""Install optional PNG artwork without changing Swift; no image manipulation."""
import argparse
import json
from pathlib import Path
import shutil

NAMES = ('share_art_victory', 'share_art_ko', 'share_art_monthly', 'share_bg_minimalist', 'share_bg_pixel')

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('folder', type=Path)
    args = parser.parse_args()
    if not args.folder.is_dir():
        parser.error('Artwork folder does not exist.')
    root = Path(__file__).resolve().parents[1] / 'LifeBar/Assets.xcassets'
    count = 0
    for name in NAMES:
        source = args.folder / f'{name}.png'
        if not source.is_file():
            continue
        with source.open('rb') as image:
            if image.read(8) != b'\x89PNG\r\n\x1a\n':
                parser.error(f'{source.name} is not a PNG.')
        target = root / f'{name}.imageset'
        target.mkdir(parents=True, exist_ok=True)
        destination = target / source.name
        if source.resolve() != destination.resolve():
            shutil.copyfile(source, destination)
        manifest = {'images': [{'idiom': 'universal', 'filename': source.name}], 'info': {'author': 'xcode', 'version': 1}}
        (target / 'Contents.json').write_text(json.dumps(manifest, indent=2) + '\n')
        count += 1
    print(f'Installed {count} PNG artwork assets. Unspecified slots are unchanged.')

if __name__ == '__main__':
    main()
