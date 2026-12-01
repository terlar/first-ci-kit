# shellcheck shell=bash
# Print the store paths of all inputs of the flake in $1 (default: .),
# recursively and excluding the flake itself, one per line. Dry run: paths
# are computed from the lock file, nothing is fetched.
profile_flake_input_paths() {
	local -x ARCHIVE
	ARCHIVE=$(nix flake archive --dry-run --json "${1:-.}") || return 1
	nix eval --raw --impure --expr '
    let f = i: builtins.concatMap (x: [ x.path ] ++ f (x.inputs or { })) (builtins.attrValues i);
    in builtins.concatStringsSep "\n" (f (builtins.fromJSON (builtins.getEnv "ARCHIVE")).inputs)
  '
}
