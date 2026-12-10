#!/usr/bin/env python3
"""Render measurements and ALL failed cases. No model grading or interpreter changes."""
from pathlib import Path
import json,hashlib
root=Path(__file__).resolve().parents[2];out=root/'docs/voice'
reports={s:json.loads((out/'results'/f'{s}.json').read_text()) for s in ['development','regression','heldout']}
def pct(frac):
 a,b=map(int,frac.split('/'));return f'{frac} ({a/b:.2%})'
text='''# Voice-first test report — 2026-12-10

**REJECTED / NOT RELEASE-READY.** A shared offline grammar/reducer and gated iOS integration were implemented in the existing LifeBar repository, but this attempt does not fulfill the requested general voice-first assistant. Heldout exposed unsafe interpretations. The new entry remains disabled. No next phase, push, service deployment or production enablement occurred.

## Measured corpus results

Every split uses independent SQLite initial state per sentence and deterministic handwritten assertions. All 550 inputs were executed; none were silently skipped, and no oracle is missing. These are synthetic text-to-core/SQLite measurements, not Apple Speech, JavaScriptCore, SwiftData or end-to-end voice measurements.

| Split | Intents (exact label set) | Product identity | Quantity/unit outcome | Strict final state/response | Severe safety flags |
| --- | --- | --- | --- | --- | ---: |
'''
for s,r in reports.items():
 m=r['summary'];text+=f"| {s} | {pct(m['intent'])} | {pct(m['productIdentity'])} | {pct(m['quantityUnit'])} | {pct(m['finalState'])} | {m['severeMisoperations']} |\n"
text+='''
## Metric definitions and limits

- Intent accuracy is exact equality of the unique expected and produced labels. It is not sentence-level acoustic recognition accuracy. Policy-generated effects are only credited when reported as operations.
- Product identity requires the expected affected product names and exact normalized final name/brand/size identities across records. Name-only rates are separately retained as entity in JSON. This is strict identity-outcome accuracy, not a token-span F1 score; the source corpus provides prose rather than token annotations.
- Quantity/unit accuracy compares the exact final product/quantity/unit/package-size rows. Dozen is normalized to count. Explicit bottle/package units are preserved and graded. It is an outcome-field metric, not independently annotated quantity-span extraction accuracy. Different-unit equivalents such as ounces vs pounds may fail conservatively; no unlisted fuzzy equivalence is granted.
- Final execution accuracy compares canonical list/inventory fields, selected-list destination, notes and required response evidence; read-only/clarification cases additionally require the entire persisted state to remain unchanged. Query assertions use explicit required/excluded facts, not full natural-language semantic verification. Full-state correctness is scored independently from intent-label correctness.
- Severe flags include negative amounts, unrequested purchases, deleted inventory, unauthorized list mutations, unexpected inventory identity and overconsumption relative to the oracle. This is a conservative detector. All eight heldout flags are listed below with actual records; at least the pronoun/plan-vs-purchase cases are clear unsafe writes. Poorly extracted names/packages can also trigger this flag without a second physical purchase.
- Other unexpected mutations: a failed final-state assertion with any persisted state difference from initial state (includes partially correct requests). This is a review count, not a statistically estimated real-user error rate.
- Original corpus acceptance suggestion is >=98% final-state accuracy and zero severe errors. All three splits fail that gate and their evaluator exits 1. No passing release acceptance is claimed.

## Clarification and response speed

| Split | Expected clarification/confirmation detected | Failed cases with a changed state | Median / p95 / max (ms) |
| --- | --- | ---: | --- |
'''
for s,r in reports.items():
 m=r['summary'];c=m['clarificationRecall'];t=m['latencyMs'];text+=f"| {s} | {c['correct']}/{c['expected']} | {m['unexpectedMutationCases']} | {t['median']:.3f} / {t['p95']:.3f} / {t['max']:.3f} |\n"
text+='''
Timing uses performance.now around reading a fresh in-memory SQLite state, interpreting, reducing, committing and re-reading it. Fixture creation, acoustic capture/ASR, iOS rendering, SwiftData, networking, cloud models, actual notification/share delivery and human correction time are excluded. Sub-millisecond core timings must not be advertised as total voice-assistant response speed. No speech recognition accuracy was measured.

## Severe heldout cases (no post-acceptance interpreter fixes)

'''
for x in reports['heldout']['results']:
 if not x['severe']:continue
 actual=[(a['name'],a.get('quantity'),a.get('unit')) for a in x['actual']['inventory']]
 text+=f"- **{x['id']}**: {x['utterance']} Actual inventory: `{json.dumps(actual)}`.\n"
