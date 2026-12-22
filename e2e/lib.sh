# Shared helpers. Results are lines of "<normalized job name> <result>", where
# result is success, failure, skipped or variant-skipped. Jobs that never existed are absent.

# GitHub "a / plan" -> "a_plan"; "checks (tf)" -> "checks_tf".
# GitLab "checks: [tf, tf]" -> "checks_tf" (first matrix value only).
normalize_name() {
	sed -E \
		-e 's# / #_#g' \
		-e 's#^([^ ]+) \(([^)]+)\)$#\1_\2#' \
		-e 's#^([^ :]+): \[([^,]+),.*\]$#\1_\2#'
}

# check_expectations <results-file> <expectation>...
# "ran <regex>":  at least one job matches and every match succeeded.
# "idle <regex>": no matching job succeeded or failed (absent or skipped).
# "variant-skipped <regex>": a matrix job whose guard skipped the work.
# Prints one line per failed expectation; returns 1 if any failed.
check_expectations() {
	local results=$1 rc=0 e kind re matches
	shift
	for e in "$@"; do
		kind=${e%% *}
		re=${e#* }
		matches=$(awk -v re="$re" '$1 ~ re' "$results")
		case "$kind" in
		ran)
			if [ -z "$matches" ] || grep -qv ' success$' <<<"$matches"; then
				echo "FAIL ran /$re/: $(tr '\n' ';' <<<"${matches:-no matching job}")"
				rc=1
			fi
			;;
		idle)
			if grep -qE ' (success|failure)$' <<<"$matches"; then
				echo "FAIL idle /$re/: $(grep -E ' (success|failure)$' <<<"$matches" | tr '\n' ';')"
				rc=1
			fi
			;;
		variant-skipped)
			if ! grep -q ' variant-skipped$' <<<"$matches"; then
				echo "FAIL variant-skipped /$re/: $(tr '\n' ';' <<<"${matches:-no matching job}")"
				rc=1
			fi
			;;
		*)
			echo "FAIL unknown expectation kind '$kind'"
			rc=1
			;;
		esac
	done
	return $rc
}
