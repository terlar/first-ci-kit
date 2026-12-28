# Mermaid flowchart of a generated GitHub Actions workflow or GitLab CI file: jobs and their needs.
# Usage: pipeline-graph <workflow.yml|.gitlab-ci.yml> [results-file]
# results-file lines are "<job name> <success|failure|skipped|...>"; when given,
# nodes are colored by outcome. The change-detection and summary jobs are hidden.
wf=${1:?usage: pipeline-graph <workflow.yml> [results-file]}
results=${2:-}

hidden='^(changes|summary)$'

# One line per job: the job name, then the names of the jobs it needs (tab separated).
job_lines() {
	if jaq -e 'has("jobs")' "$wf" >/dev/null; then
		jaq -r '.jobs | to_entries[] | [.key] + (.value.needs // []) | @tsv' "$wf"
		return
	fi
	# GitLab: top-level jobs, plus jobs from local include templates ($[[ inputs.x ]] filled in).
	jaq -r 'del(.stages, .include, .default, .workflow, .variables, .spec) | to_entries[]
		| [.key] + ((.value.needs // []) | map(if type == "object" then .job else . end)) | @tsv' "$wf"
	jaq -c '(.include // [])[] | select(.local) | [.local, (.inputs // {})]' "$wf" |
		while read -r inc; do
			path=$(jaq -r '.[0]' <<<"$inc")
			# shellcheck disable=SC2016
			jaq -rs --argjson in "$(jaq -c '.[1]' <<<"$inc")" '
				def interp: gsub("\\$\\[\\[ inputs\\.(?<n>[a-z_]+) \\]\\]"; $in[.n]);
				.[1] | to_entries[] | (.key | interp) as $k
				| [$k] + ((.value.needs // [])
					| if type == "string" then $in[capture("inputs\\.(?<n>[a-z_]+)").n] else . end
					| map((if type == "object" then .job else . end) | interp)) | @tsv' \
				"$(dirname "$wf")/$path"
		done
}

lines=$(job_lines)
echo "flowchart LR"
cut -f1 <<<"$lines" | sort -u | grep -Ev "$hidden" | while read -r job; do
	class=""
	if [ -n "$results" ]; then
		status=$(awk -v k="$job" '
			$1 == k || index($1, k "_") == 1 { s[$2]++ }
			END { print (s["failure"] ? "failure" : s["success"] ? "success" : "skipped") }' "$results")
		class=":::$status"
	fi
	echo "  ${job}[\"$job\"]$class"
done
nodes=$(cut -f1 <<<"$lines")
while IFS=$'\t' read -r -a f; do
	for from in "${f[@]:1}"; do
		[[ "$from" =~ $hidden || "${f[0]}" =~ $hidden ]] && continue
		grep -qxF "$from" <<<"$nodes" && echo "  $from --> ${f[0]}"
	done
done <<<"$lines"
if [ -n "$results" ]; then
	echo "  classDef success fill:#2da44e,color:#fff"
	echo "  classDef failure fill:#cf222e,color:#fff"
	echo "  classDef skipped fill:#d0d7de,color:#57606a"
fi
