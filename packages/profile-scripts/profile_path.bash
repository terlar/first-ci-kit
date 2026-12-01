# shellcheck shell=bash
# Print the registry store path of profile $1, empty when not recorded or
# recorded for another system. Parsed with nix: no jq on the host and no
# flake inputs fetched.
#
# Expects PROFILE_REGISTRY (registry file, relative to the repository root)
# and PROFILE_SYSTEM (system the registry paths are for), set by the renderer.
profile_path() {
	[[ -f $PROFILE_REGISTRY ]] || return 0
	[[ $(nix eval --raw --impure --expr builtins.currentSystem) == "$PROFILE_SYSTEM" ]] || return 0
	# shellcheck disable=SC2016 # ${...} is Nix interpolation
	REGISTRY="$PWD/$PROFILE_REGISTRY" PROFILE="profile-$1" nix eval --raw --impure --expr \
		'(builtins.fromJSON (builtins.readFile (builtins.getEnv "REGISTRY"))).${builtins.getEnv "PROFILE"} or ""'
}
