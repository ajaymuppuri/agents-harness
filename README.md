# agents-harness

A Claude Code plugin for planning work as a GitHub epic and building it with agents. Install it once and use it in every repo: this repo holds how we work, and each repo's `AGENTS.md` holds what's specific to that repo.

| Command | What it does |
|---|---|
| `/harness:plan-epic <idea>` | Traces the idea through the code, asks questions until the design is clear, and checks it against a list (exact rules, every case has an outcome, nothing left out of the data model). The `design-reviewer` agent (Opus) then reviews it against the code before you see it as ready. Once you lock it and approve the list of issues, creates the epic and its sub-issues. Test cases and expected values go in the sub-issues, not the epic. |
| `/harness:run-epic <epic number>` | Takes up to three unblocked issues. For each, the `implementer` agent (Sonnet) builds it in its own worktree and a draft PR opens. The `reviewer` agent (Opus) runs the code and the tests and reviews it in PR comments, and the implementer answers there. Add issue numbers to limit it to those: `/harness:run-epic 25 26`. |

`/harness:run-epic` merges a PR itself only when the review approved it, nothing needed your decision, no review thread is open, and CI is green. Otherwise you review and merge.

## How a PR is reviewed

- **On the PR.** The reviewer posts a GitHub review with inline comments tagged `[must-fix]`, `[suggestion]` or `[design-question]`. The implementer replies in each thread: fixed in a commit, an answer, or why it disagrees.
- **Who said what.** Everything posts from your GitHub account, so each agent comment starts with a hidden marker (`<!-- harness:reviewer round=<k> -->`, `<!-- harness:implementer -->`). A comment without one is yours, and the agents treat it as final.
- **Approval** is the commit status `harness/review` on the PR's head, since an account can't approve its own PR. The reviewer writes its verdict into its review's first line (`<!-- harness:reviewer round=<k> verdict=approve|changes-needed|needs-ajay must-fix=<n> -->`), and the repo's `harness-review` workflow turns that into the status: `pending` on every new commit, then `success` or `failure` once that commit is reviewed. The workflow sets it, not the agent, because cloud sessions can't write statuses. To approve a PR yourself, post a review whose first line is `<!-- harness:reviewer verdict=approve -->`. If you want to OK each approval, say so in the project's instructions or the repo's `AGENTS.md`: every review is still posted right away, but a passing one leaves the status pending or unset until you say OK.
- **You break ties.** Each point gets one exchange. If the reviewer still disagrees after the implementer's answer, it posts `Decision needed (Ajay)` with both positions and labels the PR `needs-ajay`. You answer in the thread; you also merge every PR that needed you. There are at most two review rounds.
- **What the reviewer shows.** Before deciding, it runs `make test` and the code (see "How to run it for review" below). Its review has a change map, a Mermaid diagram of the code paths the PR touches, a test table per file, and an acceptance-criteria table where each criterion points to a test or a `curl` transcript. The full report is committed as `.harness/reviews/issue-<n>/round-<k>.md`. Nothing new is installed for this.

## Notes and how they're folded back in

Each PR has `.harness/notes/issue-<n>.md`. The implementer and each reviewer append a section per round: what they tried, what they assumed, lines for you (`[for Ajay]`) and rules to adopt (`Proposed rule (repo):`, `Proposed rule (harness):`). The file starts with a `## Ajay` section where you write; both agents read it first, every round, and treat it as final. It merges into `main` with the code, as a log.

At the end of a run, `/harness:run-epic` gathers the proposed rules: repo rules become one PR to that repo's `AGENTS.md`, and harness rules become one issue here. Once you merge the PR, the agents follow the rule from the next issue on.

## The agents' memory

