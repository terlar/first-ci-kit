desc="Matrix variants: a .tf change runs the tf variant, shell and docs variants skip"
event=pr
change() { bump terraform/base/net/main.tf; }
expect=(
	'ran ^checks_tf$'
	'variant-skipped ^checks_shell$'
	'variant-skipped ^checks_docs$'
)
