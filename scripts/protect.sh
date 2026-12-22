#!/usr/bin/env bash
# Gives each GitHub repo in the home's manifest (repos.gitconfig), and the
# home itself, the settings of opencode-status-sidebar with your `gh` login
# (home ADR-0010). Each of `main` and `develop` gets a ruleset of its name:
# changes only by pull request, no deletion or force push, and the five
# checks of Core ADR-0017 plus one for each `check` key in the repo's
# section, from GitHub Actions, for all persons. `main` takes only merge
# commits and also requires `source-branch`. The home has only `main`, which
# takes its feature branches, so it requires just the `check` keys of the
# `[home]` section and also takes squash merges. A classic branch protection
# is removed once the ruleset is there, as both would apply.
# Also sets the merge settings of each repo, and the GitHub topics of each
# repo but the home, as a template copies no settings.
# Sets only a branch, settings or topics that differ, so it is safe to run
# again after a repo joins the manifest. Names each repo and branch, or the
# repo's settings or topics, with "protected", "set", "up to date" or
# "failed", and exits non-zero when one failed, after the others.
set -euo pipefail

home="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"

# The five required checks of every repo but the home, by their job names in the
# Core's CI. Each `check` key in a repo's section adds one for that repo.
shared_checks=(
	"Tests (Neovim v0.11.7)"
	"Tests (Neovim stable)"
	"Spell check with typos"
	"Format check with StyLua"
	"Type check with lua-language-server"
)
github_actions=15368

# ruleset <branch> <merge methods> <check>...: the request body of the
# branch's ruleset. The merge methods are a JSON array.
ruleset() {
	jq -n --arg branch "$1" --argjson methods "$2" --argjson app "$github_actions" '{
		name: $branch,
		target: "branch",
		enforcement: "active",
		bypass_actors: [],
		conditions: {ref_name: {include: ["refs/heads/" + $branch], exclude: []}},
		rules: [
			{type: "deletion"},
			{type: "non_fast_forward"},
			{type: "pull_request", parameters: {
				allowed_merge_methods: $methods,
				dismiss_stale_reviews_on_push: false,
				require_code_owner_review: false,
				require_last_push_approval: false,
				required_approving_review_count: 0,
				required_review_thread_resolution: false
			}},
			{type: "required_status_checks", parameters: {
				do_not_enforce_on_create: false,
				strict_required_status_checks_policy: false,
				required_status_checks: [$ARGS.positional[] | {context: ., integration_id: $app}]
			}}
		]
	}' --args "${@:3}"
}

