#!/usr/bin/env bash
# Tests for scripts/protect.sh against a fake GitHub.
# Each test runs the script as the operator would, in a temporary home
# with its own manifest. A fake `gh` on PATH keeps each repo's branches
# in folders and each repo's rulesets in files, and logs each change. The tests check
# those folders, the summary and the exit code.
set -euo pipefail

script="$(cd "$(dirname "$0")/.." && pwd)/scripts/protect.sh"

# The five required checks of Core ADR-0017.
checks='["Format check with StyLua","Spell check with typos","Tests (Neovim stable)","Tests (Neovim v0.11.7)","Type check with lua-language-server"]'

# Isolate the tests from the operator's Git config.
setup_git() {
	export GIT_CONFIG_NOSYSTEM=1
	export GIT_CONFIG_GLOBAL="$tmp/gitconfig"
	git config --global init.defaultBranch main
}

# make_gh: a fake `gh api` that serves $github/<owner>/<repo>/<branch>/.
make_gh() {
	github="$tmp/github"
	mkdir -p "$tmp/bin" "$github"
	cat >"$tmp/bin/gh" <<'GH'
#!/usr/bin/env bash
# Fake `gh api [--method M] repos/<o>/<r>[/branches/<b>[/protection]]
# [--silent] [--input -] [--jq <filter>]`, also for `/rulesets[/<id>]` and
# `/topics`. A branch has a classic protection when its folder has the file
# `classic`. A ruleset is the file `rulesets/<id>.json` of its repo. A file
# `fail-rulesets` in a repo folder makes each GET of its rulesets fail with
# that file's text, `fail-rulesets-put` each write of one, a file `fail` in a repo folder makes each GET of the repo fail, a
# file `fail-topics` there makes each GET of its topics fail, and a file
# `fail-topics-put` there makes each PUT of its topics fail.
# The repo's settings are in `settings.json` in its folder, and its
# topics in `topics.json`.
set -euo pipefail
[[ $1 == api ]] || exit 99
shift
method=GET path= filter=.
while (($#)); do
	case $1 in
	--method) method=$2 && shift ;;
	--silent) ;;
	--input) [[ $2 == - ]] || exit 99 && shift ;;
	--jq) filter=$2 && shift ;;
	repos/*) path=$1 ;;
	*) echo "fake gh: unknown argument $1" >&2 && exit 99 ;;
	esac
	shift
done
if [[ $path =~ ^repos/([^/]+/[^/]+)$ ]]; then
	dir="$FAKE_GITHUB/${BASH_REMATCH[1]}"
	if [[ ! -d $dir ]]; then
		echo "gh: Not Found (HTTP 404)" >&2
		exit 1
	fi
	[[ -e $dir/settings.json ]] ||
		echo '{"allow_auto_merge":false,"delete_branch_on_merge":false,"allow_squash_merge":true,"allow_rebase_merge":true,"has_wiki":true}' >"$dir/settings.json"
	case $method in
	GET)
		if [[ -e $dir/fail ]]; then
			cat "$dir/fail" >&2
			exit 1
		fi
		jq "$filter" "$dir/settings.json"
		;;
	PATCH)
		jq -s '.[0] * .[1]' "$dir/settings.json" - >"$dir/settings.new"
		mv "$dir/settings.new" "$dir/settings.json"
		echo "${BASH_REMATCH[1]} settings" >>"$FAKE_GITHUB/writes"
		;;
	*) exit 99 ;;
	esac
	exit 0
fi
if [[ $path =~ ^repos/([^/]+/[^/]+)/topics$ ]]; then
	dir="$FAKE_GITHUB/${BASH_REMATCH[1]}"
	if [[ ! -d $dir ]]; then
		echo "gh: Not Found (HTTP 404)" >&2
		exit 1
	fi
	[[ -e $dir/topics.json ]] || echo '{"names":[]}' >"$dir/topics.json"
	case $method in
	GET)
		if [[ -e $dir/fail-topics ]]; then
			cat "$dir/fail-topics" >&2
			exit 1
		fi
		jq "$filter" "$dir/topics.json"
		;;
	PUT)
		if [[ -e $dir/fail-topics-put ]]; then
			cat "$dir/fail-topics-put" >&2
			exit 1
		fi
		jq '{names}' >"$dir/topics.json"
		echo "${BASH_REMATCH[1]} topics" >>"$FAKE_GITHUB/writes"
		;;
	*) exit 99 ;;
	esac
	exit 0
fi
if [[ $path =~ ^repos/([^/]+/[^/]+)/rulesets(/([0-9]+))?(\?.*)?$ ]]; then
	repo=${BASH_REMATCH[1]} id=${BASH_REMATCH[3]}
	dir="$FAKE_GITHUB/$repo/rulesets"
	mkdir -p "$dir"
	if [[ $method == GET && -e $dir/../fail-rulesets ]]; then
		cat "$dir/../fail-rulesets" >&2
		exit 1
	elif [[ $method != GET && -e $dir/../fail-rulesets-put ]]; then
		cat "$dir/../fail-rulesets-put" >&2
		exit 1
	fi
	case $method in
	GET)
		if [[ -n $id ]]; then
			cat "$dir/$id.json"
		else
			find "$dir" -name '*.json' -exec cat {} + | jq -s 'map({id, name})'
		fi
		;;
	POST | PUT)
		[[ $method == PUT ]] || id=$(($(find "$dir" -name '*.json' | wc -l) + 1))
		# GitHub returns fields that the request does not have.
		jq --argjson id "$id" '. + {id: $id, source: "x"} | (.rules[] | select(.type == "pull_request")
			.parameters) += {required_reviewers: []}' >"$dir/new"
		mv "$dir/new" "$dir/$id.json"
		echo "$repo $(jq -r .name "$dir/$id.json")" >>"$FAKE_GITHUB/writes"
		;;
	*) exit 99 ;;
	esac
	exit 0
fi
[[ $path =~ ^repos/([^/]+/[^/]+)/branches/([^/]+)(/protection)?$ ]] || exit 99
dir="$FAKE_GITHUB/${BASH_REMATCH[1]}/${BASH_REMATCH[2]}"
if [[ ! -d $dir ]]; then
	echo "gh: Branch not found (HTTP 404)" >&2
	exit 1
fi
[[ -n ${BASH_REMATCH[3]} ]] || exit 0
if [[ ! -e $dir/classic ]]; then
	echo "gh: Branch not protected (HTTP 404)" >&2
	exit 1
fi
case $method in
GET) ;;
DELETE)
	# Without its ruleset, the branch would be open for a moment.
	grep -qs "\"refs/heads/${BASH_REMATCH[2]}\"" "$dir/../rulesets/"*.json || exit 99
	rm "$dir/classic"
	echo "${BASH_REMATCH[1]} ${BASH_REMATCH[2]} classic" >>"$FAKE_GITHUB/writes"
	;;
*) exit 99 ;;
esac
GH
	chmod +x "$tmp/bin/gh"
	export FAKE_GITHUB="$github" PATH="$tmp/bin:$PATH"
}

# make_repo <owner/repo> <branch>...: a GitHub repo with these branches.
make_repo() {
	local repo=$1 branch
	shift
	for branch in "$@"; do mkdir -p "$github/$repo/$branch"; done
}

# make_home <owner/repo>...: a home whose manifest lists these repos.
make_home() {
	home="$tmp/home"
	git init -q "$home"
	mkdir "$home/scripts"
	cp "$script" "$home/scripts/protect.sh"
	: >"$home/repos.gitconfig"
	local repo
	for repo in "$@"; do add_entry "$repo"; done
}

# add_entry <owner/repo>: one more repo in the manifest, in a folder named
# after the repo.
add_entry() { printf '[repo "%s"]\n\tgithub = %s\n' "${1#*/}" "$1" >>"$home/repos.gitconfig"; }

