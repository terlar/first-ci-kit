# shellcheck shell=bash
# Upload the inputs of flake $1 with command $2.... Inputs are fetched before
# upload; the upload command is expected to skip paths already in the cache.
profile_flake_inputs_upload() {
	local dir=$1 paths
	local -a list
	shift
	paths=$(profile_flake_input_paths "$dir") || return 1
	mapfile -t list <<<"$paths"
	if [[ -z $paths ]]; then
		echo "$dir: no flake inputs, skipping"
		return 0
	fi
	nix flake archive --json "$dir" >/dev/null || return 1
	"$@" "${list[@]}"
}
