desc="PR touching one component runs only that component's plan"
event=pr
change() { bump terraform/base/net/main.tf; }
expect=(
	'ran ^base_net_(dev|stg)_plan$'
	'idle _deploy$'
	'idle ^base_db'
	'idle ^app_web'
)
