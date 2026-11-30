{ pkgs }:

pkgs.runCommand "test-profile-scripts" { nativeBuildInputs = [ pkgs.bats ]; } ''
  SCRIPT=${../../packages/profile-scripts/main.bash} bats ${../../packages/profile-scripts/tests.bats}
  touch "$out"
''
