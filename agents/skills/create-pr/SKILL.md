---
name: create-pr
description: Prepares a branch, commits changes, pushes, and creates or updates a pull request. Use when the user asks to open a PR or update an existing PR with branch changes.
---

# Create PR

## PR Granularity

Group each PR around one reviewable purpose; it may contain multiple atomic commits. Split independent work into separate PRs even if it shares a branch, and stack only dependent work.

## PR Language and Format

Choose one language for the title's description (the text after the colon) and body prose using the first applicable rule:

1. Use the user's explicit PR language request; otherwise follow explicit repository PR language requirements. Instructions about the conversation language alone do not set the PR language.
2. Otherwise, inspect the user's recent PRs in the target repository (for the authenticated user, use `gh pr list --repo OWNER/REPO --author @me --state all --limit 5 --json title,body`). Only if the user has no PRs there, inspect a few recent PRs by other authors in that repository. Use the predominant language of the title descriptions and body prose, ignoring prefixes and headings.
3. Default to English if history is unavailable or shows no clear language convention.

Apply these rules when revising generated PR text as well. Preserve code and technical identifiers as written.

Use these format defaults, overriding only the fields explicitly prescribed by the user or repository (including required PR templates):

- Use the `commit` skill's Conventional Commit syntax and subject style for the PR title; the PR language rules above govern its description. Keep the prefix in English.
- When sections help review, use English H2 labels and keep any subheadings in English too. A prose language request does not change the prefix or heading labels.

## PR Title

Name the concrete outcome that best explains the full diff against this PR's base. A reviewer scanning the PR list should recognize the affected area and what will change there.

For example, if changing how a CLI loads settings fixes session recovery, use `fix(cli): restore sessions after restart` or `fix(cli): 再起動後にセッションを復元する`. Explain the settings change in the body.

If another major effect changes who should review the PR or what they need to assess, name it in the title too. A useful test is whether someone could approve the main change and still need to review that effect separately. Revisit PR Granularity if the changes warrant separate decisions.

## PR Body

Lead with what the PR changes as a whole and why it matters. A reviewer who reads only the title and opening should understand the proposal before reaching any supporting example, investigation history, or measurement.

Cover removals and side effects that affect correctness, compatibility, security, or rollout. If similar cases have different outcomes, explain what determines the result in each case. Describe safeguards in terms of what they actually check.

When access or trust changes, follow the affected code or data from its source to where it is used. Explain who controls it, where it runs or takes effect, and which permissions apply at each point that matters for review.

Explain the reasoning behind non-obvious decisions. When several causes produce the same symptom, show how each leads to the failure and why each fix is needed.

Keep only details that help reviewers understand the problem, evaluate a decision, or assess the impact. A short paragraph often suffices for a focused change. Cut repetition, file inventories, implementation walkthroughs, and work logs.

Leave routine CI status to GitHub checks. When testing adds context beyond CI, describe what you observed and any important verification gaps. For comparisons, identify the actual baseline and limit claims in both title and body to what the measurements support. Omit routine command lists and skip the Testing section when it adds no context unless the template requires it.

## PR Artifacts

Some reviewers cannot open PR artifacts. Keep the PR reviewable without them. For example, an artifact can hold the full benchmark report while the body gives the baseline, result, and limitations.

Publish a new artifact only if the user explicitly requests or approves it. If you recommend one, briefly explain in chat what it would show and how it would help reviewers. Proceed with the PR without waiting for a reply.

When updating a PR, you may refresh stale evidence in an existing artifact without a separate request. This exception applies only if the purpose stays the same and you have verified that the authenticated user both opened the PR and created that artifact.

## Workflow

1. Inspect the current branch, status, target repository, and push remote. Check for an open PR matching the target repository and head repository/branch.

2. Use the repository's default branch as the base unless the user, the matching PR, or the stack specifies another target. Create a feature branch when working on the default branch; otherwise reuse a suitable branch. Follow repository branch naming conventions.

3. Review local changes (staged, unstaged, and untracked) and the complete PR diff against the intended base. Keep unrelated changes, temporary files, secrets, generated junk, and debug-only edits out of the PR.

4. Commit the intended changes with the `commit` skill. Run the relevant checks required by the change and repository, reusing results that still apply.

5. Read any existing PR text and required template. For broad diffs, privately summarize the before and after for each affected workflow. Identify who is affected, what they must do differently, and what can fail. Draft the title and body around the differences that affect review.

6. Review the finished draft in both directions and correct it before returning or publishing it.

   - From diff to draft, check that each consequential change is covered. Use removed paths and changed test expectations to catch omissions. Preserve useful context from the existing description.
   - From draft to diff, test each claim against the implementation and evidence, including reused text. Look for a counterexample before generalizing across inputs or environments. Trace operational instructions as written, checking prerequisites and defaults.
   - Read the title alone for each affected reviewer. If a major effect is visible only in the body, revise the title so they can recognize it in the PR list. Check that the opening explains the whole change and its purpose before giving supporting details.

7. When visual evidence helps review and `gh pr create --help` lists `--attach`, attach real local screenshots or short videos to the PR body. Prefer Markdown references to local paths so alt text survives upload. For an existing PR, use `gh pr edit`. Post a separate comment only if requested. See the [attachment documentation](https://gh.io/gh-attach).

8. Confirm the base and head match the reviewed diff, then publish:

   - Use `--body-file` (file or stdin) for multiline bodies. Do not encode line breaks as literal `\n` sequences in `--body`.
   - Use `gh-stack` only when requested or when the branch is already stacked; follow its skill for branch relationships and publication. Apply the same review to generated titles and bodies, preserving stack footers.
   - For an ordinary PR, push to the selected remote and create the PR with the prepared title and body, or update the matching open PR.
   - Once the PR exists, follow the `gh-pr-artifact` skill for authorized artifact changes. For a refresh, use `edit` with the verified artifact number and the commit the evidence describes. `publish` can create a new artifact if the original is missing.

9. Report the PR URL and current validation status. Report any artifact changes or failures separately. If publishing fails, inspect the error and remote state before retrying only the unfinished operation. A partial attachment failure can leave a successfully created PR.
