# Final MVP scope reconciliation

This pass supersedes the four-engine, quantitative Phase 1.5 product direction while preserving its sound persistence, App Group, transaction/history/Undo, assets, evidence and testing infrastructure.

- Active selection/calculation is Expiry or Cycle, one time-based LifeBar. Stored consumption/usage data is retained; compatibility calculations move under `Shared/Compatibility`.
- New input rejects stock amounts, calibration and mileage tracking. Manual name/date edits preserve old counters and original evidence.
- Completion/presence have explicit semantics: unknown historical dates remain unknown; absence is not proof of utilization/savings. Presence confirmation cannot reset expiry.
- Basic manual entry/edit/completion/opening correction/reset/Undo is exposed in the existing app without AI. No forced category, date or daily event entry.
- The native Speech controller is reused from the preserved Phase 3B branch with independent local command/review/application paths. Simple requests and the three supplied examples are covered by written tests. Rich language/photo/receipt integration remains pending.
- All four themes share the same views and interactions. No punitive/game/stock dashboard was added. Further polish and hardware/accessibility checks remain.
- Secondary-feature code remains preserved on its existing branches; its old quantitative interfaces require adaptation before merge.
- No user data/store/history is deleted. New format-v2 record fields are optional; the existing migration strategy and frozen Phase 1 fixtures remain.

Actual static results, unverified behavior and remaining implementation are recorded in [verification](docs/VERIFICATION.md). The target journeys and real-device evaluation protocol are in [acceptance](docs/MVP_ACCEPTANCE.md). There is no production-readiness or benchmark claim.
