# No public repo keeps the Research Corpus or tests against it

The Research Corpus is reverse-engineered from PhpStorm, so a public repo that commits it, or tests against it, can carry legal risk. No public repo does either (operator). Each Language Plugin tests only with hand-written cases, which check the behaviour that its map and its spec declare. The research informs only what we write into the maps and specs. The decision is in "How does the Core dev script copy a language's corpus and draft its spec?" ([codestyle-home#81](https://github.com/a1exk-dev/codestyle-home/issues/81)). This ADR supersedes the Research Corpus parts of [ADR-0003](0003-plugins-start-from-a-template-repo-with-vendored-corpus-tests.md). It also amends [ADR-0002](0002-v1-ships-sixteen-language-plugins-that-all-gate-core-1-0.md), [ADR-0004](0004-public-0x-releases-cut-from-git-flow-branches.md), and [ADR-0005](0005-language-plugins-keep-own-repos-and-get-shared-files-through-the-template.md).

## Rules

- No public repo commits a Behaviour Record, an Arrangement case, a `presets.json` entry, a Preview sample of PhpStorm, or a `SOURCE` file.
- A case is a folder `test/cases/<name>/`. Its author writes the input and the output from the declared behaviour, and copies no text from the Research Corpus.
- The flag of a Flagged Option marks only the Menu, and the tests ignore it. `test/expected_failures.lua` is the only list of permitted failures ("Which hand-written cases check each JSON Option?", [codestyle-home#99](https://github.com/a1exk-dev/codestyle-home/issues/99)). The cases check our declared behaviour, so the cases of a Flagged Option can all pass while its output still differs from PhpStorm's.
- Nothing from the Research Corpus enters a public repo, and no script copies it there.
- The map of the [JSON Language Plugin](https://github.com/a1exk-dev/codestyle-home/issues/77) has no Core dev script. That map decides each JSON Option, so an author writes the spec and the `scheme` module by hand from those decisions.

## Considered Options

- **Vendored records in each plugin.** ADR-0003 decided this. Dropped: it puts a part of the Research Corpus in each public repo.
- **Local-only runs against the Research Corpus.** Rejected: the operator decided that no public repo tests against the Research Corpus.
- **No research in code at all.** Not chosen: the research informs what we write into the maps and specs.

## Consequences

- No test compares our output with PhpStorm's. A wrong statement in a map or a spec passes the tests.
- For a big language, such as PHP, a spec written by hand can cost too much. A later map can then bring back a draft tool that reads the Research Corpus locally.
- [ADR-0002](0002-v1-ships-sixteen-language-plugins-that-all-gate-core-1-0.md) gates Core 1.0 on Behaviour Records, and [ADR-0004](0004-public-0x-releases-cut-from-git-flow-branches.md) gates 1.0.0 of a Language Plugin on them. These gates now have no replacement criterion. This ADR does not decide one.
