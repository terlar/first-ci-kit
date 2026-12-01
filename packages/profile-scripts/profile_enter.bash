# shellcheck shell=bash
# Put profile $1's tools on PATH: for later steps on GitHub Actions, for the
# rest of the current shell elsewhere. Falls back to evaluating the flake.
profile_enter() {
	local name=$1 path
	path=$(profile_path "$name") || path=""
	if [[ -z $path ]] || ! nix-store --no-gc-warning --realise "$path" >/dev/null 2>&1; then
		echo "profile-$name not found in nix cache, evaluating flake" >&2
		path=$(nix build --no-link --print-out-paths ".#profile-$name") || return 1
	fi
	if [[ -n ${GITHUB_PATH:-} ]]; then
		echo "$path/bin" >>"$GITHUB_PATH"
	else
		export PATH="$path/bin:$PATH"
	fi
}