# run_protect: runs the script from outside the home; sets $out and
# $status.
run_protect() {
	status=0
	out="$(cd "$tmp" && bash "$home/scripts/protect.sh" 2>&1)" || status=$?
}

fail() {
	echo "  $*"
	echo "  output was:"
	sed 's/^/    /' <<<"$out"
	exit 1
}

writes() { cat "$github/writes" 2>/dev/null || true; }

expect_status() { [[ $status -eq $1 ]] || fail "expected exit $1, got $status"; }
expect_output() { grep -qE "$1" <<<"$out" || fail "expected output matching: $1"; }

# ruleset_of <owner/repo> <branch>: the file of the branch's ruleset.
ruleset_of() { grep -ls "\"refs/heads/$2\"" "$github/$1/rulesets/"*.json || true; }

# expect_protected <owner/repo> <branch> [<check>...]: the branch takes only
# pull requests, no deletion or force push, and requires the five checks and
# the given ones, from GitHub Actions, for all persons. `main` also requires
# `source-branch` and takes only merge commits.
expect_protected() {
	local file methods='["merge","squash"]' more=("${@:3}")
	[[ $2 != main ]] || { methods='["merge"]' && more+=(source-branch); }
	expect_ruleset "$1" "$2" "$methods" "$(jq -c '. + $ARGS.positional' --args "${more[@]}" <<<"$checks")"
}

