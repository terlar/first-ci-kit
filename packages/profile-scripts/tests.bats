#!/usr/bin/env bats
# Tests for main.bash with nix and nix-store mocked.

setup() {
	cd "$BATS_TEST_TMPDIR"
	export calls="$BATS_TEST_TMPDIR/calls"
	: >"$calls"
	export PROFILE_REGISTRY=registry.json
	unset GITHUB_PATH

	nix() {
		echo "nix $*" >>"$calls"
		case "$1" in
		eval) echo -n "${MOCK_REGISTRY_PATH:-}" ;;
		build) echo /nix/store/built-profile ;;
		esac
	}
	nix-store() {
		echo "nix-store $*" >>"$calls"
		[[ -n ${MOCK_CACHED:-} ]]
	}
	profile_is_cached() { [[ -n ${MOCK_CACHED:-} ]]; }
	export -f nix nix-store

	# shellcheck source=/dev/null
	source "$SCRIPT"
}

@test "profile_path is empty without a registry file" {
	run profile_path tools
	[ "$status" -eq 0 ]
	[ -z "$output" ]
	! grep -q "nix eval" "$calls"
}

@test "profile_path reads the profile key from the registry" {
	echo '{}' >registry.json
	MOCK_REGISTRY_PATH=/nix/store/abc-profile-tools run profile_path tools
	[ "$output" = /nix/store/abc-profile-tools ]
	grep -q '"profile-tools" or' "$calls"
}

@test "profile_enter uses the cached registry path on GitHub Actions" {
	echo '{}' >registry.json
	export GITHUB_PATH="$BATS_TEST_TMPDIR/github_path" MOCK_CACHED=1 MOCK_REGISTRY_PATH=/nix/store/abc-profile-tools
	profile_enter tools
	[ "$(cat "$GITHUB_PATH")" = /nix/store/abc-profile-tools/bin ]
	! grep -q "nix build" "$calls"
}

@test "profile_enter falls back to the flake when not cached" {
	echo '{}' >registry.json
	export GITHUB_PATH="$BATS_TEST_TMPDIR/github_path" MOCK_REGISTRY_PATH=/nix/store/abc-profile-tools
	profile_enter tools 2>/dev/null
	[ "$(cat "$GITHUB_PATH")" = /nix/store/built-profile/bin ]
	grep -q "nix build --no-link --print-out-paths .#profile-tools" "$calls"
}

@test "profile_enter falls back to the flake when not recorded" {
	export GITHUB_PATH="$BATS_TEST_TMPDIR/github_path"
	profile_enter tools 2>/dev/null
	[ "$(cat "$GITHUB_PATH")" = /nix/store/built-profile/bin ]
}

@test "profile_enter exports PATH outside GitHub Actions" {
	echo '{}' >registry.json
	export MOCK_CACHED=1 MOCK_REGISTRY_PATH=/nix/store/abc-profile-tools
	profile_enter tools
	[[ $PATH == /nix/store/abc-profile-tools/bin:* ]]
}

@test "profile_cache skips cached profiles" {
	echo '{}' >registry.json
	export MOCK_CACHED=1 MOCK_REGISTRY_PATH=/nix/store/abc-profile-tools
	run profile_cache tools
	[ "$status" -eq 0 ]
	[[ $output == *"already in cache"* ]]
	! grep -q "nix build" "$calls"
}

@test "profile_cache builds uncached profiles" {
	echo '{}' >registry.json
	export MOCK_REGISTRY_PATH=/nix/store/abc-profile-tools
	profile_cache tools >/dev/null
	grep -q "nix build --no-link .#profile-tools" "$calls"
}
