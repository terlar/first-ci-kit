# shellcheck shell=bash
# Upload the inputs of flake $1 with command $2..., unless all are cached.
# Inputs are fetched only when some are missing; the upload command is
# expected to skip paths already in the cache.
#
# Expects a profile_is_cached function (paths -> status), set by the renderer.
profile_flake_inputs_upload() {
	local dir=$1 paths
	local -a list
	shift
	paths=$(profile_flake_input_paths "$dir") || return 1
	mapfile -t list <<<"$paths"
	if [[ -z $paths ]] || profile_is_cached "${list[@]}"; then
		echo "$dir: flake inputs already in cache, skipping"
		return 0
	fi
	nix flake archive --json "$dir" >/dev/null || return 1
	"$@" "${list[@]}"
}
