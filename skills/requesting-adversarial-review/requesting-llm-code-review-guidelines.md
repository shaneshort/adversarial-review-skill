# Requesting LLM Code Review Guidelines

## Purpose

A good code-review request should give the reviewer enough context to understand the change, assess its real-world impact, and perform a complete adversarial review **without steering it toward the implementation agent's conclusions**.

The requesting agent should optimize for:

- clear intent;
- precise scope;
- reproducible code state;
- useful validation evidence;
- explicit constraints and dependencies;
- minimal bias;
- minimal duplicated work;
- one comprehensive review round where possible.

The request should help the reviewer answer:

> What changed, what is supposed to remain true, what evidence already exists, and where should independent scrutiny be applied?

It should **not** attempt to convince the reviewer that the change is correct.

---

# 1. Identify the Exact Code State

Always identify the code being reviewed precisely.

Provide, where available:

- repository or project;
- branch;
- commit or revision;
- merge request / pull request identifier;
- base branch or comparison point;
- relevant stacked or dependent changes.

Example:

```text
Review target:
- branch: feature/parcel-size
- commit: abc1234
- base: main
- MR: !42
```

Do not ask for review of an ambiguous moving target when a stable revision can be provided.

If validation was performed against a different revision, say so explicitly.

---

# 2. State Intent, Not a Defense

Explain what the change is intended to accomplish.

Good:

```text
Intent:
- Preserve parcel_size through configuration generation and loading.
- Use parcel_size to distinguish standard parcels from oversized parcels.
- Keep existing behavior unchanged for parcels without the new field.
```

Avoid:

```text
This implementation is correct because...
```

or:

```text
The race cannot happen because...
```

The reviewer needs the required behavior, not the implementation agent's argument for why the code satisfies it.

Author explanations may be useful context, but should not become the reviewer's starting conclusion.

---

# 3. Define Expected Invariants

List behaviors or contracts that should remain true after the change.

Examples:

```text
Expected invariants:
- Existing configuration files without parcel_size remain valid.
- Parcel classification remains deterministic.
- Existing API responses remain backward compatible.
- No migration is required.
```

Prefer observable behavior and contracts over implementation details.

These invariants give the reviewer something concrete to challenge.

---

# 4. Turn Concrete Claims Into Explicit Assertions

If the implementation relies on a concrete claim, expose it clearly.

Examples:

```text
Relevant claims:
- There are three independent places that classify parcel size.
- All generated configuration flows through ConfigLoader.
- This change must remain compatible with version 2.x clients.
- MR !41 depends on this behavior.
```

Counts, named call sites, supported versions, compatibility guarantees, exclusions, and ordering requirements should be explicit.

Do not bury important claims in prose.

The reviewer should be able to turn each claim into a review assertion.

---

# 5. Describe Scope and Material Constraints

Tell the reviewer what matters operationally.

Useful context includes:

- whether the system is safety-critical or best-effort;
- expected scale;
- expected concurrency;
- latency sensitivity;
- data-loss tolerance;
- security or trust boundaries;
- backwards-compatibility requirements;
- deployment model;
- supported platforms or versions;
- whether failures are automatically retried;
- whether a change is reversible.

Example:

```text
Operational context:
- Internal publishing application.
- Requests are low-volume.
- A transient failed publish can be retried manually.
- Silent data loss is unacceptable.
- Sub-second latency is not important.
```

This helps the reviewer distinguish material defects from theoretical imperfections.

Do not exaggerate risk merely to make the reviewer more thorough.

---

# 6. Identify Integration Boundaries

Call out boundaries that the change crosses.

Examples:

- serialization/deserialization;
- database persistence;
- API contracts;
- queues;
- RPC;
- generated configuration;
- filesystem formats;
- external services;
- authentication/authorization boundaries;
- caches;
- background workers.

Example:

```text
Relevant path:
source JSON
  -> generator
  -> YAML
  -> config loader
  -> parcel classifier
  -> carrier selection
```

Do not claim that the boundary is correct. Merely identify it.

This gives the reviewer a map without pre-solving the review.

---

# 7. Identify Dependencies and Merge Ordering

If the change interacts with another open or pending change, state that explicitly.

Provide:

- dependency identifier;
- relationship;
- expected merge order;
- whether either branch should work independently;
- whether the branches touch the same logic.

Example:

```text
Dependencies:
- MR !41 consumes the classifier changed here.
- !42 is expected to merge first.
- Both branches modify parcel classification logic.
```

Do not assume the reviewer will infer stacked-change relationships from commit history alone.

---

# 8. Report Validation Already Performed

Provide concise, scoped validation evidence.

Include:

