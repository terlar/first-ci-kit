{ pkgs }:

pkgs.runCommand "test-glob-to-regex"
  {
    nativeBuildInputs = [
      pkgs.bats
      pkgs.gnused
      pkgs.gnugrep
      pkgs.dash
    ];
  }
  ''
    export script=${../../packages/glob-to-regex/glob-to-regex.bash}
    bats ${../../packages/glob-to-regex/tests.bats}
    touch $out
  ''
