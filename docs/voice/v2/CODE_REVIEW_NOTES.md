# Implementation review notes — self-inspection, not acceptance

Preserved: existing project/data models, deterministic reducer and ItemOperations writer, local operation receipts/Undo, image/date evidence, manual/legacy voice paths and disabled Feature Flag. No schema reset or branch merge. Shared semantic contract and provider layer are separate from business effects.

Observed limits needing independent review and live/Mac verification:

- Semantic evidence quotes, enums and allowed IDs cannot prove interpretation truth. Wrong-but-valid IDs/actions still require real model evaluation; no mathematical zero-error claim is justified.
- Query-only turns do not currently persist a separate transient conversational focus, and intra-plan newly created IDs are intentionally not model-supplied. Attributes/corrections should be folded into the creation operation; arbitrary later references may require additional supported context work.
- Context is bounded and marks truncation; generic global inventory questions do not yet have a second-pass retrieval tool. Clarification/unfinished rates must reveal this rather than hiding it.
- Multi-row removal rejects without external confirmation, but an actual authorized bulk-clear UI is absent. Real sharing/reminder delivery and actual ordering are not provided by this semantic task. Unsupported actions must not be counted complete.
- The portable grader preserves known-fixture conventions, including strict names/case, unit policies, response substring checks and conservative severe flags. Annotation adjudication is required before using it for paid selection or new acceptance.
- Cloudflare plan-receipt persistence and auth are exercised by offline control tests, not live Cloudflare/Apple/provider interoperability. Pending/failed receipts prevent silent repeat billing; explicit retry uses a new planning attempt and may charge again. Application event receipts prevent repeating inventory writes.
- Swift canonical-snapshot revalidation closes the network-await window but remains uncompiled. Main actor serialization is not a real-device persistence/concurrency test. Signing/verifier configuration and App Group copied-store tests remain required.
- Structured partial consumption marks remainders estimated rather than relabeling old measurements current. Expiry and LifeBar time remain separate from quantities. Date prioritization/old evidence and opening semantics need full Mac and semantic corpus coverage; a model upgrade alone cannot certify them.
- Raw live diagnostics are ignored by Git. Review/redact them before sharing; do not commit secrets or actual household images/transcripts. Server credentials must be configured outside iOS/source.

REVIEW_REPORT.md is intentionally untouched; owner/independent acceptance remains pending. This note does not grant permission to enable, deploy, push or begin the next task.
