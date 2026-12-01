{ pkgs }:

pkgs.runCommand "test-profile-scripts" { nativeBuildInputs = [ pkgs.bats ]; } ''
  SCRIPT_DIR=${../../packages/profile-scripts} bats ${../../packages/profile-scripts/tests.bats}
  touch "$out"
''
