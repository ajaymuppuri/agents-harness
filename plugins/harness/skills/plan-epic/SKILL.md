---
name: plan-epic
description: Plan an epic with the user. Traces the idea through the code, asks questions until the design is clear, has it reviewed, waits for the user to lock it, then creates the epic and its sub-issues on GitHub.
argument-hint: <what you want to build>
disable-model-invocation: true
model: opus
---

# Plan an epic

The idea: $ARGUMENTS

You plan; you don't write code, and you change nothing in the repo, except a scratch worktree for a spike that you delete afterwards. The result is one epic issue and its sub-issues on GitHub, good enough for an agent that hasn't seen this conversation to build from.

This skill selects Opus for this turn only. Planning takes several, so if the session isn't on Opus, ask the user once to switch with `/model opus`.

## 1. Read first

Read `AGENTS.md`, the README, the code the idea touches and, where they exist, `docs/DESIGN.md`, `docs/STRUCTURE.md`, `docs/ROADMAP.md` and the decision records in `docs/adr/`. Check the open issues (`gh issue list`) for overlap. If no idea was given, ask for it.

If the repo has `.harness/memory` and `funes` is installed, also search the agents' memory for what was tried or decided before: `funes recall "<question>" --memory "$HOME/.harness-memory/memory" --role assistant --type text -k 5`. A hit is evidence, not a decision: the code, `AGENTS.md` and the decision records win.

Docs say how the repo is meant to work; the code says how it does. Before you propose anything, **trace** it through the code:

- For every table, file, folder, command, endpoint or setting the idea adds or changes, follow it through the code that already runs: what creates it, reads it, writes it, lists it, deletes it.
- List the existing tests, fixtures and commands that enumerate or depend on it (a test that counts tables, a fixture that lands every table, a command that cleans a folder). Each one becomes a change in a sub-issue, or main breaks.
- List who else reads or writes anything shared (a folder, a table, a port), including other repos and services.

Keep this list; step 4 puts it into the sub-issues.

## 2. Ask until nothing is open

Ask with AskUserQuestion, a few related questions per round, the ones that shape the others first. There is no limit on rounds.

- Ask only what the user has to decide. Look up what the repo can answer.
- Give your recommendation and its trade-off with each question. Recommend the simplest design that meets the goal; anything more complex needs a reason from today's requirements, not a possible future.
- Follow up on vague or conflicting answers. Never fill a gap silently.
- If an answer contradicts a decision record or a rule in `AGENTS.md`, say which one and ask whether to change it.
- After each round, list what is decided and what is still open.

Every item below must end up decided by the user, accepted by the user as an assumption, or marked as not relevant:

- [ ] Goal, and one concrete example of it working
- [ ] Scope, and what is out of scope
- [ ] Data model: inputs, outputs, files and tables, with their fields
- [ ] Commands, endpoints and interfaces that are added or change, and who depends on them
- [ ] Expected values for the tests, worked out by hand
- [ ] Empty input, reruns and failures
- [ ] Existing data and behaviour that changes or goes away
- [ ] Decision records to add or update, if the repo keeps them
- [ ] How we know the epic is done
- [ ] Everything under "When planning" in the repo's `AGENTS.md`

## 3. Check the design

First look for what can be left out: every part, setting, dependency and step must serve the goal. Then write out the whole design: goal, numbered decisions, data model, done when, out of scope, and the test cases with their expected values, worked out by hand (these go into the sub-issues later, not the epic). Before you show it as ready, it must pass all of these:

- [ ] **Every rule is a formula with its boundaries.** Not "within 7 days" but `t0 <= t < t0 + 168 hours`: inclusive or exclusive at each end, the same instant, time zones, rounding, ties.
- [ ] **Every decision lives somewhere concrete.** Each one maps to a column, metric, endpoint, command or file. If the design says "report X", the data model holds X.
- [ ] **Every case has an outcome.** Empty input, zero, a division by zero, a missing baseline, duplicates, late or out-of-order data, reruns, a failure halfway. Write what happens, even if it is `null` with a reason.
- [ ] **Shared things have one owner.** For everything on the trace's "who else" list, say who owns it and what the others may do with it.
- [ ] **User input never becomes code.** A path or query parameter never goes into SQL, a filter string or a shell command.
- [ ] **The trace is covered.** Every existing test, fixture and command on the trace's list has a planned change in the design.

**Spike what you're unsure of.** If the design relies on a mechanism you haven't seen work in this repo (a framework feature, an automation rule, a library call), try it before locking: in a scratch worktree, run `make install` the way the repo's `AGENTS.md` says for worktrees (options, free ports) and run the smallest example. Delete the worktree afterwards; commit nothing. Say in the design what you tried and what happened.

## 4. Review the design

Start a new `harness:design-reviewer` with the design, the repo and the trace. It hasn't seen this conversation and checks the design against the code, re-derives the expected values and looks for anything simpler.

- **`LOCK-READY`:** go on.
- **`CHANGES NEEDED`:** fix the design, tell the user in a few lines what changed and why, then have a new design reviewer check it again.
- **Questions for the user:** ask them as in step 2. If the answers change the design, have a new design reviewer check it again.

After two rounds without `LOCK-READY`, show the user the open findings and let them decide.

## 5. Lock the design

Show the reviewed design and ask the user to lock it or say what to change. If they ask for more than a small change, go back to step 4. Only an explicit yes locks it; answering the last question doesn't. Create nothing on GitHub before that.

## 6. Break it down

Split the design into sub-issues and show them as a list: title, one line of scope, what each depends on.

- Each is one small PR that leaves `main` working, with its own tests and docs.
- If the repo keeps decision records and the design includes an architectural decision, the first one is the decision record (docs only).
- If the repo has no `AGENTS.md` (with a "How to run it for review" section), `make install`, `make test` or CI yet, the first one adds them: `/harness:run-epic` relies on them.
- Add a dependency only where the code needs it. Where two could run in parallel, keep them out of the same code files, and fix what they share in the design.
- Say which ones can run in parallel.
- Put each item of the trace (step 1) in the sub-issue whose change would break it.
- Test cases, fixture rows and expected values go in the sub-issues, not in the epic. The epic says what must be true; each sub-issue says how its tests prove it, with the values worked out by hand.

Ask the user to approve the list. Create the issues only after that.

## 7. Create the issues

**Epic**, titled `Epic: <name>`, labels `epic`, `enhancement` and one label for this epic (create it if needed):
Goal · Decisions (agreed <date>) · Data model · Order of work · Done when (checkboxes) · Out of scope

**Sub-issue**, titled `<Epic name> k/n: <scope>`, with this epic's label:
`Part of #<epic>. Depends on #<n>.` · Context · Changes, by file path · Existing tests and commands to update · Tests, with the expected values · Docs · Acceptance criteria (checkboxes)

`/harness:run-epic` reads the `Depends on` line and the file paths, so always include both. If nothing blocks an issue, leave out `Depends on`. Copy what the implementer needs from the design into the issue.

Create the epic first, then the sub-issues in dependency order so the numbers are known, writing each body to a temporary file for `--body-file`. Link each one to the epic; the API wants the issue's `id`, not its number:

```bash
id=$(gh api "repos/{owner}/{repo}/issues/<sub-issue>" --jq .id)
gh api "repos/{owner}/{repo}/issues/<epic>/sub_issues" -F sub_issue_id="$id"
```

Then fill in the epic's "Order of work" with the numbers. If a step fails, check what exists before retrying, so nothing is created twice.

Finish with the link to the epic and what can start first. Don't start building: that's `/harness:run-epic <epic>`.
