> Current development: voice-first household shopping MVP. Shopping lists and purchase records are directly editable without enabling the new AI entry. PURCHASE records history only; current inventory and optional LifeBars are separate. See PROJECT_STATUS.md for exact verification; iOS compilation/device testing is still pending. The older MVP description below records the preserved lifecycle baseline.

# LifeBar — simplified MVP

**Everything has a LifeBar. You don’t have to remember it all.**

A local-first everyday-life utility for iPhone, built with SwiftUI and SwiftData (iOS 17+). Name-only recording, one primary time-based LifeBar, effortless completion/reset, and calm reminders. No login or cloud AI is required for basic manual management.

This scope supersedes Phase 1.5's four active engines and quantitative tracking. **Expiry** and **Cycle** are the only selectable engines. Existing quantity/usage data, IDs, images, operation history and Undo are retained as compatibility data; they do not drive MVP progress or input.

## Current implementation status

| Journey | On this branch |
| --- | --- |
| Manual name-only save, date/window editing, completion, opening correction, routine reset and Undo | Implemented in source; iOS runtime not verified |
| Voice/text batch review | Reused on-device Speech controller plus a bounded offline English parser; atomic application and durable receipts; device behavior not verified |
| Verified/estimated/unknown dates, date-only labels, original manufacturer dates | Supported; estimates are labeled, missing dates stay unknown, freeze/opening never extends original dates |
| Four themes | Same home/editor/voice interactions; shared accents and fonts, segmented 8-Bit bar, haptics toggle; full visual/accessibility polish remains |
| Photo/receipt recognition, cloud language understanding | Existing code retained on later feature branches; not integrated into this simplified branch |
| Reminders | Pure grouped planning, quiet hours/snooze/deduplication; notification delivery is not integrated here |
| Share cards, monthly summaries, widgets/shortcuts | Existing feature-branch work preserved; adapt it to the new timing/outcome contract before merging |

This is a source refactor and working-flow implementation, **not a production-ready MVP claim**. No iOS build, XCTest execution, Simulator launch or device benchmark was possible in Linux.

## Primary flows

Save a name and return to your day. Add a date later if useful. Optional manual timing supports a user date/reminder or an estimated window; original recorded product dates remain visible and preserved. The row's primary action completes an expiry/unknown item or completes/resets a Cycle. One Undo restores the previous state. No daily consumption, quantities, calibration, accumulated usage, streaks or penalties are exposed.

“Say or type a quick update” provides editable on-device dictation or text. The local fallback handles simple purchases, finished items, opening today/yesterday, replaced routines, name corrections and return-after-absence statements. Review once; ambiguous references require selecting the intended items. It is a bounded command grammar, **not general language understanding**. Unknown clauses fail without partially applying changes. Photo/receipt/cloud recognition remains a priority integration task, not a fake working button.

## Structure

```text
LifeBar/App/                  Shared home and optional manual editor
LifeBar/Components/           One time-based LifeBar renderer
LifeBar/Features/Voice/        On-device Speech and editable batch review
Shared/Lifecycle/             Two active time engines, evidence, optional date-only/range data
Shared/Input/                 Validated proposals, bounded local commands, drafts/provider seams
Shared/Services/              MVP facade plus transactional history/Undo engine
Shared/Compatibility/         Old quantity calculations retained for records/regressions only
Shared/Persistence/           App Group store, image deduplication, migration and lifecycle facts
Shared/Theme/                 Minimal / 8-Bit / Bloom / Paws
Shared/Reminders/             Calm grouped scheduling policy, not notification delivery
LifeBarTests/                 129 XCTest methods written; not executed here
```

See [architecture](docs/ARCHITECTURE.md), [data model](docs/DATA_MODEL.md), [timing rules](docs/LIFECYCLE.md), [operations](docs/OPERATIONS.md), [provenance](docs/PROVENANCE.md), [migration](docs/MIGRATION.md), [verification](docs/VERIFICATION.md), [device acceptance tasks](docs/MVP_ACCEPTANCE.md), and [file manifest](docs/CHANGES.md).

## Static verification on Linux

```sh
python3 -m pip install PyYAML tree-sitter==0.27.0 tree-sitter-swift==0.7.4
python3 scripts/static_audit.py
python3 scripts/check_phase15_contracts.py
python3 scripts/check_mvp_contracts.py
python3 scripts/check_swift_syntax.py
git diff --check
```

These inspect source/configuration and grammar only. They do not type-check Swift, expand SwiftData macros or execute iOS behavior.

## Required Mac verification

With Xcode 16+ and XcodeGen installed:

```sh
xcodegen generate
xcodebuild -list -project LifeBar.xcodeproj
xcrun simctl list devices available
SIMULATOR_ID="PASTE_AVAILABLE_IPHONE_SIMULATOR_UUID"
mkdir -p TestResults
xcodebuild build -project LifeBar.xcodeproj -scheme LifeBar \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" CODE_SIGNING_ALLOWED=NO
xcodebuild test -project LifeBar.xcodeproj -scheme LifeBar \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -resultBundlePath "TestResults/MVP-$(date +%Y%m%d-%H%M%S).xcresult" CODE_SIGNING_ALLOWED=NO
```

