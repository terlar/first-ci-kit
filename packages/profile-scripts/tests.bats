#!/usr/bin/env bats
# Tests for the profile functions with nix and nix-store mocked.

setup() {
	cd "$BATS_TEST_TMPDIR"
	export calls="$BATS_TEST_TMPDIR/calls"
	: >"$calls"
	export PROFILE_REGISTRY=registry.json PROFILE_SYSTEM=x86_64-linux
	unset GITHUB_PATH

	nix() {
		echo "nix $*" >>"$calls"
		case "$1" in
		eval)
			if [[ $* == *currentSystem* ]]; then
				echo -n "${MOCK_SYSTEM:-x86_64-linux}"
			elif [[ $* == *ARCHIVE* ]]; then
				[[ -z ${MOCK_EVAL_FAIL:-} ]] && echo /nix/store/input
			else
				echo -n "${MOCK_REGISTRY_PATH:-}"
			fi
			;;
		build) echo /nix/store/built-profile ;;
		flake) [[ -z ${MOCK_ARCHIVE_FAIL:-} ]] && echo '{}' ;;
		esac
	}
	nix-store() {
		echo "nix-store $*" >>"$calls"
		[[ -n ${MOCK_CACHED:-} ]]
	}
	profile_is_cached() { [[ -n ${MOCK_CACHED:-} ]]; }
	export -f nix nix-store

	for f in "$SCRIPT_DIR"/*.bash; do
		# shellcheck source=/dev/null
		source "$f"
	done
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
	grep -q 'getEnv "PROFILE"' "$calls"
}

@test "profile_path is empty when the registry is for another system" {
	echo '{}' >registry.json
	MOCK_SYSTEM=aarch64-darwin MOCK_REGISTRY_PATH=/nix/store/abc-profile-tools run profile_path tools
	[ "$status" -eq 0 ]
	[ -z "$output" ]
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

@test "profile_flake_input_paths prints input paths" {
	run profile_flake_input_paths
	[ "$status" -eq 0 ]
	[ "$output" = /nix/store/input ]
	grep -q "nix flake archive --dry-run --json \.$" "$calls"
}

@test "profile_flake_input_paths archives the given flake" {
	run profile_flake_input_paths ./dev
	[ "$status" -eq 0 ]
	grep -q "nix flake archive --dry-run --json ./dev$" "$calls"
}

@test "profile_flake_inputs_upload archives and uploads inputs" {
	run profile_flake_inputs_upload . echo upload
	[ "$status" -eq 0 ]
	[ "$output" = "upload /nix/store/input" ]
	grep -q "nix flake archive --json \\.$" "$calls"
}

@test "profile_flake_inputs_upload skips when there are no inputs" {
	nix() {
		echo "nix $*" >>"$calls"
		case "$1" in
		eval)
			if [[ $* == *ARCHIVE* ]]; then
				echo -n ""
			fi
			;;
		flake) echo '{}' ;;
		esac
	}
	export -f nix
	run profile_flake_inputs_upload . echo upload
	[ "$status" -eq 0 ]
	[ "$output" = ".: no flake inputs, skipping" ]
	! grep -q "nix flake archive --json" "$calls"
}

@test "profile_flake_inputs_upload fails when listing fails" {
	MOCK_ARCHIVE_FAIL=1 run profile_flake_inputs_upload . echo upload
	[ "$status" -ne 0 ]
}

@test "profile_flake_input_paths fails when the archive fails" {
	MOCK_ARCHIVE_FAIL=1 run profile_flake_input_paths
	[ "$status" -ne 0 ]
}

@test "profile_flake_input_paths fails when the eval fails" {
	MOCK_EVAL_FAIL=1 run profile_flake_input_paths
	[ "$status" -ne 0 ]
}
