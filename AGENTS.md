# codestyle-home

The operator's workspace. Each repo in `repos.gitconfig` is a separate Git repo in a gitignored folder of the same name, filled by `scripts/clone.sh`.

## Scope

- Change only the repo that your task names. Each repo folder has its own branches, `AGENTS.md`, and required checks: read its `AGENTS.md` before you change it, and commit and open pull requests in that repo.
- A change to the home itself (`repos.gitconfig`, `scripts/`, `tests/`, the skills, these docs) goes in a feature branch and a pull request into `main`. The home has no versions, tags, or changelog.

## Policies

- The skills and the policies in the home's `docs/agents/` cover every repo ([ADR-0009](docs/adr/0009-only-the-home-keeps-the-skills-and-policies.md)). When a skill names `docs/agents/<file>`, read that file in the home root, also while you work in a repo folder.
- In each pull request into a repo's `develop` with a change that users can see, add a changelog item. On each `release/*` or `hotfix/*` branch, release the changelog before you open the pull request into `main`.

## Knowledge

- Before you examine or change a repo, read the glossary and the ADRs that `docs/agents/domain.md` names for it, and `MEMORY.md` for the applicable entries. Obey these ADRs, because each ADR records a decision that the code does not show.

## Checks

- When you change a home script, add or change its tests in `tests/`: plain bash on throwaway Git repos, with a fake CLI on PATH, such as `gh`, where the script calls a service. The fake keeps its state in folders. Check only folders, output, and exit code.
- The home's `main` requires the `tests` and `typos` checks of `.github/workflows/ci.yml`. The `check` keys of the `[home]` section in `repos.gitconfig` name them for `scripts/protect.sh`. Before you add or remove a required check, ask the operator.

## Agent skills

### Triage labels

The default labels are needs-triage, needs-info, ready-for-agent, ready-for-human, and wontfix. Before you add or change a triage label, read `docs/agents/triage-labels.md`.

### Issue tracker

Agent issues are tracked in GitHub Issues (`a1exk-dev/codestyle-home`) via the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Domain docs

Before you write or edit an `AGENTS.md`, a `GLOSSARY.md`, `MEMORY.md`, or an ADR, and when you complete a task, obey `docs/agents/domain.md`.
