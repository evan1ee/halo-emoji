# ADR-0019: Evaluation data consent and retention

- **Status:** Accepted. The 30-day and 12-month periods are **pending Halo Privacy Policy approval**.
- **Date:** 2026-12-09

## Context

[ADR-0017](ADR-0017-ai-service-hosting-and-data.md) set no retention by default and explicit opt-in logging. The
retention periods, withdrawal and use of collected content needed defining.

## Decision

1. **Authority.** Halo's official Privacy Policy is the authoritative retention policy. Halo FX makes **no independent
   retention commitments**: where this ADR and the policy differ, the policy wins and this ADR is updated.
2. **Default.** Raw prompts and outputs are not persisted. Requests are processed in memory; operational logs carry
   metrics only (latency, validity, repairs, token counts, error codes), never prompt text or recipes.
3. **Opt-in.** Evaluation logging is **disabled** unless the user explicitly opts in. Evaluation content (prompt, brief, recipe outputs, the user's rating) is collected only after explicit
   opt-in in the Halo app, recorded with the consent version and time.
4. **Retention.**

   | Data | Proposed maximum (pending policy approval) | Identifying |
   |---|---|---|
   | Opt-in evaluation samples | 30 days | Pseudonymous (a per-user key, not the Matrix id) |
   | Aggregated analytics (counts, rates, latency distributions) | 12 months | No |
   | Operational metrics without content | Per the policy | No |

5. **Withdrawal.** Users can withdraw at any time in the app. Withdrawal stops collection immediately and triggers
   deletion of that user's samples under the applicable deletion policy; aggregates already computed are not personal
   data and remain.
6. **No training.** Collected content is not used to train or fine-tune models without separate, explicit consent.
   Provider settings that would allow providers to train on requests are turned off.

## Consequences

- Evaluation sets combine opt-in samples (≤ 30 days old) with synthetic and team-written prompts, which have no
  retention limit.
- The service needs a consent check on each request (a claim in the user-scoped token) and a deletion job keyed by the
  pseudonymous user key.

## Alternatives considered

- **Longer sample retention for regression sets.** Rejected: regression sets are built from synthetic prompts instead.
