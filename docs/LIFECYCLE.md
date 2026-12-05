# Two time-based engines

**Expiry:** one-time expiration, validity, freshness or period-after-opening. The earliest applicable recorded date wins; an evidenced opening period may shorten the primary window without editing any original date. Sell By and purchase dates are not consumer expiry. Manufacturer dates, user dates and estimates have distinct labels. No LifeBar certifies product safety.

**Cycle:** recurring maintenance, replacement or optional replenishment timing. An explicit user reminder takes precedence; then an estimated window, then an interval after recorded completion. A reset records one new completion and starts the next interval. An interval without an anchor does not invent the previous completion.

An optional replenishment window can use completion dates only after opt-in and at least three observed intervals. It uses a broad variation margin and excludes extreme intervals; it does not reconstruct missing events or predict stock quantities. It is never applied automatically to safety-sensitive products. Ordinary completion and routine replacement are neutral/positive.

Progress is elapsed time relative to the relevant recorded start/deadline. Estimates may have lower/upper time-progress bounds, rendered as a soft band or segmented range without numerical percentages. This range is timing uncertainty, not remaining stock. Unknown timing uses a neutral track and no percentage. No daily database writes or automatic resolution/deletion occur at zero.

Date-only expiry remains current through its labeled day in its recorded time zone (exclusive end next day), including DST. A user Cycle reminder starts on its chosen day, rather than shifting to tomorrow. Badges display the original civil date, not the exclusive expiry boundary. Travel does not reinterpret a printed date. Ambiguous regional dates remain unresolved.

Freezing, thawing, opening and storage changes are separate facts. They never extend an original printed date. A reached Use By date remains explicit even when frozen. Unknown/product-specific guidance remains unknown. The storage-resource interface is not a shipped FoodKeeper integration.

The four-case stored raw enum and quantitative evaluator under `Shared/Compatibility` are historical compatibility code. Active `LifecycleEngine` has exactly two branches and never calculates grams, percent consumed or remaining mileage.
