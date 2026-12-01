# shellcheck shell=bash
# Build profile $1 so the cache's upload mechanism pushes it, unless its
# registry path is already cached.
#
# Expects a profile_is_cached function (path -> status), set by the renderer.
profile_cache() {
	local name=$1 path
	path=$(profile_path "$name") || path=""
	if [[ -n $path ]] && profile_is_cached "$path"; then
		echo "profile-$name: $path already in cache, skipping"
		return 0
	fi
	nix build --no-link ".#profile-$name"
}
