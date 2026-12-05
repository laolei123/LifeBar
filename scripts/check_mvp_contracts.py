#!/usr/bin/env python3
"""Static MVP scope checks. Not Swift type checking, execution or a device benchmark."""
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
engine = (root/'Shared/Lifecycle/LifecycleEngine.swift').read_text().split('extension LifecycleRecord')[0]
assert 'switch record.primaryType' in engine
for excluded in ['case .consumption:', 'case .usage:', 'record.consumption', 'record.usage', 'ConsumptionLearning']:
    assert excluded not in engine, excluded
inputs = (root/'Shared/Input/StructuredInput.swift').read_text()
assert 'InputAction.partialConsume, .calibrate, .usage' in inputs
assert 'try MVPScope.validateNewItem' in inputs
for path in (root/'LifeBar').rglob('*.swift'):
    source = path.read_text()
    assert 'LegacyQuantityEngine' not in source and '.calibrate(' not in source and '.partialConsume(' not in source
assert 'NSMicrophoneUsageDescription' in (root/'project.yml').read_text()
assert 'NSSpeechRecognitionUsageDescription' in (root/'project.yml').read_text()
# Catch duplicate top-level declarations that grammar parsers accept independently per file.
seen = {}
for base in ['Shared', 'LifeBar']:
    for path in (root/base).rglob('*.swift'):
        for name in re.findall(r'^(?:(?:private|final|public|internal)\s+)*(?:class|struct|enum|actor|protocol)\s+(\w+)', path.read_text(), re.M):
            assert name not in seen, (name, path, seen.get(name))
            seen[name] = path
print(f'PASS: two active time engines; retired input commands blocked; permission keys; no duplicate top-level types ({len(seen)} declarations).')
print('Swift SDK/concurrency/SwiftData behavior and device performance remain unverified.')
