#!/usr/bin/env bash
# Offline test of the harness helpers: no GitHub or GitLab access needed.
set -euo pipefail
cd "$(dirname "$0")"
source ./lib.sh

fail() { echo "selftest FAIL: $*" >&2; exit 1; }
eq() { [ "$2" = "$3" ] || fail "$1: want '$2' got '$3'"; }

eq "github reusable" "a_b_dev_plan" "$(echo 'a_b_dev / plan' | normalize_name)"
eq "github matrix" "checks_tf" "$(echo 'checks (tf)' | normalize_name)"
eq "gitlab matrix" "checks_tf" "$(echo 'checks: [tf, tf]' | normalize_name)"
eq "gitlab plain" "a_b_dev_plan" "$(echo 'a_b_dev_plan' | normalize_name)"

r=$(mktemp)
printf '%s\n' 'x_plan success' 'x_deploy skipped' 'y_plan failure' >"$r"
check_expectations "$r" 'ran ^x_plan$' 'idle ^x_deploy$' 'idle ^z' >/dev/null || fail "should pass"
check_expectations "$r" 'ran ^y_plan$' >/dev/null && fail "failed job counts as not ran"
check_expectations "$r" 'ran ^z' >/dev/null && fail "absent job counts as not ran"
check_expectations "$r" 'idle ^x_plan$' >/dev/null && fail "success is not idle"
check_expectations "$r" 'idle ^y_plan$' >/dev/null && fail "failure is not idle"
check_expectations "$r" 'bogus x' >/dev/null && fail "unknown kind must fail"
if command -v pipeline-graph >/dev/null; then
	wf=$(mktemp)
	echo '{"jobs":{"changes":{},"a":{"needs":["changes"]},"b":{"needs":["changes","a"]},"summary":{"needs":["a","b"]}}}' >"$wf"
	g=$(pipeline-graph "$wf" "$r")
	grep -q 'a --> b' <<<"$g" || fail "graph edge"
	grep -qE 'changes|summary' <<<"$g" && fail "graph hides changes/summary"
	d=$(mktemp -d)
	echo '{"include":[{"local":"t.yml","inputs":{"n":"x","pn":[{"job":"top"}]}}],"stages":["s"],"top":{}}' >"$d/ci.yml"
	printf '{"spec":{}}\n---\n{"$[[ inputs.n ]]_p":{"needs":"$[[ inputs.pn ]]"},"$[[ inputs.n ]]_d":{"needs":[{"job":"$[[ inputs.n ]]_p"}]}}\n' >"$d/t.yml"
	g=$(pipeline-graph "$d/ci.yml")
	grep -q 'top --> x_p' <<<"$g" && grep -q 'x_p --> x_d' <<<"$g" || fail "gitlab graph: $g"
fi
echo "selftest ok"
