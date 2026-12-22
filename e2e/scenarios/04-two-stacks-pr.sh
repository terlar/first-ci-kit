desc="PR touching two stacks runs exactly their union"
event=pr
change() {
	bump terraform/base/db/main.tf
	bump terraform/app/web/main.tf
}
expect=(
	'ran ^base_db_(dev|stg)_plan$'
	'ran ^app_web_(dev|stg)_plan$'
	'idle ^base_net'
)
