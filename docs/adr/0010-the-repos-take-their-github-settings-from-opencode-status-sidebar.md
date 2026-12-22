# The repos take their GitHub settings from opencode-status-sidebar

The operator keeps one GitHub setup across projects, so the home, the Core, the template and the Language Plugins follow [opencode-status-sidebar](https://github.com/a1exk-dev/opencode-status-sidebar), and `scripts/protect.sh` sets it (operator). Rulesets replace the classic branch protection. A pull request into `develop`, or into the home's `main`, becomes one squash commit with its title as the subject. `main` takes only merge commits, from `release/X.Y.Z` and `hotfix/<name>` branches, which the required check `source-branch` enforces. Rebase merges are off.

## Where the repos differ from it

- **Default branch: `main`, not `develop`.** The sidebar's users install it from npm, but lazy.nvim and `vim.pack` install a repo's default branch, so `develop` would give users unreleased commits ([ADR-0004](0004-public-0x-releases-cut-from-git-flow-branches.md)). "Use this template" also copies the default branch.
- **The semver Skill opens the back-merges, not CI** ([ADR-0008](0008-the-semver-skill-opens-the-back-merges.md)). The operator's login opens them, so the Auto-merge workflow must tell them from other pull requests and merge them with a merge commit: a squash loses the history of `main`.
- **A breaking change on 0.x bumps the minor version, and Finish asks for no approval** (`docs/agents/semver-policy.md`).
- **The Auto-merge workflow also deletes merged branches each hour,** because GitHub deletes none after a merge with the workflow's token.
- **The home has no `develop`,** so its `main` takes the rules of the sidebar's `develop`.

## Consequences

- `develop` has one commit per pull request. The single commits of a branch stay only in its pull request.
- A `hotfix/*` branch from a release older than `source-branch.yml` must add that file, or its required check never reports.
