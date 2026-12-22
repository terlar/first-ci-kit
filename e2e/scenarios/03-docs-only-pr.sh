desc="PR touching only README.md runs no component job; only the docs variant"
event=pr
change() { bump README.md; }
expect=(
	'idle _plan$'
	'idle _deploy$'
	'ran ^checks_docs$'
	'variant-skipped ^checks_tf$'
	'variant-skipped ^checks_shell$'
)