Optional, and only for repos that hold a `.harness/memory` file. There, a hook saves every Claude Code session and sub-agent on this computer, word for word, to a [funes](https://github.com/huggingface/funes) memory in `~/.harness-memory`. `/harness:plan-epic`, `/harness:run-epic` and the implementer search it before they start. The reviewer doesn't, so that it judges the code without the implementer's reasoning.

- **Any agent with a shell can search it**, not only Claude Code: `funes recall "<question>" --memory "$HOME/.harness-memory/memory"`. Saving works for Claude Code only.
- **It stays on this computer.** Nothing is published. Cloud sessions neither save to it nor see it.
- **It can hold secrets**, since sessions are kept as they are. Only your user can open the folder.
- **It doesn't replace rules.** Something every agent must know still goes into `AGENTS.md`, a test or a decision record.

Set it up once per computer, with `funes` 1.15.0 or newer and `jq` installed:

```bash
sh ~/code/agents-harness/plugins/harness/scripts/memory.sh setup
```

To opt a repo in, commit a `.harness/memory` file, and allow `Bash(funes recall *)` and `Bash(funes get *)` in its `.claude/settings.json`, so that agents can search without asking. To opt out, delete it. Saves are logged in `~/.harness-memory/save.log`. To delete the whole memory, delete `~/.harness-memory`.

## Install

You need Claude Code, and `gh` logged in.

```bash
git clone https://github.com/ajaymuppuri/agents-harness ~/code/agents-harness
claude plugin marketplace add ~/code/agents-harness
claude plugin install harness@agents-harness
```

Claude Code reads the plugin from your clone, so `git pull` or a local edit takes effect in the next session, or after `/reload-plugins`. Plugins installed on your computer don't load in cloud sessions.

## What a repo needs

- **`AGENTS.md`**, and a `CLAUDE.md` containing `@AGENTS.md` so Claude Code loads it.
- **`make install` and `make test`**. `make test` runs lint and tests.
- **CI** that runs `make test` on pull requests.
- **`.github/workflows/harness-review.yml`**, copied from [`plugins/harness/workflows/harness-review.yml`](plugins/harness/workflows/harness-review.yml). It sets `harness/review` from the reviewer's verdict.
- **`harness/review` as a required status check** on `main` (Settings → Rules), with its source left as "any source", since GitHub Actions sets it. A PR can't merge without an approved review of its head. Name CI checks by their job name (`test`), not the workflow's.

`AGENTS.md` says what someone would get wrong in that repo if you didn't tell them. Two optional sections feed the harness:

```markdown
## When planning, also decide
- Does this change the `/assign` response? The app depends on it.

## When reviewing, also check
- The expected values in tests are unchanged.

## How to run it for review
- `make run PORT=<free port>` starts the service. Check `curl -s "localhost:<port>/assign?experiment=pricing_button_text&visitor_id=visitor-1"`.
- Also show the response for an unknown experiment and a missing visitor.
```

`plan-epic` adds the first to its checklist, and `reviewer` adds the second to its checks. The reviewer follows the third to run the code before it decides; without it, the review says the code wasn't run. If working in a git worktree needs special options or ports, say so in `AGENTS.md` too.

`docs/DESIGN.md`, `docs/STRUCTURE.md`, `docs/ROADMAP.md` and `docs/adr/` are used if they exist.

## Where things are

```
.claude-plugin/marketplace.json     makes this repo installable
plugins/harness/
  .claude-plugin/plugin.json        the plugin's name and description
  skills/plan-epic/SKILL.md
  skills/run-epic/SKILL.md
  agents/design-reviewer.md
  agents/implementer.md
  agents/reviewer.md
  hooks/hooks.json                   saves sessions to the agents' memory
  scripts/memory.sh                  its setup and its hook
  workflows/harness-review.yml       copy into each repo: sets harness/review
```

## Change it

Work on a branch and open a pull request. Check the files first with `claude plugin validate .` and `claude plugin validate plugins/harness`, and run `sh tests/memory.sh` after changing the memory script. Keep rules about one repo out of here: they belong in that repo's `AGENTS.md`.
