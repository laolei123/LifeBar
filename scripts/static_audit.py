#!/usr/bin/env python3
"""Configuration/inventory checks only; does not compile Swift or run XCTest.
Requires PyYAML (python3 -m pip install PyYAML).
"""
from pathlib import Path
import plistlib
import re
import yaml

root = Path(__file__).resolve().parents[1]
spec = yaml.safe_load((root / 'project.yml').read_text())
assert spec['name'] == 'LifeBar'
assert spec['options']['deploymentTarget']['iOS'] == '17.0'
for name, target in spec['targets'].items():
    bundle = target['settings']['base']['PRODUCT_BUNDLE_IDENTIFIER']
    assert bundle == 'com.leisir.lifebar' or bundle.startswith('com.leisir.lifebar.')
    for source in target['sources']:
        assert (root / source['path']).is_dir(), (name, source)
    for dependency in target.get('dependencies', []):
        assert dependency['target'] in spec['targets']
    if 'entitlements' in target:
        groups = target['entitlements']['properties']['com.apple.security.application-groups']
        with (root / target['entitlements']['path']).open('rb') as f:
            assert plistlib.load(f)['com.apple.security.application-groups'] == groups
        assert groups == ['group.com.leisir.lifebar']
for scheme in spec['schemes'].values():
    assert set(scheme['build']['targets']) <= set(spec['targets'])
    assert set(scheme['test']['targets']) <= set(spec['targets'])
assert 'group.com.leisir.lifebar' in (root / 'Shared/Config/Config.swift').read_text()
assert 'OperationLog.self' in (root / 'Shared/Persistence/SharedModelContainer.swift').read_text()
swift = sorted(root.rglob('*.swift'))
for path in swift:
    owner = 'LifeBarTests' if path.is_relative_to(root / 'LifeBarTests') else 'LifeBar'
    assert any(path.is_relative_to(root / source['path']) for source in spec['targets'][owner]['sources']), path
    modules = set(re.findall(r'^import (\w+)', path.read_text(), flags=re.MULTILINE))
    assert modules <= {'Foundation', 'SwiftUI', 'SwiftData', 'Observation', 'UIKit', 'WidgetKit', 'OSLog', 'CoreGraphics', 'XCTest'}, (path, modules)
tests = sum(len(re.findall(r'func test\w+\(', p.read_text())) for p in swift)
assert tests >= 20
for path in swift:
    assert 'try?' not in path.read_text(), path
print(f'PASS: YAML, target/source/scheme references, entitlements, schema inventory; {len(swift)} Swift files, {tests} XCTest methods.')
print('Swift syntax, type checking, SwiftData macros, builds and XCTest execution: NOT VERIFIED.')