Configure `DEVELOPMENT_TEAM`, bundle `com.leisir.lifebar` and App Group `group.com.leisir.lifebar` for signed device runs. Verify migration on a whole-container backup, persistence/relaunch, @Query refresh, microphone/Speech permission denial, on-device recognition availability, accessible layouts and the actual task benchmarks. Generated projects and results stay ignored.

## Secure model-test setup (MVP stage)

Create project-specific keys at https://aistudio.google.com/apikey and https://platform.openai.com/api-keys. Restrict each key/project to the required API and use provider billing limits/alerts where available. Never enter a key in chat, a command argument, iOS configuration, Git, .env files, screenshots or test output.

For this cloud task, bind server secrets named GEMINI_API_KEY and OPENAI_API_KEY using the workspace's secure Secrets facility. They are currently absent. A key configured on your Mac does not automatically reach this cloud instance. If secure cloud binding is unavailable, run the existing comparison on your own Mac without disclosing the keys. In an interactive **bash** session (run `bash` first on a default-zsh Mac), load them without terminal echo or shell-history values:

```sh
read -r -s -p 'Gemini key: ' GEMINI_API_KEY
printf '\n'
read -r -s -p 'OpenAI key: ' OPENAI_API_KEY
printf '\n'
export GEMINI_API_KEY OPENAI_API_KEY
node worker/scripts/list-provider-models.mjs
```

Do not use `set -x`, print the environment or paste keys into source. Discovery is not a quality test or winner selection. After discovering accessible compatible model IDs, set VOICE_GEMINI_MODEL and VOICE_OPENAI_MODEL (not secrets). Verify official rates for those exact models and create the pricing JSON outside Git as specified in docs/voice/mvp/README.md. Use **one** paired run and **one preserved ledger**, maximum USD 10 total for both models including failures. No automatic fallback or extra paid run is approved:

```sh
node --experimental-transform-types worker/scripts/mvp-benchmark.mjs --max-usd=10 --budget-ledger=/tmp/lifebar-mvp-first-round/budget.sqlite --pricing=/tmp/lifebar-mvp-first-round/pricing.json
unset GEMINI_API_KEY OPENAI_API_KEY
```

Use Node 24+. Missing keys/models/prices fail preflight with zero calls; offline tests are not AI accuracy. The runner cannot enforce account-wide spending by unrelated jobs. Never delete its ledger to obtain a fresh allowance. Historical reports and the old 550 corpus remain dated known data. The 300-case purchase expectations were deliberately updated for the owner's approved history-only purchase rule, not to improve model scores; no paid run has occurred.

## Mac preparation for this stage

A Mac is currently unavailable to the owner and this Linux environment has no Xcode/Swift/Simulator. Install Xcode 16+ on a Mac, launch once to install components, select its command-line tools and download an iOS Simulator runtime. Install XcodeGen and Node 24 (e.g. Homebrew), then use the existing Required Mac verification commands above on the development branch. No extra test framework is needed. Keep generated projects/results ignored. Simulator compilation with CODE_SIGNING_ALLOWED=NO does not verify App Attest or real speech.

First native checks: add/edit/delete a shopping item, mark it Bought and verify a purchase appears without inventory/LifeBar; edit/delete the purchase and Undo; relaunch and repeat the same event; verify legacy quick-update purchases and mixed lifecycle changes undo atomically. Add a separate inventory observation and a separate optional LifeBar, then verify purchase edits do not alter either. Test stale open editors, old-store open/reopen and old Undo using whole-container backup copies. Existing user stores must never be reset to pass a migration check. Run real microphone/Speech, App Attest and subscription checks on a signed iPhone afterward; keep the LLM feature flag false until release gates pass.

## Release configuration still required

Continuous V1 source now includes editable stock/purchase records, recorded-price/spending reports, imports/receipts, list exports, suggestions, reminders/widget, editable web list endpoints and StoreKit flows. These are not a compiled/device-accepted or deployed product claim; see PROJECT_STATUS.md.

Before a release build configure public Info.plist values `LifeBarWorkerOrigin`, `LifeBarVerifierOrigin`, optional `LifeBarProProductIDs` (defaults are com.leisir.lifebar.pro.monthly/yearly), `LifeBarPrivacyURL` and `LifeBarTermsURL`. Public service URLs must be HTTPS. App proxy credentials belong in Keychain via the trusted provisioning flow; provider keys remain server-only. Actual App Attest enrollment/Apple transaction verification service/provisioning and deployment are still missing/unverified release dependencies. No insecure bypass is added to make online features appear functional.

Configure actual App Store Connect monthly/yearly products, subscription group, approved prices/offer policy, signed team/App Group/App Attest capabilities and valid legal pages. Prices shown by the app come from StoreKit; no price or eligibility is invented. Existing server Free/Pro allowances remain inherited values pending final owner pricing/quota review. App Store billing, Apple verification, Cloudflare binding migrations/live sharing and real browser/native collaboration must be tested before shipping. No deployment, account purchase or extra spend occurred in these source stages.