- command or validation type;
- result;
- code state;
- relevant environment;
- whether the validation is broad or targeted.

Example:

```text
Validation already performed on commit abc1234:

- unit tests: PASS
- parcel package tests: PASS
- integration/config-loader tests: PASS
- static analysis: PASS
- race detector on affected package: PASS
- full end-to-end suite: NOT RUN

Environment:
- Linux amd64
- Go 1.x
```

Do not force the reviewer to rediscover what has already run.

Do not merely say:

```text
Tests pass.
```

if meaningful scope information is available.

---

# 9. Do Not Ask for Ritual Re-Execution

If validation has already been performed, explicitly tell the reviewer to treat it as scoped evidence.

Recommended wording:

> Validation listed above has already completed successfully for the stated code state and environment. Do not rerun it merely for confirmation. Run additional validation only when a specific review hypothesis requires it, and prefer the narrowest targeted check that can resolve that question.

This avoids wasting time on full-suite reruns that produce no new information.

If your environment requires independent verification regardless of prior evidence, state that separately.

---

# 10. Disclose Known Uncertainties Without Prejudging Them

If the implementation agent is genuinely uncertain about something, say so.

Good:

```text
Known uncertainty:
- The external API documentation is ambiguous about whether an omitted field and an explicit null are equivalent.
```

Avoid:

```text
Potential bug:
- This probably breaks null handling.
```

unless there is already evidence supporting that conclusion.

The goal is to expose uncertainty without converting it into a leading accusation.

---

# 11. Distinguish Constraints From Preferences

Tell the reviewer which choices are mandatory and which are merely preferred.

Example:

```text
Constraints:
- Must remain backward compatible.
- Cannot introduce a new external dependency.

Preferences:
- Prefer the existing loader abstraction if practical.
- Avoid widening the public API.
```

A reviewer should challenge preferences when a better solution exists.

It should not casually violate hard constraints.

---

# 12. Do Not Dump Implementation Chain-of-Thought

Do not provide a long narrative of how the implementation agent reasoned its way to the solution.

That can anchor the reviewer and reduce independence.

Prefer:

- intent;
- invariants;
- relevant facts;
- constraints;
- evidence;
- known uncertainties.

Avoid lengthy argumentation such as:

```text
I first considered A, then B, but decided C because...
```

unless the rejected alternatives are themselves important constraints or prior architectural decisions.

---

# 13. Do Not Hide Known Material Problems

Independence does not mean withholding known defects.

If the requesting agent already knows of a material unresolved problem, disclose it explicitly.

Example:

```text
Known blocking issue:
- Existing configurations generated before version X are not yet migrated.
```

Do not ask the reviewer to "discover" an already known blocker as a test.

However, distinguish known facts from suspicions.

---

# 14. Ask for a Comprehensive First Pass

The review request should explicitly require review-to-saturation before response.

Recommended wording:

> Perform a comprehensive adversarial review before responding. Maintain candidate findings internally, complete the relevant review passes, try to falsify serious findings, and return one consolidated set of material defects and direction/shape challenges. Do not drip-feed additional issues across avoidable review rounds.

This is especially important for LLM reviewers that otherwise tend to stop after finding the first few issues.

---

# 15. Require Materiality

Recommended wording:

> Report only issues with realistic operational impact. Do not report semantic purity issues, style preferences, theoretical edge cases, or extremely unlikely failures unless their consequences justify developer attention in the context of this system.

This should align with the reviewer's materiality policy.

---

# 16. Request Independent Review, Not Agreement

Do not ask:

```text
Please verify that this implementation is correct.
```

Prefer:

```text
Independently review this change for material defects, incorrect assumptions, integration failures, and design decisions that require clarification.
```

The reviewer should feel free to challenge the implementation's assumptions.

---

# 17. Ask the Reviewer to Inspect Beyond Changed Lines

Recommended wording:

> Follow relevant callers, callees, serialization boundaries, state transitions, dependent changes, and subsystem gates where needed to establish impact. Do not restrict review to changed lines.

This prevents shallow diff-only review.

---

# 18. Request Explicit Re-Review Attribution

For follow-up reviews, tell the reviewer to classify new findings.

Recommended wording:

> For any finding raised during re-review, classify it as:
> - unresolved from the prior review;
> - regression introduced by remediation;
> - newly relevant because context changed;
> - previously present and missed during the initial review.

This discourages drip-feeding and makes reviewer quality auditable.

---

# 19. Keep the Review Request Compact

More context is not always better.

Prefer structured, high-value information over a long narrative.

A review request should normally contain:

1. target revision;
2. intent;
3. expected invariants;
4. operational context;
5. concrete claims;
6. dependencies;
7. validation evidence;
8. constraints;
9. known uncertainties;
10. review instructions.

