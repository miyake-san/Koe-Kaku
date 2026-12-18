---
description: Guardrails for audio/dictation lifecycle, Swift concurrency, model restoration, and deterministic tests.
paths:
  - "TypeWhisper/**/*"
  - "TypeWhisperTests/**/*"
---

# Audio Lifecycle, Swift Concurrency & Regression Tests

## Audio & Dictation Lifecycle
- Inspect queued work when a session stops, cancels, or invalidates; guard against stale callbacks restoring resources or mutating newer sessions (generation checks + execution-time cancellation).
- Match cleanup against side effects actually performed for the active session, even if preferences changed before the session ended.
- Trace asynchronous completions (delayed media-control responses, device changes, late callbacks arriving after stop), not just invocation order.
- Preserve recorded audio needed for recovery until the user discards it or the retention policy expires it.

## Swift Concurrency & Model Lifecycle
- Verify actor isolation, `@MainActor` UI updates, task cancellation, and callback ownership across service/session boundaries.
- Inspect shared state around `await` suspension points and identify concrete interleavings before assuming safety.
- Guard model restore/unload paths against stale completions or silent downloads triggered during passive restoration.

## Regression Tests
- Prefer controlled state transitions, explicit synchronization, and injectable dependencies over short wall-clock sleeps in async tests.
- Cover queued work, late callbacks, cancellation, and exhausted retry budgets where relevant.
- Keep assertions locale-independent unless localization is explicitly under test.
- Watch launch performance (`docs/launch-performance.md`); avoid adding synchronous startup work on the launch critical path.
