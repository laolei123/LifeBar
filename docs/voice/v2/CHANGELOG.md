# V2 scoped changes and provenance

Starting head: 603c899d1257e407fd53c31ab304a1574a7c4c4d, development branch feat/household-shopping-assistant; initial tree clean. Prior work/history retained. No push, branch merge, reset or deployment is authorized/performed.

- Recovered the existing Worker (all worker files) from audited remote phase4 head 7aae224a6a1579d9578d94621aebda8703a8c126, then added V2 route/provider/coordinator modules. Preserved V1 compatibility; did not copy old iOS model/planner/UI wholesale.
- Reused AppAttestAuthorizer.swift and SecureStore.swift from the same head; new VoiceLLMClient supplies exact-byte signing and bounded HTTPS response transport. Added signing configuration in source, not actual Apple provisioning.
- Added Shared/Voice/VoicePlanV2.js as the shared schema/context/reference/evidence boundary. It never accesses storage. Bundled it beside the existing reducer for iOS. No finite-grammar expansion: interpret() is unchanged from starting head.
- Added deterministic replacement/movement/read-only suggestions, optimistic record validation, duplicate/bulk removal guards and estimated stale remainders to the existing executor. Preserved old record IDs, models, local receipt/history/Undo and the disabled Feature Flag.
- Connected the gated voice UI to the LLM client; failures retain text and do not fall back to complex local interpretation. Added native read-only shopping-row projection so outcomes are not represented as a chatbot transcript.
- Added offline V2 tests, actual-provider benchmark and separate dialogue/acceptance cohorts, pricing/usage accounting, model comparison/discovery and a reviewer-attested freeze utility. Transport doubles never feed the live benchmark.
- Added annotation audit/index and real-API blocker/cost reports. Original 550 data remains known; original V1 acceptance artifacts remain historical. New independent data is a reviewer dependency, not a fabricated achievement.

Pending: actual API model comparison and cost, gold adjudication, context-retrieval completeness, actual bulk-confirm/share/reminder capabilities, new independent acceptance, Swift SDK/SwiftData/Apple/device integration and staging auth interoperability. This source candidate is not approved for release.