Do not attach or paste large unrelated logs, test output, documentation, or repository context unless it is relevant to a concrete review question.

Let the reviewer pull additional context when needed.

---

# 20. Recommended Review Request Template

```text
Please perform a comprehensive adversarial code review of the change below.

## Review target

Repository/project:
Branch:
Commit/revision:
Base:
MR/PR:
Dependent/stacked changes:

## Intent

- <what behavior is being introduced or changed>
- <what problem this solves>

## Expected invariants

- <behavior that must remain true>
- <compatibility requirement>
- <state/data invariant>

## Operational context

- <system purpose>
- <risk profile>
- <scale/concurrency>
- <failure/retry behavior>
- <important security or integrity boundaries>

## Relevant integration/data-flow boundaries

- <producer -> serializer -> loader -> consumer>
- <API/database/queue/RPC/etc.>

## Concrete claims to verify

- <counted/named implementation claim>
- <compatibility claim>
- <supported-version claim>
- <ordering/dependency claim>

## Dependencies / merge ordering

- <related MR/PR/branch>
- <required interaction or merge order>

## Constraints

Hard constraints:
- <constraint>

Preferences:
- <preference>

## Validation already performed

Code state:
- <commit/revision>

Environment:
- <platform/runtime/build configuration>

Results:
- <test/check>: PASS
- <test/check>: PASS
- <suite not run>: NOT RUN

Treat these results as scoped evidence for the stated code state and environment.
Do not rerun them merely for confirmation.
Run additional validation only when a specific review hypothesis requires it, and prefer the narrowest targeted check capable of resolving that question.

## Known uncertainties

- <genuine unresolved fact or ambiguity>
- none

## Review requirements

- Review independently; do not assume the implementation or change description is correct.
- Report only material issues with realistic operational impact.
- Distinguish defects from direction/shape challenges.
- Follow relevant callers, callees, transformation boundaries, subsystem gates, and dependent changes as needed.
- Convert concrete claims above into explicit review assertions.
- Maintain candidate findings internally and try to falsify serious findings before reporting them.
- Perform a fresh completeness sweep before responding.
- Return one consolidated review rather than drip-feeding avoidably discoverable findings.
- Do not duplicate completed validation unless it can provide new information.
- If additional execution is needed, prefer targeted validation over broad suites.
- End with explicit blocking findings, direction decisions required, residual material risks, and disposition.
```

---

# 21. Re-Review Request Template

```text
Please re-review the remediation for the previous findings.

## Review target

Previous reviewed revision:
Current revision:
Changes since previous review:

## Previous findings

1. <finding>
2. <finding>

## Remediation summary

1. <what changed for finding 1>
2. <what changed for finding 2>

## Validation already performed

- <targeted validation>: PASS
- <other relevant check>: PASS

Treat these results as scoped evidence and do not rerun them without a review-driven reason.

## Re-review requirements

Focus on:
- whether the previous findings are fully resolved;
- regressions introduced by remediation;
- affected contracts and integration paths.

Do not casually reopen unrelated unchanged code.

If another material finding is identified, classify it explicitly as:
- unresolved;
- remediation regression;
- newly relevant because context changed;
- previously present and missed during the initial review.

If a previously present issue is discovered, perform another completeness sweep before responding so that it does not become another avoidable review round.
```

---

# Completion Checklist for the Requesting Agent

Before asking for review, confirm:

- [ ] I identified the exact code revision.
- [ ] I described intent without arguing that the implementation is correct.
- [ ] I listed important invariants.
- [ ] I provided enough operational context for materiality decisions.
- [ ] I exposed important integration and transformation boundaries.
- [ ] I turned concrete claims into explicit assertions.
- [ ] I disclosed dependent or stacked changes and merge-order requirements.
- [ ] I listed validation already performed with scope and environment.
- [ ] I told the reviewer not to repeat validation without a concrete reason.
- [ ] I distinguished hard constraints from preferences.
- [ ] I disclosed genuine known uncertainties.
- [ ] I disclosed any known material blocker.
- [ ] I did not dump unnecessary implementation reasoning or unrelated context.
- [ ] I asked for a comprehensive, consolidated first review.
- [ ] I asked the reviewer to report material impact, not theoretical defects.
- [ ] For re-review, I provided the prior findings and exact remediation state.

---

# Summary

The requesting agent should make the reviewer's job easy **without making its conclusion easy**.

Provide:

> **facts, intent, constraints, evidence, and reviewable claims**

Avoid:

> **persuasion, duplicated work, vague context, and conclusions disguised as facts**

The goal is to create the conditions for an independent, high-recall internal review and a high-precision external result.
