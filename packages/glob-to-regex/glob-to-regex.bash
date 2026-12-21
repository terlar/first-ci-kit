# Convert a changes.paths glob to an ERE (unanchored).
# Use placeholders for ** patterns first, then convert *, then restore
# placeholders — this prevents the * in ERE replacements (e.g. .*)
# from being incorrectly re-converted by the s|\*|[^/]*| step.
#   /**/   →  /(.*/)?   (zero or more intermediate directories)
#   /**    →  (/.*)?    (optional slash + anything, at end)
#   **/    →  (.*/)?    (zero or more leading directories)
#   **     →  .*        (any characters including slashes)
#   *      →  [^/]*     (any characters within a single path component)
#   .      →  \.        (literal dot)
glob_to_regex() {
	printf '%s' "$1" |
		sed \
			-e 's/\./\\./g' \
			-e 's|/\*\*/|__DIRANY__|g' \
			-e 's|/\*\*|__SLASHANY__|g' \
			-e 's|\*\*/|__ANYSLASH__|g' \
			-e 's|\*\*|__ANYANY__|g' \
			-e 's|\*|[^/]*|g' \
			-e 's|__DIRANY__|/(.*/)?|g' \
			-e 's|__SLASHANY__|(/.*)?|g' \
			-e 's|__ANYSLASH__|(.*/)?|g' \
			-e 's|__ANYANY__|.*|g'
}
