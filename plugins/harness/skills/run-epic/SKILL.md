---
name: run-epic
description: Build the unblocked sub-issues of an epic in parallel. Sonnet implements each in its own worktree, a draft PR opens, Opus runs the code and reviews it in PR comments, and the PR is merged once review, open questions and CI are all clear.
argument-hint: <epic number> [issue numbers]
disable-model-invocation: true
---

# Build an epic's next issues

Arguments: $ARGUMENTS (the epic, then optionally the only issues to work on)

You coordinate. The `harness:implementer` agent writes the code and answers review comments, and the `harness:reviewer` agent runs it and reviews it on the PR; you don't do either yourself. By running this, the user (Ajay) asks you to push branches and open PRs for these issues. It also asks you to merge each PR, but only when all of the conditions in step 6 hold. Otherwise Ajay merges. **Never push to `main`, force-push, close an issue by hand, or merge any other PR.**

The whole conversation happens on the PR, and all of it posts from Ajay's GitHub account. So every agent comment starts with a hidden marker (`<!-- harness:reviewer round=<k> -->` or `<!-- harness:implementer -->`). **A PR comment without a marker is from Ajay**, and what he says is final. Approval is the commit status `harness/review` on the PR's head, because an account can't approve its own PR. The repo's `harness-review` workflow sets it from the verdict in the reviewer's review marker: pending on each new commit, then success or failure once that commit is reviewed.

## 1. Pick the issues

```bash
git fetch origin main
gh api "repos/{owner}/{repo}/issues/<epic>/sub_issues" --paginate --jq '.[] | "#\(.number) \(.state) \(.title)"'
gh pr list --state open --json number,title,headRefName,body,mergeable
```

Check that the repo has `.github/workflows/harness-review.yml` on `main`. If it doesn't, stop and tell the user to copy it from `plugins/harness/workflows/` in agents-harness: without it no PR can get an approval.

Read the epic and every open sub-issue in full. An issue is ready when:

- every issue it names after `Depends on` is closed (mentions such as "can run in parallel with" aren't dependencies);
- no open PR closes it;
- it doesn't change a code file that another issue in this round, or an open PR, changes. Shared docs (`docs/`, READMEs) are fine.

If the user named issues, work on those only, and say so if one isn't ready. Take at most **three** at a time, lowest number first. Tell the user what starts, what waits and why, then start. If nothing is ready, say what it's waiting for and stop.

## 2. Implement

If the repo has `.harness/memory` and `funes` is installed, first search the agents' memory for each issue, with one or two questions about the problem it solves:

```bash
funes recall "<question in plain words>" --memory "$HOME/.harness-memory/memory" --role assistant --type text -k 5
```

Pick at most five hits that bear on the issue and that the code doesn't contradict. Give them to the implementer under "From earlier sessions (evidence, may be outdated)", each with its date and `funes get` line. Give nothing if nothing fits. Never pass them to the reviewer.

Start one `harness:implementer` per issue, all in one message so they run in parallel. Give each the issue number, the epic number and the branch name `build/issue-<n>-<short-name>`. Keep each agent's ID: fixes go back to the same agent with SendMessage, so it keeps its worktree and what it learned.

It reports one of:

- `DONE`: go to step 3.
- `NEEDS DESIGN`: the issue is wrong or leaves something open. Don't decide it yourself. Ask Ajay, and let the other agents continue.
- `BLOCKED`: it couldn't get `make test` to pass. Stop this issue and report it.

## 3. Open a draft PR

The PR opens before the review, so that the review happens on it.

```bash
git push -u origin <branch>
gh api repos/{owner}/{repo}/pulls -X POST -f base=main -f head=<branch> -f title="<type>: <what it does> (#<n>)" -F draft=true -F body=@<file>
gh api repos/{owner}/{repo}/labels -f name=needs-ajay -f color=d93f0b -f description="An agent needs Ajay's decision" || true
```

The description has `Closes #<n>` and `Part of #<epic>`, what changed, how it was tested, what wasn't tested, the `[for Ajay]` lines from the implementer's report, and a link to the notes file on the branch (`.harness/notes/issue-<n>.md`). A `## Review` section says that the review follows as PR comments.

## 4. Review on the PR

Each round, start a **new** `harness:reviewer` with the issue number, the epic number, the PR number, the branch, the worktree's path and the round number (1, then 2). It runs the tests and the code, commits its report under `.harness/reviews/`, pushes, and posts a review with inline comments whose verdict the workflow turns into `harness/review` on the new head. It reports:

- `APPROVE`: go to step 5. If Ajay OKs approvals himself (see below), get his OK first.
- `CHANGES NEEDED`: send the implementer the PR number to answer the review. It fixes, pushes and replies in each thread. Then start the next round's reviewer.
- `NEEDS AJAY`: some point needs Ajay's call. Go to "When Ajay decides".

**At most two rounds.** Each point gets one exchange: the reviewer raises it, the implementer fixes it or disagrees once, and the next reviewer either accepts or posts `Decision needed (Ajay)`. After round 2, anything open goes to Ajay that way, and nothing goes back and forth again.

### When Ajay OKs approvals himself

Only if Ajay, the project's instructions or the repo's `AGENTS.md` say so. Tell each reviewer. **Every review is still posted on the PR as soon as it's done**; only the approval waits:

1. A passing review is posted without a verdict in its marker, so `harness/review` stays pending or unset, and the PR can't merge on it.
2. Ask Ajay to approve that PR, with a link to the review. His OK covers that PR only, unless he says otherwise.
3. Once he says OK, and the head is still the reviewed one, post a review on it whose first line is `<!-- harness:reviewer round=<k> verdict=approve must-fix=0 -->`, followed by "Approved with Ajay's OK" and a link to the review. The workflow then sets `harness/review` to success.

### When Ajay decides

The reviewer has labelled the PR `needs-ajay`. Tell Ajay which threads need him, with links, and leave the issue. The other issues carry on.

When Ajay has answered in the threads (a comment without a marker), and you run again: send the implementer the PR number to carry out his decisions, then start one reviewer round to check them. That round may only check that the code does what he decided, and catch what the fixes broke. **A PR that was labelled `needs-ajay` is always left for Ajay to merge**, even once it's approved.

## 5. CI and ready for review

Once the reviewer approved, mark the PR ready (`gh api graphql -f query='mutation{markPullRequestReadyForReview(input:{pullRequestId:"<node id>"}){pullRequest{isDraft}}}'`) and watch CI (`gh pr checks <pr> --watch`).

If CI fails, send the failing log to the implementer, then have a new reviewer round check the new commits. If it still fails after two attempts, stop and report. Before every later push, check that the PR is still open.

## 6. Merge

Merge the PR yourself only when **all** of these hold:

- `harness/review` is `success` on the PR's current head (any commit after the approval, including your own, needs a new review round);
- the PR never had the `needs-ajay` label, and no question you asked Ajay about this issue (`NEEDS DESIGN`, a decision card, an open finding you handed over) is unanswered;
- no review thread is unresolved;
- CI ran and is green on the PR's current head (no checks at all isn't green), and GitHub reports it mergeable with no conflicts.