# same: whether the ruleset that GitHub returns has each value of the
# wanted one and no other rule. GitHub adds fields of its own, so only the
# fields of the wanted ruleset count.
same='
	def norm: {name, target, enforcement, bypass_actors, conditions,
		types: (.rules | map(.type) | sort),
		rules: (.rules | map({key: .type, value: (.parameters // {})}) | from_entries
			| .pull_request.allowed_merge_methods |= (. // [] | sort)
			| .required_status_checks.required_status_checks |=
				(. // [] | map({context, integration_id}) | sort_by(.context)))};
	def pick($want): if ($want | type) == "object" and type == "object"
		then . as $have | $want | with_entries(.key as $key | .value as $value
			| .value = ($have[$key] | pick($value)))
		else . end;
	($wanted | norm) as $want | norm | pick($want) == $want'

# api <argument>...: runs `gh api`, sets $reply to its output, and $reason
# to its error when it fails.
api() {
	reason=
	reply="$(gh api "$@" 2>"$errors")" || {
		reason="$(<"$errors")"
		return 1
	}
}

# protect <owner/repo> <branch> <wanted ruleset>: sets the branch's ruleset
# when it differs, then removes a classic protection; sets $result, and
# $reason when it fails.
protect() {
	local repo="repos/$1" branch=$2 wanted=$3 id
	result="failed"
	api "$repo/branches/$branch" --silent </dev/null || return 0
	api "$repo/rulesets?includes_parents=false&per_page=100" </dev/null || return 0
	id="$(jq -r --arg name "$branch" 'map(select(.name == $name))[0].id // empty' <<<"$reply")"
	if [[ -z $id ]]; then
		api --method POST "$repo/rulesets" --input - <<<"$wanted" || return 0
		result="protected"
	else
		api "$repo/rulesets/$id" </dev/null || return 0
		if jq -e --argjson wanted "$wanted" "$same" <<<"$reply" >/dev/null; then
			result="up to date"
		else
			api --method PUT "$repo/rulesets/$id" --input - <<<"$wanted" || return 0
			result="protected"
		fi
	fi
	if api "$repo/branches/$branch/protection" --silent </dev/null; then
		if api --method DELETE "$repo/branches/$branch/protection" </dev/null; then
			result="protected"
		else
			result="failed"
		fi
	elif [[ $reason == *"Branch not protected"* ]]; then
		reason=
	else
		result="failed"
	fi
}

# The repo settings, in the shape that GitHub returns them.
settings='{
	"allow_auto_merge": true,
	"delete_branch_on_merge": true,
	"allow_merge_commit": true,
	"allow_squash_merge": true,
	"allow_rebase_merge": false,
	"merge_commit_title": "MERGE_MESSAGE",
	"merge_commit_message": "PR_TITLE",
	"squash_merge_commit_title": "PR_TITLE",
	"squash_merge_commit_message": "BLANK"
}'

# configure <owner/repo>: sets the repo settings when they differ; sets
# $result, and $reason when it fails.
configure() {
	local path="repos/$1" current keys
	reason=
	keys="$(jq -r 'keys | join(", ")' <<<"$settings")"
	if ! current="$(gh api "$path" --jq "{$keys}" 2>"$errors" </dev/null)"; then
		result="failed" reason="$(<"$errors")"
	elif [[ "$(jq -cS . <<<"$current")" == "$(jq -cS . <<<"$settings")" ]]; then
		result="up to date"
	elif reason="$(gh api --method PATCH "$path" --input - <<<"$settings" 2>&1 >/dev/null)"; then
		result="set"
	else
		result="failed"
	fi
}

# The GitHub topics of every repo. A Language Plugin,
# `codestyle-<id>.nvim` on GitHub, also gets its language, `<id>` with
# each `_` turned into `-`, as a topic takes no `_`; the Core and the
# template get none.
shared_topics=(neovim neovim-plugin lua formatter code-style)
template=codestyle-language-template.nvim

# tag <owner/repo> <topic>...: sets these topics as the repo's full set
# when its topics differ; sets $result, and $reason when it fails.
tag() {
	local path="repos/$1/topics" current wanted
	shift
	reason=
	wanted="$(jq -cn '$ARGS.positional | sort' --args "$@")"
	if ! current="$(gh api "$path" --jq '.names | sort' 2>"$errors" </dev/null)"; then
		result="failed" reason="$(<"$errors")"
	elif [[ "$(jq -c . <<<"$current")" == "$wanted" ]]; then
		result="up to date"
	elif reason="$(jq -c '{names: .}' <<<"$wanted" |
		gh api --method PUT "$path" --input - 2>&1 >/dev/null)"; then
		result="set"
	else
		result="failed"
	fi
}

# report <what>: prints $result for <what> of the repo $name, with
# $reason when there is one, and sets $status when it failed.
report() {
	echo "$result: $name $1${reason:+ ($reason)}"
	[[ $result != failed ]] || status=1
}

errors="$(mktemp)"
trap 'rm -f "$errors"' EXIT

# checks_of <section>: sets $checks to the `check` keys of the section.
checks_of() {
	local check
	checks=()
	while IFS= read -r check; do
		checks+=("$check")
	done < <(git config -f "$home/repos.gitconfig" --get-all "$1.check" || true)
}

status=0
if repo="$(git config -f "$home/repos.gitconfig" home.github)"; then
	name=home
	checks_of home
	protect "$repo" main "$(ruleset main '["squash", "merge"]' "${checks[@]}")"
	report main
	configure "$repo"
	report settings
fi
while read -r key repo; do
	name=${key#repo.} && name=${name%.github}
	checks_of "repo.$name"
	checks=("${shared_checks[@]}" "${checks[@]}")
	protect "$repo" main "$(ruleset main '["merge"]' "${checks[@]}" source-branch)"
	report main
	protect "$repo" develop "$(ruleset develop '["squash", "merge"]' "${checks[@]}")"
	report develop
	configure "$repo"
	report settings
	topics=("${shared_topics[@]}")
	slug=${repo#*/} && id=${slug#codestyle-} && id=${id%.nvim}
	[[ $slug != codestyle-?*.nvim || $slug == "$template" ]] || topics+=("${id//_/-}")
	tag "$repo" "${topics[@]}"
	report topics
done < <(git config -f "$home/repos.gitconfig" --get-regexp '^repo\..+\.github$')
exit "$status"
