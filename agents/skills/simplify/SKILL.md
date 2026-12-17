---
name: simplify
description: Simplify changed code in place or review it for unnecessary complexity. Use for code cleanup and overengineering checks.
---

# Simplify

## Implementation scope

When changing code, meet the full request and leave unrelated code alone. Preserve behavior callers rely on unless the request changes it.

Prefer designs that eliminate a decision or avoid keeping two values in sync. Reuse project code or platform features when the behavior matches. Add options, abstractions, or dependencies only for a current need.

Judge simplicity by what maintainers must understand and change across the affected code. A shorter function can push the same decision into every caller.

## When invoked

Simplify in place by default, including when invoked by name alone or with just a target. For a review, assessment, or suggestions, report findings only unless the user also asks for fixes.

Focus on the named target or the current task's changes. Otherwise, use the uncommitted changes. If the target is unclear, ask. Before a commit, stay within the intended changes and respect partial staging.

Look for redundant branches, stored values that can be derived, and avoidable work such as repeated scans or reads. Prefer clear names and straightforward control flow. Share a rule when callers must agree. Keep independent rules separate even when they look alike.

Check what removal would break. A wrapper may handle validation or errors. Public or dynamically loaded entry points can have no visible callers. Preserve side effects, accessibility, and distinct test coverage.

When editing, apply clear improvements directly and leave uncertain cases alone. Recheck the diff and refine it while there is a concrete benefit. Verify the affected behavior with relevant project checks. Briefly summarize changes, checks, and any unresolved risks.

For a review only, give each finding's location, simpler alternative, maintenance benefit, and evidence that behavior would hold. Correct code can still be simpler. If nothing qualifies, leave the code alone and say so.
