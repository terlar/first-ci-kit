#!/usr/bin/env bash
# Scenario driver: applies a change on a throwaway branch of the sandbox repos,
# waits for CI on GitHub and/or GitLab and checks which jobs ran.
# See e2e/README.md.
#
#   e2e/run.sh list
#   e2e/run.sh prepare                      # build the fixture repo from this checkout
#   e2e/run.sh sync                         # prepare, then push it to sandbox main on both
#   e2e/run.sh run <scenario> <github|gitlab>
#   e2e/run.sh all [github|gitlab]          # every scenario, default both
#
# Env: SANDBOX_GITHUB=owner/repo  SANDBOX_GITLAB=group/project
#      E2E_GITHUB_TOKEN / E2E_GITLAB_TOKEN (CI), else the gh/glab login is used
#      WAIT_TIMEOUT=1800 (seconds per pipeline)  E2E_WORK=<fixture repo dir>
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
E2E=$ROOT/e2e
WORK=${E2E_WORK:-${XDG_CACHE_HOME:-$HOME/.cache}/first-ci-kit-e2e/repo}
# shellcheck source=lib.sh
source "$E2E/lib.sh"

# CI provides scoped tokens; gh and glab read these variables.
[ -z "${E2E_GITHUB_TOKEN:-}" ] || export GH_TOKEN=$E2E_GITHUB_TOKEN
[ -z "${E2E_GITLAB_TOKEN:-}" ] || export GITLAB_TOKEN=$E2E_GITLAB_TOKEN

# Public hosts, whatever the default gh/glab context is (e.g. a corporate host).
export GH_HOST=github.com GITLAB_HOST=gitlab.com

# gh prints "use gh event listen" hints when it detects an AI agent environment.
unset AGENT AI_AGENT OPENCODE

POLL=${POLL:-10}
WAIT_TIMEOUT=${WAIT_TIMEOUT:-1800}

die() { echo "error: $*" >&2; exit 2; }
JQ=$(command -v jaq || command -v jq) || die "need jaq or jq"

# Append a harmless, unique line so the file differs (creates it if missing).
bump() {
	mkdir -p "$(dirname "$1")"
	case "$1" in
	*.md) echo "<!-- $RUN_ID -->" >>"$1" ;;
	*) echo "# $RUN_ID" >>"$1" ;;
	esac
}

repo_for() {
	case "$1" in
	github) echo "${SANDBOX_GITHUB:?set SANDBOX_GITHUB=owner/repo}" ;;
	gitlab) echo "${SANDBOX_GITLAB:?set SANDBOX_GITLAB=group/project}" ;;
	*) die "platform must be github or gitlab" ;;
	esac
}

ensure_remote() {
	local platform=$1 url
	case "$platform" in
	github) url="https://github.com/$(repo_for github).git" ;;
	gitlab) url="https://gitlab.com/$(repo_for gitlab).git" ;;
	esac
	git remote get-url "sandbox-$platform" >/dev/null 2>&1 || git remote add "sandbox-$platform" "$url"
}

# Push over https (no SSH key needed): the scoped token if set, else the gh/glab login.
sandbox_push() { # platform git-push-args...
	local platform=$1 helper
	shift
	case "$platform" in
	github)
		if [ -n "${GH_TOKEN:-}" ]; then helper='!f() { echo username=x-access-token; echo password=$GH_TOKEN; }; f'; else helper="!gh auth git-credential"; fi
		;;
	gitlab)
		if [ -n "${GITLAB_TOKEN:-}" ]; then helper='!f() { echo username=oauth2; echo password=$GITLAB_TOKEN; }; f'; else helper="!glab auth git-credential"; fi
		;;
	esac
	local try
	for try in 1 2 3; do
		git -c "credential.helper=" -c "credential.helper=$helper" push "sandbox-$platform" "$@" && return 0
		echo "push failed (attempt $try), retrying" >&2
		sleep 5
	done
	return 1
}

# ---- GitHub ----

github_open_pr() { # branch title body
	local out
	out=$(gh pr create -R "$(repo_for github)" --head "$1" --base main --title "$2" --body "$3" 2>&1) || { echo "$out" >&2; return 1; }
}

github_find_run() { # sha -> run id or empty
	gh run list -R "$(repo_for github)" --commit "$1" --json databaseId,workflowName \
		-q '[.[] | select(.workflowName == "CI")][0].databaseId // empty'
}

github_wait_done() { # run id
	local deadline=$((SECONDS + WAIT_TIMEOUT))
	until [ "$(gh run view "$1" -R "$(repo_for github)" --json status -q .status)" = completed ]; do
		[ $SECONDS -lt $deadline ] || die "timed out waiting for run $1"
		sleep "$POLL"
	done
}

github_results() { # run id
	gh run view "$1" -R "$(repo_for github)" --json jobs --jq '
		.jobs[] | [.name, .conclusion,
			([.steps[]? | select((.name | startswith("Run echo running check")) and .conclusion == "skipped")] | length > 0)
		] | @tsv' |
		while IFS=$'\t' read -r name conclusion variant_skipped; do
			[ "$conclusion" = success ] && [ "$variant_skipped" = true ] && conclusion=variant-skipped
			printf '%s %s\n' "$(normalize_name <<<"$name")" "$conclusion"
		done
}