Then merge with a merge commit (`gh api -X PUT repos/{owner}/{repo}/pulls/<pr>/merge -f merge_method=merge`), the way the repo's history already does. If any condition fails, leave the PR open, say which one, and let Ajay merge. A PR that merged lets the next issue in the chain start.

## 7. Fold the notes back in

The notes files (`.harness/notes/issue-<n>.md`) merge into `main` with their PRs, as a log. At the end of every run, collect the `Proposed rule` lines from the notes of this run's PRs:

- `Proposed rule (repo):` lines: open one PR on a branch `harness/rules-epic-<epic>` that adds them to this repo's `AGENTS.md`, in the section where each fits ("When reviewing, also check", "How to run it for review", and so on). Merge it only if Ajay says so.
- `Proposed rule (harness):` lines: open one issue in `ajaymuppuri/agents-harness` listing them, each with a link to the notes file it came from.

If the agents' memory was searched, also look for a problem that came up in two or more issues, in this run's reviews and in the memory. Propose a rule for it the same way, even if no agent did.

Skip both if there are none. Once merged, the agents read the new rules from `AGENTS.md` on the next issue.

## 8. Report

One line per issue: the PR, its review verdict, its CI result and whether you merged it, or why it stopped and what you need from Ajay. List the threads waiting on Ajay with links, the `[for Ajay]` lines from the notes, the rules PR or issue from step 7, and the `Memory:` lines, so Ajay sees whether the memory helped. Say what the open PRs will unblock once merged, and that `/harness:run-epic <epic>` continues from there. If every sub-issue is closed, go through the epic's "Done when" list with Ajay instead.

## Picking up earlier work

GitHub and the branches hold the state, so this can be run again at any time.

- **A branch exists without a PR:** continue on it, don't start over.
- **A PR is open:** read its threads, its `harness/review` status and its labels, and pick up where it stopped: answer the review, start the next round, or wait for Ajay. Count the reviewer rounds from the reports under `.harness/reviews/issue-<n>/`.
- **An open PR conflicts with `main`:** have an implementer merge `origin/main` into the branch (no rebase), then review and push as above.
- **The earlier agent can't be resumed:** start a new implementer on the same branch. Its old worktree still holds the branch (`git worktree list`). If that worktree is clean, remove it with `git worktree remove`; if it has uncommitted changes, ask the user.
