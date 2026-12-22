# No public repo keeps the Research Corpus or tests against it

The Research Corpus is reverse-engineered from PhpStorm, so a public repo that commits it, or tests against it, can carry legal risk. No public repo does either (operator). Each Language Plugin tests only with hand-written cases, which check the behaviour that its map and its spec declare. The research informs only what we write into the maps and specs ("How does the Core dev script copy a language's corpus and draft its spec?", [codestyle-home#81](https://github.com/a1exk-dev/codestyle-home/issues/81)). This supersedes the corpus parts of [ADR-0003](0003-plugins-start-from-a-template-repo-with-vendored-corpus-tests.md).

## Rules

- No repo commits a Behaviour Record, an Arrangement case, a `presets.json` entry, a Preview sample of PhpStorm, or a `SOURCE` file.
- A case is a folder `test/cases/<name>/`. Its author writes the input and the output from the declared behaviour, and copies no text from the Research Corpus.
- The flag of a Flagged Option marks only the Menu, and the tests ignore it. `test/expected_failures.lua` is the only list of permitted failures ("Which hand-written cases check each JSON Option?", [codestyle-home#99](https://github.com/a1exk-dev/codestyle-home/issues/99)). The cases check our declared behaviour, so the cases of a Flagged Option can all pass while its output still differs from PhpStorm's.
- The Core has no dev script that copies the corpus or drafts a spec. An author writes the spec and the `scheme` module by hand from the decisions of the map.

## Considered Options

- **Vendored records in each plugin.** ADR-0003 decided this. Dropped: each public repo would carry reverse-engineered PhpStorm data.
- **Corpus runs only on a maintainer's machine,** with no corpus file in a repo. Rejected: the repo would still test against the corpus, which carries the same risk.
- **No research in code at all,** so that not even a spec draws on it. Not chosen: the operator lets the research inform the maps and specs, but no file of it enters a repo.

## Consequences

- No test compares our output with PhpStorm's. A wrong statement in a map or a spec passes the tests.
- A later map for a big language, such as PHP, can bring back a draft tool that reads the corpus locally, if a spec written by hand costs too much.
