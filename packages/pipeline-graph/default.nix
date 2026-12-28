{
  writeShellApplication,
  jaq,
  gawk,
}:

writeShellApplication {
  name = "pipeline-graph";
  runtimeInputs = [
    jaq
    gawk
  ];
  text = builtins.readFile ./main.bash;
}
