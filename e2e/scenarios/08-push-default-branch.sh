desc="Push to the default branch plans and deploys only the changed component"
event=push
change() { bump terraform/base/db/main.tf; }
expect=(
	'ran ^base_db_dev_plan$'
	'ran ^base_db_dev_deploy$'
	'ran ^base_db_stg_deploy$'
	'idle ^base_net'
	'idle ^app_web'
)
