# Each case: glob, then files that must match, then (after --) files that must not.
matches() {
  local glob=$1 regex
  shift
  regex=$(bash -c 'source "$script"; glob_to_regex "$1"' _ "$glob")
  local expect=yes f
  for f in "$@"; do
    if [ "$f" = -- ]; then expect=no; continue; fi
    if printf '%s\n' "$f" | grep -qE "^(${regex})$"; then got=yes; else got=no; fi
    [ "$got" = "$expect" ] || { echo "glob '$glob' (regex '$regex') file '$f': expected $expect"; return 1; }
  done
}

@test "exact path, dot is literal" {
  matches 'a/b.txt' a/b.txt -- a/bxtxt a/b.txt/c
}
@test "* stays within a path component" {
  matches 'docs/*' docs/a.md -- docs/a/b.md docs
}
@test "*.ext" {
  matches '*.md' README.md -- a/README.md README.mdx
}
@test "trailing /** matches dir and everything below" {
  matches 'src/**' src src/a src/a/b.c -- srcx/a other/src/a
}
@test "/**/ matches zero or more directories" {
  matches 'a/**/b.txt' a/b.txt a/x/b.txt a/x/y/b.txt -- a/xb.txt b.txt
}
@test "leading **/ matches any prefix" {
  matches '**/main.tf' main.tf a/main.tf a/b/main.tf -- xmain.tf a/main.tfx
}
@test "**/* matches files at any depth" {
  matches 'm/**/*' m/a m/a/b m/a/b/c -- other/a
}
@test "bare ** matches anything" {
  matches '**' a a/b/c
}
@test "dot inside pattern with *" {
  matches 'a.b/**/c.*' a.b/c.x a.b/d/c.y -- aXb/c.x a.b/c
}
@test "works under dash (POSIX sh)" {
  run dash -c '. "$script"; glob_to_regex "src/**/*.go"'
  [ "$status" -eq 0 ]
  [ "$output" = 'src/(.*/)?[^/]*\.go' ]
}
