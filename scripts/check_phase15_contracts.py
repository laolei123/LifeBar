#!/usr/bin/env python3
"""Static source/fixture consistency checks. Does NOT execute Swift or validate SQLite migration."""
from pathlib import Path
import re
import subprocess

root = Path(__file__).resolve().parents[1]

def fields(source):
    result = {}
    for line in source.splitlines():
        if '{' in line:
            continue
        match = re.search(r'\bvar (\w+):\s*([^=]+?)(?:\s*=.*)?$', line)
        if match:
            result[match[1]] = match[2].strip()
    return result

legacy = subprocess.run(['git', 'show', '3f2357f:Shared/Models/TrackedItem.swift'], cwd=root,
                        capture_output=True, text=True, check=True).stdout
legacy_fields = fields(legacy.split('// MARK: Typed accessors')[0])
fixture = (root / 'LifeBarTests/PersistenceMigrationTests.swift').read_text()
fixture_item = fixture.split('@Model final class TrackedItem {')[1].split('        init(')[0]
assert fields(fixture_item) == legacy_fields, (fields(fixture_item), legacy_fields)
legacy_log = subprocess.run(['git', 'show', '3f2357f:Shared/Models/OperationLog.swift'], cwd=root,
                            capture_output=True, text=True, check=True).stdout
legacy_log_fields = fields(legacy_log.split('final class OperationLog {')[1].split('    init(')[0])
fixture_log = fixture.split('@Model final class OperationLog {')[1].split('        init(')[0]
assert fields(fixture_log) == legacy_log_fields, 'Operation fixture must preserve the old log schema'
current = (root / 'Shared/Models/TrackedItem.swift').read_text()
current_fields = fields(current.split('// MARK: Typed accessors')[0])
assert legacy_fields.items() <= current_fields.items(), 'Persisted Phase 1 columns must remain unchanged'
snapshot = (root / 'Shared/Models/OperationLog.swift').read_text().split('    init(_ item:')[0]
assert set(fields(snapshot)) == set(current_fields), 'Every persisted item field must survive snapshots/Undo'
shared = list((root / 'Shared').rglob('*.swift'))
models = set()
for path in shared:
    models.update(re.findall(r'@Model\s+final class (\w+)', path.read_text()))
container = (root / 'Shared/Persistence/SharedModelContainer.swift').read_text()
assert models == {'TrackedItem', 'OperationLog', 'ItemImageAsset', 'LifecycleHistoryEvent', 'HouseholdWorkspace'}
for model in models:
    assert model + '.self' in container
preset = (root / 'Shared/Catalog/ItemPreset.swift').read_text().split('    func makeItem')[1]
assert 'lifespanDays:' not in preset and 'expiryDate:' not in preset
config = (root / 'Shared/Config/Config.swift').read_text()
assert 'maxActiveItems' not in config and 'maxAIScansPerMonth' not in config and 'aiAppSecret' not in config
operations = (root / 'Shared/Services/ItemOperations.swift').read_text()
assert 'case .query: continue' in operations
assert 'snapshot.expiryDate = ' not in operations
assert 'snapshot.createdAt = ' not in operations
assert 'context.rollback()' in operations and 'Set(changes.map' in operations
for path in [*shared, *(root / 'LifeBar').rglob('*.swift')]:
    text = path.read_text()
    assert not re.search(r'\btry!|\bas!|\bTombstone|\bRIP\b|breathing|flashing', text), path
print('PASS: Phase 1 fixture fields, additive persisted columns, snapshot parity, 5-model additive schema, preset/date/query safeguards, configuration and unsafe-cast scan.')
print('These are source assertions, not Swift behavior tests or proof of migration correctness.')
