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
    if 'info' in target:
        with (root / target['info']['path']).open('rb') as f:
            actual_info = plistlib.load(f)
        for key, value in target['info'].get('properties', {}).items():
            assert actual_info[key] == value, (name, key)
    for dependency in target.get('dependencies', []):
        assert dependency['target'] in spec['targets']
    if 'entitlements' in target:
        groups = target['entitlements']['properties']['com.apple.security.application-groups']
        with (root / target['entitlements']['path']).open('rb') as f:
            actual = plistlib.load(f)
            assert actual['com.apple.security.application-groups'] == groups
            assert actual.get('com.apple.developer.devicecheck.appattest-environment') == target['entitlements']['properties'].get('com.apple.developer.devicecheck.appattest-environment')
        assert groups == ['group.com.leisir.lifebar']
for scheme in spec['schemes'].values():
    assert set(scheme['build']['targets']) <= set(spec['targets'])
    assert set(scheme['test']['targets']) <= set(spec['targets'])
privacy = ['NSCameraUsageDescription', 'NSMicrophoneUsageDescription', 'NSSpeechRecognitionUsageDescription', 'NSPhotoLibraryUsageDescription']
for key in privacy:
    assert spec['targets']['LifeBar']['settings']['base'].get('INFOPLIST_KEY_' + key), key
assert spec['targets']['LifeBar']['entitlements']['properties']['com.apple.developer.devicecheck.appattest-environment'] == '$(APP_ATTEST_ENVIRONMENT)'
assert 'group.com.leisir.lifebar' in (root / 'Shared/Config/Config.swift').read_text()
assert 'OperationLog.self' in (root / 'Shared/Persistence/SharedModelContainer.swift').read_text()
swift = sorted(root.rglob('*.swift'))
for path in swift:
    owner = 'LifeBarTests' if path.is_relative_to(root / 'LifeBarTests') else ('LifeBarWidget' if path.is_relative_to(root / 'LifeBarWidget') else 'LifeBar')
    assert any(path.is_relative_to(root / source['path']) for source in spec['targets'][owner]['sources']), path
    modules = set(re.findall(r'^(?:@preconcurrency )?import (\w+)', path.read_text(), flags=re.MULTILINE))
    assert modules <= {'Foundation', 'SwiftUI', 'SwiftData', 'Observation', 'UIKit', 'WidgetKit', 'OSLog', 'CoreGraphics', 'XCTest', 'PhotosUI', 'AVFoundation', 'Speech', 'Vision', 'ImageIO', 'UniformTypeIdentifiers', 'Security', 'CryptoKit', 'DeviceCheck', 'AppIntents', 'UserNotifications'}, (path, modules)
tests = sum(len(re.findall(r'func test\w+\(', p.read_text())) for p in swift)
assert tests >= 20
for path in swift:
    assert 'try?' not in path.read_text(), path
print(f'PASS: YAML, target/source/scheme references, entitlements, schema inventory; {len(swift)} Swift files, {tests} XCTest methods.')
print('Swift syntax, type checking, SwiftData macros, builds and XCTest execution: NOT VERIFIED.')

widget = spec['targets']['LifeBarWidget']
assert widget['type'] == 'app-extension'
assert widget['settings']['base']['PRODUCT_BUNDLE_IDENTIFIER'] == 'com.leisir.lifebar.widget'
assert widget['settings']['base']['APPLICATION_EXTENSION_API_ONLY'] is True
assert widget['info']['properties']['NSExtension']['NSExtensionPointIdentifier'] == 'com.apple.widgetkit-extension'
assert any(d['target'] == 'LifeBarWidget' and d['embed'] is True and d['link'] is False for d in spec['targets']['LifeBar']['dependencies'])
assert [s['path'] for s in widget['sources']] == ['LifeBarWidget', 'Shared/WidgetBridge']
for source in widget['sources']:
    for path in (root / source['path']).rglob('*.swift'):
        modules = set(re.findall(r'^(?:@preconcurrency )?import (\w+)', path.read_text(), flags=re.MULTILINE))
        assert modules <= {'Foundation', 'CryptoKit', 'SwiftUI', 'WidgetKit', 'AppIntents'}, (path, modules)
print('PASS: embedded widget, explicit Info plists, shared group, extension API flag and lightweight source isolation.')

assert 'group.com.leisir.lifebar' in (root / 'Shared/WidgetBridge/WidgetSnapshot.swift').read_text()
assert spec['targets']['LifeBar']['info']['properties']['CFBundleURLTypes'][0]['CFBundleURLSchemes'] == ['lifebar']
assert not any((root / s['path']).is_relative_to(root / 'LifeBar') for s in widget['sources'])