# expect_ruleset <owner/repo> <branch> <merge methods> <checks>: the same,
# with exactly these merge methods and checks.
expect_ruleset() {
	local file
	file="$(ruleset_of "$1" "$2")"
	[[ -n $file ]] || fail "$1 $2 has no ruleset"
	jq -e --argjson methods "$3" --argjson checks "$4" '
		(.rules | map({key: .type, value: .parameters}) | from_entries) as $rules
		| ($rules | keys) == ["deletion", "non_fast_forward", "pull_request", "required_status_checks"]
		and .enforcement == "active" and .bypass_actors == []
		and ($rules.pull_request.allowed_merge_methods | sort) == $methods
		and $rules.pull_request.required_approving_review_count == 0
		and ([$rules.required_status_checks.required_status_checks[].context] | sort) == ($checks | sort)
		and all($rules.required_status_checks.required_status_checks[]; .integration_id == 15368)
		' "$file" >/dev/null || fail "$1 $2 has the wrong ruleset: $(cat "$file")"
}

# expect_settings <owner/repo>: the repo has the merge settings of
# opencode-status-sidebar, and keeps its other settings.
expect_settings() {
	local file="$github/$1/settings.json"
	jq -e '.allow_auto_merge and .delete_branch_on_merge and .allow_squash_merge and .allow_merge_commit
		and .allow_rebase_merge == false and .squash_merge_commit_title == "PR_TITLE"
		and .squash_merge_commit_message == "BLANK" and .has_wiki' "$file" >/dev/null 2>&1 ||
		fail "$1 has the wrong settings: $(cat "$file" 2>/dev/null)"
}

# change <file> <filter>: changes a JSON file as by hand.
change() {
	jq "$2" "$1" >"$tmp/changed.json"
	mv "$tmp/changed.json" "$1"
}

test_unprotected_repo_gets_the_five_checks_on_main_and_develop() {
	make_gh
	make_repo example/alpha main develop
	make_home example/alpha
	run_protect
	expect_status 0
	expect_protected example/alpha main
	expect_protected example/alpha develop
	expect_output "^protected: alpha main$"
	expect_output "^protected: alpha develop$"
}

test_repo_with_a_check_key_gets_six_checks_and_one_without_gets_five() {
	make_gh
	make_repo example/alpha main develop
	make_repo example/codestyle-language-template.nvim main develop
	make_home example/alpha example/codestyle-language-template.nvim
	printf '\tcheck = Template self-check\n' >>"$home/repos.gitconfig"
	run_protect
	expect_status 0
	expect_protected example/codestyle-language-template.nvim main "Template self-check"
	expect_protected example/codestyle-language-template.nvim develop "Template self-check"
	expect_protected example/alpha main
	expect_protected example/alpha develop
	expect_output "^protected: codestyle-language-template.nvim main$"
	run_protect
	expect_status 0
	expect_output "^up to date: codestyle-language-template.nvim main$"
	expect_output "^up to date: alpha develop$"
}

test_repo_allows_auto_merge_and_deletes_merged_branches() {
	make_gh
	make_repo example/alpha main develop
	make_home example/alpha
	run_protect
	expect_status 0
	expect_settings example/alpha
	expect_output "^set: alpha settings$"
}

# expect_topics <owner/repo> <topic>...: the repo has exactly these topics.
expect_topics() {
	local file="$github/$1/topics.json"
	jq -e '(.names | sort) == ($ARGS.positional | sort)' "$file" --args "${@:2}" >/dev/null 2>&1 ||
		fail "$1 has the wrong topics: $(cat "$file" 2>/dev/null)"
}

test_repo_with_no_topics_gets_the_five_topics() {
	make_gh
	make_repo example/codestyle.nvim main develop
	make_home example/codestyle.nvim
	run_protect
	expect_status 0
	expect_topics example/codestyle.nvim neovim neovim-plugin lua formatter code-style
	expect_output "^set: codestyle.nvim topics$"
}

test_repo_with_the_full_set_of_topics_gets_no_request() {
	make_gh
	make_repo example/codestyle.nvim main develop
	make_home example/codestyle.nvim
	echo '{"names":["lua","code-style","neovim","formatter","neovim-plugin"]}' \
		>"$github/example/codestyle.nvim/topics.json"
	run_protect
	expect_status 0
	[[ "$(writes)" != *"example/codestyle.nvim topics"* ]] || fail "the topics were changed"
	expect_output "^up to date: codestyle.nvim topics$"
}

