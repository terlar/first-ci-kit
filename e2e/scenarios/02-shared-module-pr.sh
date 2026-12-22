desc="PR touching the shared module runs every plan"
event=pr
change() { bump terraform/modules/shared/main.tf; }
expect=(
	'ran ^base_net_dev_plan$'
	'ran ^base_db_stg_plan$'
	'ran ^app_web_dev_plan$'
	'idle _deploy$'
)
