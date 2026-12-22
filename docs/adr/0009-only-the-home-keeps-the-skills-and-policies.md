# Only the home keeps the skills and policies

Supersedes [ADR-0006](0006-each-repo-keeps-a-copy-of-the-process-skills-and-policies.md) and restores [ADR-0001](0001-codestyle-home-holds-every-codestyle-repo-and-replaces-the-sync.md): the skills and the process policies are only in the home, and the Core, the template and the Language Plugins keep no copies. The operator starts each agent session at the home root, where the repos are subfolders, so the session already has the home's skills and policies. The copies served only a session that starts in one repo alone, and each change to a skill or policy cost one more pull request per repo (operator).

## Considered Options

- **A copy of the `git-commit`, `semver` and `common-changelog` skills and their policies in each repo**, written by `scripts/copy-skills.sh`. We did this (ADR-0006) and dropped it: the copies went stale after each update of the home, and with 16 Language Plugins each update would take 18 more pull requests.

## Consequences

- A change to a skill or policy takes one home pull request.
- A session that starts in one repo alone, or in the cloud, has no process skills. The repo's `AGENTS.md` links to the home.