test_topic_added_by_hand_is_removed() {
	make_gh
	make_repo example/codestyle.nvim main develop
	make_home example/codestyle.nvim
	echo '{"names":["neovim","neovim-plugin","lua","formatter","code-style","vim"]}' \
		>"$github/example/codestyle.nvim/topics.json"
	run_protect
	expect_status 0
	expect_topics example/codestyle.nvim neovim neovim-plugin lua formatter code-style
	expect_output "^set: codestyle.nvim topics$"
}

test_language_plugin_also_gets_its_language_and_the_template_does_not() {
	make_gh
	make_repo example/codestyle-php.nvim main develop
	make_repo example/codestyle-language-template.nvim main develop
	make_home example/codestyle-php.nvim example/codestyle-language-template.nvim
	run_protect
	expect_status 0
	expect_topics example/codestyle-php.nvim neovim neovim-plugin lua formatter code-style php
	expect_topics example/codestyle-language-template.nvim neovim neovim-plugin lua formatter code-style
	expect_output "^set: codestyle-php.nvim topics$"
	expect_output "^set: codestyle-language-template.nvim topics$"
}

test_underscore_in_the_language_becomes_a_hyphen_in_its_topic() {
	make_gh
	make_repo example/codestyle-shell_script.nvim main develop
	make_home example/codestyle-shell_script.nvim
	run_protect
	expect_status 0
	expect_topics example/codestyle-shell_script.nvim neovim neovim-plugin lua formatter code-style shell-script
	expect_output "^set: codestyle-shell_script.nvim topics$"
}

test_failing_read_of_topics_fails_without_a_change() {
	make_gh
	make_repo example/alpha main develop
	make_repo example/beta main develop
	make_home example/alpha example/beta
	echo "gh: Must have admin rights to Repository. (HTTP 403)" >"$github/example/alpha/fail-topics"
	run_protect
	expect_status 1
	expect_output "^failed: alpha topics \\(gh: Must have admin rights"
	[[ "$(writes)" != *"example/alpha topics"* ]] || fail "the topics were changed"
	expect_topics example/beta neovim neovim-plugin lua formatter code-style
}

test_failing_write_of_topics_fails_after_the_other_repos() {
	make_gh
	make_repo example/alpha main develop
	make_repo example/beta main develop
	make_home example/alpha example/beta
	echo "gh: Validation Failed (HTTP 422)" >"$github/example/alpha/fail-topics-put"
	run_protect
	expect_status 1
	expect_output "^failed: alpha topics \\(gh: Validation Failed"
	expect_topics example/alpha
	expect_topics example/beta neovim neovim-plugin lua formatter code-style
	expect_output "^set: beta topics$"
}

test_settings_changed_by_hand_are_set_again() {
	make_gh
	make_repo example/alpha main develop
	make_home example/alpha
	run_protect
	jq '.allow_auto_merge = false' "$github/example/alpha/settings.json" >"$tmp/changed.json"
	mv "$tmp/changed.json" "$github/example/alpha/settings.json"
	run_protect
	expect_status 0
	expect_settings example/alpha
	expect_output "^set: alpha settings$"
	expect_output "^up to date: alpha main$"
}

test_failing_read_of_settings_fails_without_a_change() {
	make_gh
	make_repo example/alpha main develop
	make_repo example/beta main develop
	make_home example/alpha example/beta
	echo "gh: Must have admin rights to Repository. (HTTP 403)" >"$github/example/alpha/fail"
	run_protect
	expect_status 1
	expect_output "^failed: alpha settings \\(gh: Must have admin rights"
	[[ "$(writes)" != *"example/alpha settings"* ]] || fail "the settings were changed"
	expect_settings example/beta
}

test_second_run_changes_nothing() {
	make_gh
	make_repo example/alpha main develop
	make_home example/alpha
	run_protect
	local before
	before="$(writes)"
	run_protect
	expect_status 0
	[[ "$(writes)" == "$before" ]] || fail "the second run changed protection or settings"
	expect_output "^up to date: alpha settings$"
	expect_output "^up to date: alpha topics$"
	expect_output "^up to date: alpha main$"
	expect_output "^up to date: alpha develop$"
}

test_new_manifest_line_is_protected_on_next_run() {
	make_gh
	make_repo example/alpha main develop
	make_repo example/beta main develop
	make_home example/alpha
	run_protect
	add_entry example/beta
	run_protect
	expect_status 0
	expect_protected example/beta main
	expect_protected example/beta develop
	expect_output "^protected: beta main$"
	expect_output "^up to date: alpha main$"
}

