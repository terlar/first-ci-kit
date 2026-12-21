{
  writeShellApplication,
  git,
  gnugrep,
  gnused,
  coreutils,
}:

writeShellApplication {
  name = "gha-path-changes";
  runtimeInputs = [
    git
    gnugrep
    gnused
    coreutils
  ];
  text = builtins.readFile ../glob-to-regex/glob-to-regex.bash + builtins.readFile ./main.bash;
}
