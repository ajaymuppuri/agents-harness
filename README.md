# agents-harness

A Claude Code plugin for planning work as a GitHub epic and building it with agents. Install it once and use it in every repo: this repo holds how we work, and each repo's `AGENTS.md` holds what's specific to that repo.

| Command | What it does |
|---|---|
| `/harness:plan-epic <idea>` | Asks questions until the design is clear. Once you lock it and approve the list of issues, creates the epic and its sub-issues. |
| `/harness:run-epic <epic number>` | Takes up to three unblocked issues. For each, the `implementer` agent (Sonnet) builds it in its own worktree, the `reviewer` agent (Opus) checks it, and a PR is opened. Add issue numbers to limit it to those: `/harness:run-epic 25 26`. |

`/harness:run-epic` merges a PR itself only when the review approved it, no question to you about that issue is open, and CI is green. Otherwise you review and merge.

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

`AGENTS.md` says what someone would get wrong in that repo if you didn't tell them. Two optional sections feed the harness:

```markdown
## When planning, also decide
- Does this change the `/assign` response? The app depends on it.

## When reviewing, also check
- The expected values in tests are unchanged.
```

`plan-epic` adds the first to its checklist, and `reviewer` adds the second to its checks. If working in a git worktree needs special options or ports, say so in `AGENTS.md` too.

`docs/DESIGN.md`, `docs/STRUCTURE.md`, `docs/ROADMAP.md` and `docs/adr/` are used if they exist.

## Where things are

```
.claude-plugin/marketplace.json     makes this repo installable
plugins/harness/
  .claude-plugin/plugin.json        the plugin's name and description
  skills/plan-epic/SKILL.md
  skills/run-epic/SKILL.md
  agents/implementer.md
  agents/reviewer.md
```

## Change it

Work on a branch and open a pull request. Check the files first with `claude plugin validate .` and `claude plugin validate plugins/harness`. Keep rules about one repo out of here: they belong in that repo's `AGENTS.md`.
