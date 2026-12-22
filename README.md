# codestyle-home

The workspace for the [codestyle.nvim](https://github.com/a1exk-dev/codestyle.nvim) repos. It holds no plugin code. It lists each codestyle repo in `repos.gitconfig` and clones it into a folder of the same name, which Git ignores.

## Set up the workspace

```sh
gh repo clone a1exk-dev/codestyle-home
cd codestyle-home
scripts/clone.sh
```

The script clones each repo that is missing and fast-forwards the current branch of each repo you have. Run it again to update the workspace. It clones with `gh repo clone`, so each clone uses your `gh` login and its Git protocol, for example SSH after `gh config set git_protocol ssh`.

It never changes a clone's branch and never discards work. It skips a clone that has uncommitted changes, a detached HEAD, or a branch that cannot fast-forward, and names it in the summary. It exits non-zero only when a clone or pull fails for another reason.

## Add a repo

Add one section to `repos.gitconfig`, in Git config format: the folder name and the repo on GitHub.

```ini
[repo "codestyle-php.nvim"]
	github = a1exk-dev/codestyle-php.nvim
```

 The next run of `scripts/clone.sh` clones it. Name the repo `codestyle-<name>.nvim`, so that `.gitignore` already ignores its folder.

## Report boilerplate drift

Before you change the Language Plugin template, run:

```sh
scripts/drift.sh
```

For each Language Plugin clone, it lists the boilerplate files that differ from the template clone: changed, missing, or extra. The boilerplate files are the `boilerplate = <path>` keys of the template's section in `repos.gitconfig`, one file per key. The report first names, with `not in codestyle-language-template.nvim`, each of these files that the template clone does not have. Add `--diff` to show each difference, and name plugins to report only those. Plugins may differ on purpose, so the report changes no file and does not fail on a difference. It fails only when the template is not cloned, its section has no `boilerplate` key, or an argument is wrong.

## Set the rulesets, merge settings and topics

After a repo joins `repos.gitconfig`, run with your `gh` login:

```sh
scripts/protect.sh
```

It gives the home and each repo in `repos.gitconfig` the GitHub settings of [opencode-status-sidebar](https://github.com/a1exk-dev/opencode-status-sidebar) ([ADR-0010](docs/adr/0010-the-repos-take-their-github-settings-from-opencode-status-sidebar.md)). Each protected branch gets a ruleset of its name, which applies to all persons, also to admins:

| Rule | `develop` | `main` | The home's `main` |
| --- | --- | --- | --- |
| Changes only by pull request | Yes | Yes | Yes |
| Required approvals | 0 | 0 | 0 |
| Required checks | The five of Core ADR-0017 and the repo's `check` keys | The same and `source-branch` | The `check` keys of `[home]` |
| Merge methods | Squash, merge commit | Merge commit | Squash, merge commit |
| Deletion and force push | Not permitted | Not permitted | Not permitted |

Each `check = <job name>` key in a repo's section adds one required check, from GitHub Actions. The template's section has `check = Template self-check`. The script owns these rulesets: it turns off any other rule in them, and removes a classic branch protection. It leaves a ruleset with another name alone.

On each repo it also allows auto-merge, squash merges and merge commits, turns off rebase merges, makes the pull request's title the subject of a squash commit, and deletes the branch of a merged pull request.

It sets the GitHub topics of each repo but the home, because a template copies no settings: `neovim`, `neovim-plugin`, `lua`, `formatter` and `code-style`, and on each Language Plugin, `codestyle-<id>.nvim`, also `<id>`. These are the full set, so it removes any other topic.

The script changes only a branch, settings or topics that differ, and names each branch, and each repo's settings and topics, `protected`, `set`, `up to date`, or `failed`. It exits non-zero when one failed, for example because the repo has no `develop` yet. It needs `jq`.

## Agent setup

The home holds the agent setup for every repo: the skills in `.agents/skills/` and `.claude/skills/` (pinned in `skills-lock.json`), the main `AGENTS.md`, and the process policies in `docs/agents/`. Start Claude Code at the home root, so that it loads them. Each repo keeps a short `AGENTS.md` about itself, keeps no copy of the skills or policies, and builds and tests without the home.

## Change the home

The home has one branch, `main`, with no versions or changelog. Open a pull request from a feature branch into `main`. CI runs each `tests/*_test.sh` and `typos`, and `main` requires both checks. The Auto-merge workflow turns on auto-merge for your own pull requests, so each one merges as one squash commit when both checks pass, and its branch is deleted within the hour. The pull requests of other people wait for your review.