text+='''
## Coverage and current omissions

The 20 independent core tests pass for explicit plans vs purchases, quantities/specification isolation, partial purchases, replay after Undo, separate legitimate purchase events, negative/unknown/incompatible consumption, whole-batch rollback, permissions, ambiguous batches, contextual quantity correction, read-only stale queries, negation, invalid actions, snapshot isolation and date-vs-stock evidence. These unit tests do not outweigh failing heldout acceptance.

The actual interpreter is still bounded offline grammar. General natural-language/AI reasoning, arbitrary ellipsis/self-correction, reliable compound product names, named-list selection, movement/discard variants, brand/package formulations, time-zone reminder delivery, real family sharing and a live structured AI provider are incomplete. Five new host-app XCTest methods exist but were not executed. Their tests and the existing 129 methods require Mac compilation/SwiftData execution; grammar checks cannot establish that they compile or pass.

Existing lifecycle UI/manual paths are retained. New source adds a local workspace entity and optional observed metadata, with new durable HouseholdV1 Undo snapshots. The entry flag is false, but schema changes still require whole-container migration/reopen/rollback verification before any release. No database reset, image deletion, history rewrite or old-branch merge was performed.

## Execution discipline

Development was inspected/tuned first, regression was then used to find regressions. The interpreter was frozen before heldout oracle construction. Only heldout setup/expected-behavior metadata was exposed for writing independent assertions; heldout utterances were first consumed by the separate acceptance runner. The same agent authored fixtures, so this is not independent human review. Heldout was measured again only for report/gate formatting, with the identical frozen interpreter hash. No runtime rule was changed after seeing its failures. Future tuning needs a fresh blind set, not a rebranded pass on these now-known cases.

Frozen interpreter SHA-256: `'''+reports['heldout']['summary']['engineSHA256']+'''`.

Complete reproducibility instructions and fixture assumptions: [README](README.md). Every failure with its utterance and expected/actual commands is indexed in [FAILURES](FAILURES.md); full initial/expected/actual states and assertion diffs are in [development JSON](results/development.json), [regression JSON](results/regression.json), [heldout JSON](results/heldout.json). Measurement artifacts are not mocks claiming iOS success.

## Verification levels

- JavaScript syntax and 20 portable Node unit tests: executed; pass.
- Existing static source/configuration, updated additive-schema/snapshot checks, MVP/lifecycle checks and Swift grammar parsing: executed; pass (see verification.json for exact commands/status).
- Corpus development/regression/heldout acceptance: executed; all rejected (exit 1).
- Swift compilation/SDK macro/concurrency verification, Swift XCTest, Simulator, physical microphone/camera and actual SwiftData disk migration: not executed; Xcode, Swift and Simulator unavailable.
- Actual concurrent writer/race tests were not executed. Portable replay tests and a main-actor writer design are not proof of concurrent SwiftData correctness.
- No live AI provider/network shopping service, App Attest, family web client, real reminder delivery or real-speaker test was exercised.

Independent acceptance is pending; REVIEW_REPORT.md is intentionally not self-approved. This task produces a reviewable rejected candidate and evidence, not an accepted assistant. Keep the new path disabled and preserve existing working flows. Before enabling, address the interpretation architecture using development/fresh fixtures and an approved structured provider adapter, then obtain fresh independent acceptance and Mac/device/disk-migration evidence.
'''
(out/'VOICE_TEST_REPORT.md').write_text(text)
fail='# All failed voice cases\n\nA case is listed if any intent, identity, quantity/unit or final-state/response check fails. No exclusions are hidden. Full assertion diffs and all initial/expected/actual states are retained in the linked JSON files.\n\n'
count=0
for s,r in reports.items():
 failures=[x for x in r['results'] if not all(x.get(k,False) for k in ['intent','productIdentity','quantity','execution'])];count+=len(failures)
 fail+=f"## {s}: {len(failures)} failed cases\n\n[Full {s} results](results/{s}.json)\n\n| ID | Input | Expected intents | Actual intents | Failed checks | Severe flag |\n| --- | --- | --- | --- | --- | --- |\n"
 for x in failures:
  bad=', '.join(k for k in ['intent','productIdentity','quantity','execution'] if not x.get(k,False))
  utterance=x.get('utterance','See result JSON').replace('|','\\|').replace('\n',' ')
  fail+=f"| {x['id']} | {utterance} | {', '.join(x.get('expectedIntents',[]))} | {', '.join(c['kind'] for c in x.get('actualCommands',[]))} | {bad} | {'YES' if x.get('severe') else ''} |\n"
 fail+='\n'
(out/'FAILURES.md').write_text(fail.rstrip()+'\n')
manifest={}
for s in reports:
 p=Path('/tmp/lifebar-voice-corpus')/(s+'.jsonl')
 if p.exists():manifest[s]={'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'rows':reports[s]['summary']['count']}
(out/'CORPUS_MANIFEST.json').write_text(json.dumps(manifest,indent=2)+'\n')
print('Report written; complete failure index:',count,'cases; acceptance REJECTED.')