test_changed_protection_is_set_again() {
	make_gh
	make_repo example/alpha main develop
	make_home example/alpha
	run_protect
	change "$(ruleset_of example/alpha main)" \
		'(.rules[] | select(.type == "required_status_checks").parameters.required_status_checks) |= .[1:]
		| (.rules[] | select(.type == "pull_request").parameters.allowed_merge_methods) = ["rebase"]'
	run_protect
	expect_status 0
	expect_protected example/alpha main
	expect_output "^protected: alpha main$"
	expect_output "^up to date: alpha develop$"
}

test_missing_branch_fails_after_the_other_repos() {
	make_gh
	make_repo example/alpha main
	make_repo example/beta main develop
	make_home example/alpha example/beta
	run_protect
	expect_status 1
	expect_output "^failed: alpha develop"
	expect_protected example/alpha main
	expect_protected example/beta develop
}

test_comments_and_other_keys_in_the_manifest() {
	make_gh
	make_repo example/alpha main develop
	make_home
	printf '# The codestyle repos

[repo "alpha"]
	github = example/alpha ; the first
	note = x
' \
		>"$home/repos.gitconfig"
	run_protect
	expect_status 0
	expect_protected example/alpha main
	expect_output "^protected: alpha develop$"
}

test_rule_set_by_hand_is_turned_off() {
	make_gh
	make_repo example/alpha main develop
	make_home example/alpha
	run_protect
	change "$(ruleset_of example/alpha main)" '.rules += [{type: "required_linear_history"}]'
	run_protect
	expect_status 0
	expect_protected example/alpha main
	expect_output "^protected: alpha main$"
}

test_disabled_ruleset_is_enabled_again() {
	make_gh
	make_repo example/alpha main develop
	make_home example/alpha
	run_protect
	change "$(ruleset_of example/alpha develop)" '.enforcement = "disabled"'
	run_protect
	expect_status 0
	expect_protected example/alpha develop
	expect_output "^protected: alpha develop$"
	expect_output "^up to date: alpha main$"
}

test_classic_protection_is_removed_after_the_ruleset() {
	make_gh
	make_repo example/alpha main develop
	touch "$github/example/alpha/main/classic"
	make_home example/alpha
	run_protect
	expect_status 0
	expect_protected example/alpha main
	[[ ! -e $github/example/alpha/main/classic ]] || fail "main still has its classic protection"
	expect_output "^protected: alpha main$"
	run_protect
	expect_output "^up to date: alpha main$"
}

test_failing_write_of_a_ruleset_keeps_the_classic_protection() {
	make_gh
	make_repo example/alpha main develop
	make_repo example/beta main develop
	touch "$github/example/alpha/main/classic"
	make_home example/alpha example/beta
	echo "gh: Validation Failed (HTTP 422)" >"$github/example/alpha/fail-rulesets-put"
	run_protect
	expect_status 1
	expect_output "^failed: alpha main \\(gh: Validation Failed"
	[[ -e $github/example/alpha/main/classic ]] || fail "main lost its classic protection"
	expect_protected example/beta main
}

test_failing_read_of_rulesets_fails_without_a_change() {
	make_gh
	make_repo example/alpha main develop
	make_repo example/beta main develop
	make_home example/alpha example/beta
	echo "gh: Must have admin rights to Repository. (HTTP 403)" >"$github/example/alpha/fail-rulesets"
	run_protect
	expect_status 1
	expect_output "^failed: alpha main \\(gh: Must have admin rights"
	[[ "$(writes)" != *"example/alpha main"* ]] || fail "main was changed"
	expect_protected example/beta develop
}

test_home_requires_only_its_own_checks_and_gets_no_topics() {
	make_gh
	make_repo example/home main
	make_repo example/alpha main develop
	make_home example/alpha
	printf '[home]\n\tgithub = example/home\n\tcheck = tests\n\tcheck = typos\n' >>"$home/repos.gitconfig"
	run_protect
	expect_status 0
	expect_ruleset example/home main '["merge","squash"]' '["tests","typos"]'
	expect_settings example/home
	expect_protected example/alpha main
	[[ "$(writes)" != *"example/home topics"* ]] || fail "the home got topics"
	expect_output "^protected: home main$"
	run_protect
	expect_output "^up to date: home main$"
	expect_output "^up to date: home settings$"
}

passed=0
failed=0
for test in $(declare -F | awk '{print $3}' | grep '^test_'); do
	tmp="$(mktemp -d)"
	if (setup_git && "$test"); then
		passed=$((passed + 1))
		echo "ok   $test"
	else
		failed=$((failed + 1))
		echo "FAIL $test"
	fi
	rm -rf "$tmp"
done
echo "$passed passed, $failed failed"
[[ $failed -eq 0 ]]