github_delete_branch() { gh api -X DELETE "repos/$(repo_for github)/git/refs/heads/$1" >/dev/null 2>&1 || true; }

# ---- GitLab ----

gitlab_project() { local p; p=$(repo_for gitlab); echo "${p//\//%2F}"; }

gitlab_open_mr() { # branch title body
	local out
	out=$(glab api -X POST "projects/$(gitlab_project)/merge_requests" \
		-f source_branch="$1" -f target_branch=main -f title="$2" -f description="$3" 2>&1) || { echo "$out" >&2; return 1; }
}

gitlab_find_run() { # sha -> pipeline id or empty
	glab api "projects/$(gitlab_project)/pipelines?sha=$1&order_by=id&sort=desc&per_page=1" |
		"$JQ" -r '.[0].id // empty'
}

gitlab_wait_done() { # pipeline id
	local s deadline=$((SECONDS + WAIT_TIMEOUT))
	while :; do
		s=$(glab api "projects/$(gitlab_project)/pipelines/$1" | "$JQ" -r .status)
		[ $SECONDS -lt $deadline ] || die "timed out waiting for pipeline $1"
		case "$s" in created | waiting_for_resource | preparing | pending | running) sleep "$POLL" ;; *) return 0 ;; esac
	done
}

gitlab_results() { # pipeline id
	glab api --paginate "projects/$(gitlab_project)/pipelines/$1/jobs?per_page=100" |
		"$JQ" -r '.[] | [.id, .name, .status] | @tsv' |
		while IFS=$'\t' read -r id name status; do
			case "$status" in success) r=success ;; failed) r=failure ;; *) r=skipped ;; esac
			if [ "$r" = success ] && [[ "$name" == checks:* ]] &&
				glab api "projects/$(gitlab_project)/jobs/$id/trace" | grep -q 'No changes for variant'; then
				r=variant-skipped
			fi
			printf '%s %s\n' "$(normalize_name <<<"$name")" "$r"
		done
}

gitlab_delete_branch() { glab api -X DELETE "projects/$(gitlab_project)/repository/branches/${1//\//%2F}" >/dev/null 2>&1 || true; }

# ---- driver ----

wait_for_run() { # platform sha -> run id (empty if none appeared)
	local platform=$1 sha=$2 id deadline=$((SECONDS + ${START_TIMEOUT:-300}))
	while [ $SECONDS -lt $deadline ]; do
		id=$("${platform}_find_run" "$sha")
		[ -n "$id" ] && { echo "$id"; return 0; }
		sleep "$POLL"
	done
}

