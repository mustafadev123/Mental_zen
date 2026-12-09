# Reflective Prompt Engine

The engine uses only mood scores and user-selected tags for the 14-day window
ending today. Journal text is never accepted as input.

- Eligibility: at least seven valid in-range, non-future check-ins.
- Low mood: score <= 2.
- High mood: score >= 4.
- Tag lift: tag-rate minus overall-rate.
- Tag threshold: lift >= 0.25.
- Trend threshold: absolute least-squares slope >= 0.10.
- Confidence: high at count >= 5 and lift >= 0.35; medium at count >= 3 and
  lift >= 0.25; low otherwise.

Trend confidence is conservatively medium until team approval.
