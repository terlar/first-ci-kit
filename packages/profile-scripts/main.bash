# shellcheck shell=bash
# CI profile functions. Rendered inline into pipeline steps (sourced, not
# executed), so nothing here calls exit or changes shell options.
#
# Expects PROFILE_REGISTRY (registry file, relative to the repository root),
# PROFILE_SYSTEM (system the registry paths are for) and a profile_is_cached
# function (path -> status), all set by the renderer.

profile_nix() {
	nix --extra-experimental-features 'nix-command flakes' "$@"
}

# Print the registry store path of profile $1, empty when not recorded or
# recorded for another system.
# Parsed with nix: no jq on the host and no flake inputs fetched.
profile_path() {
	[[ -f $PROFILE_REGISTRY ]] || return 0
	[[ $(profile_nix eval --raw --impure --expr builtins.currentSystem) == "$PROFILE_SYSTEM" ]] || return 0
	# shellcheck disable=SC2016 # ${...} is Nix interpolation
	REGISTRY="$PWD/$PROFILE_REGISTRY" PROFILE="profile-$1" profile_nix eval --raw --impure --expr \
		'(builtins.fromJSON (builtins.readFile (builtins.getEnv "REGISTRY"))).${builtins.getEnv "PROFILE"} or ""'
}

# Put profile $1's tools on PATH: for later steps on GitHub Actions, for the
# rest of the current shell elsewhere. Falls back to evaluating the flake.
profile_enter() {
	local name=$1 path
	path=$(profile_path "$name") || path=""
	if [[ -z $path ]] || ! nix-store --no-gc-warning --realise "$path" >/dev/null; then
		echo "profile-$name not found in nix cache, evaluating flake" >&2
		path=$(profile_nix build --no-link --print-out-paths ".#profile-$name") || return 1
	fi
	if [[ -n ${GITHUB_PATH:-} ]]; then
		echo "$path/bin" >>"$GITHUB_PATH"
	else
		export PATH="$path/bin:$PATH"
	fi
}

# Build profile $1 so the cache's upload mechanism pushes it, unless its
# registry path is already cached.
profile_cache() {
	local name=$1 path
	path=$(profile_path "$name") || path=""
	if [[ -n $path ]] && profile_is_cached "$path"; then
		echo "profile-$name: $path already in cache, skipping"
		return 0
	fi
	profile_nix build --no-link ".#profile-$name"
}

# Print the store paths of all flake inputs (recursively, excluding the flake
# itself), one per line.
profile_flake_input_paths() {
	local archive status=0
	archive=$(mktemp)
	profile_nix flake archive --json >"$archive" &&
		ARCHIVE="$archive" profile_nix eval --raw --impure --expr '
    let f = i: builtins.concatMap (x: [ x.path ] ++ f (x.inputs or { })) (builtins.attrValues i);
    in builtins.concatStringsSep "\n" (f (builtins.fromJSON (builtins.readFile (builtins.getEnv "ARCHIVE"))).inputs)
  ' || status=$?
	rm -f "$archive"
	return "$status"
}