cmd_prepare() {
	local system=x86_64-linux gh gl name dest
	rm -rf "$WORK"
	mkdir -p "$WORK"
	cp -r "$E2E/fixture/." "$WORK/"
	# The fixture runs against this checkout, so the kit under test generates its CI.
	build() { nix build "path:$WORK#legacyPackages.$system.ci-pipelines-$1" --override-input first-ci-kit "path:$ROOT" --no-link --print-out-paths; }
	gh=$(build github-actions)
	gl=$(build gitlab-ci)
	mkdir -p "$WORK/.github/workflows"
	for f in "$gh"/*.yml; do
		name=$(basename "$f" .yml)
		if [ "$name" = default ]; then dest=ci.yml; else dest=$name.yml; fi
		cp -L "$f" "$WORK/.github/workflows/$dest"
	done
	for f in "$gl"/*.yml; do
		name=$(basename "$f" .yml)
		if [ "$name" = default ]; then dest=.gitlab-ci.yml; else dest=gitlab-templates/$name/template.yml; fi
		mkdir -p "$(dirname "$WORK/$dest")"
		cp -L "$f" "$WORK/$dest"
		chmod u+w "$WORK/$dest"
	done
	chmod -R u+w "$WORK"
	git -C "$WORK" init -q -b main
	git -C "$WORK" add -A
	git -C "$WORK" -c commit.gpgsign=false -c user.name=e2e -c user.email=e2e@example.invalid commit -qm "e2e fixture"
}

cmd_push_main() { # [platform...], default both
	local platform platforms=("$@")
	[ ${#platforms[@]} -gt 0 ] || platforms=(github gitlab)
	for platform in "${platforms[@]}"; do
		ensure_remote "$platform"
		sandbox_push "$platform" --force HEAD:refs/heads/main
	done
}

# PRs/MRs need the sandbox main to share history with the scenario commits, so
# reset it once per platform per invocation.
BASE_PUSHED=" "
ensure_base() {
	case "$BASE_PUSHED" in *" $1 "*) return ;; esac
	cmd_push_main "$1"
	BASE_PUSHED="$BASE_PUSHED$1 "
}

# Append the scenario's job graph to the GitHub job summary (whichever platform it ran on);
# one write so concurrent scenarios don't interleave.
job_summary_graph() { # scenario platform rc results-file
	[ -n "${GITHUB_STEP_SUMMARY:-}" ] || return 0
	local wf=.github/workflows/ci.yml
	[ "$2" = github ] || wf=.gitlab-ci.yml
	printf '### %s %s (%s)\n\n```mermaid\n%s\n```\n\n' "$([ "$3" -eq 0 ] && echo ✅ || echo ❌)" "$1" "$2" \
		"$(pipeline-graph "$WORK/$wf" "$4")" >>"$GITHUB_STEP_SUMMARY"
}

run_scenario() { # scenario platform
	local name=$1 platform=$2 file
	file=$E2E/scenarios/$name.sh
	[ -f "$file" ] || die "no scenario $name"
	ensure_remote "$platform"

	# Scenario files define: desc, event, change(), expect=().
	local desc event expect
	# shellcheck disable=SC1090
	source "$file"

	RUN_ID="$(date +%s)-$BASHPID-$RANDOM"
	local work branch sha results id rc=0
	work=$(mktemp -d)
	git worktree add -q --detach "$work" HEAD
	(
		cd "$work"
		change
		git add -A
		git -c commit.gpgsign=false -c user.name=scenario -c user.email=scenario@example.invalid commit -qm "test: $name $RUN_ID"
	)
	sha=$(git -C "$work" rev-parse HEAD)
	branch="scenario/$name-$RUN_ID"

	echo "== $name [$platform] $desc"
	case "$event" in
	push)
		cmd_push_main "$platform"
		sandbox_push "$platform" "$sha:refs/heads/main"
		;;
	pr)
		ensure_base "$platform"
		sandbox_push "$platform" "$sha:refs/heads/$branch"
		if [ "$platform" = github ]; then github_open_pr "$branch" "$name" "$desc"; else gitlab_open_mr "$branch" "$name" "$desc"; fi
		;;
	branch-push)
		sandbox_push "$platform" "$sha:refs/heads/$branch"
		;;
	*) die "unknown event '$event'" ;;
	esac

	if [ ${#expect[@]} -eq 0 ]; then
		START_TIMEOUT=${NO_RUN_WAIT:-120} id=$(wait_for_run "$platform" "$sha")
		if [ -n "$id" ]; then echo "FAIL expected no pipeline, got $id"; rc=1; else echo "ok (no pipeline)"; fi
	else
		id=$(wait_for_run "$platform" "$sha")
		[ -n "$id" ] || { echo "FAIL no pipeline appeared for $sha"; rc=1; }
		if [ $rc -eq 0 ]; then
			"${platform}_wait_done" "$id"
			results=$(mktemp)
			"${platform}_results" "$id" | sort >"$results"
			check_expectations "$results" "${expect[@]}" || { rc=1; echo "-- results:"; cat "$results"; }
			job_summary_graph "$name" "$platform" "$rc" "$results"
			[ $rc -eq 0 ] && echo "ok"
		fi
	fi
	git worktree remove --force "$work" 2>/dev/null || true
	[ "$event" = push ] || "${platform}_delete_branch" "$branch"
	return $rc
}

# Scenarios that only touch their own branch/PR run concurrently; those that
# push sandbox main (event=push) run alone afterwards.
cmd_all() {
	local platforms=${1:-"github gitlab"} failed=0 s p n i out pids=() names=()
	out=$(mktemp -d)
	for p in $platforms; do ensure_base "$p"; done
	for s in "$E2E"/scenarios/*.sh; do
		n=$(basename "$s" .sh)
		[ "$(source "$s"; echo "$event")" != push ] || continue
		for p in $platforms; do
			run_scenario "$n" "$p" >"$out/$n-$p.log" 2>&1 &
			pids+=($!)
			names+=("$n-$p")
		done
	done
	for i in "${!pids[@]}"; do
		wait "${pids[$i]}" || failed=$((failed + 1))
		cat "$out/${names[$i]}.log"
	done
	for s in "$E2E"/scenarios/*.sh; do
		n=$(basename "$s" .sh)
		[ "$(source "$s"; echo "$event")" = push ] || continue
		for p in $platforms; do
			run_scenario "$n" "$p" || failed=$((failed + 1))
		done
	done
	echo "failed: $failed"
	[ "$failed" -eq 0 ]
}

# Build the fixture once per invocation unless a prepared repo is reused.
ensure_work() {
	{ [ -n "${E2E_SKIP_PREPARE:-}" ] && [ -d "$WORK/.git" ]; } || cmd_prepare
	cd "$WORK"
}

case "${1:-}" in
list) for s in "$E2E"/scenarios/*.sh; do (source "$s"; printf '%s\t%s\t%s\n' "$(basename "$s" .sh)" "$event" "$desc"); done ;;
prepare) cmd_prepare ;;
sync) cmd_prepare && cd "$WORK" && cmd_push_main ;;
run) ensure_work && run_scenario "${2:?scenario}" "${3:?github|gitlab}" ;;
all) ensure_work && cmd_all "${2:-}" ;;
*) sed -n '2,14p' "$0"; exit 2 ;;
esac
