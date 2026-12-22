desc="A file several directories below a component triggers it (/** depth)"
event=pr
change() { bump terraform/base/db/a/b/c/deep.tf; }
expect=(
	'ran ^base_db_(dev|stg)_plan$'
	'idle ^base_net'
	'ran ^checks_tf$'
)
