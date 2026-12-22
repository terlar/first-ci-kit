desc="A sibling directory sharing a name prefix does not trigger the component (anchoring)"
event=pr
change() { bump terraform/base/net-extra/main.tf; }
expect=(
	'idle ^base_net'
	'idle _plan$'
)
