desc="Matrix variants: a shared path (ci/**) runs every variant"
event=pr
change() { bump ci/default.nix; }
expect=(
	'ran ^checks_tf$'
	'ran ^checks_shell$'
	'ran ^checks_docs$'
)
