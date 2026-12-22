{ ci-lib, ... }:

let
  inherit (ci-lib.gitlab-ci) unreferencedInputs;
in
{
  test-lib-unreferenced-inputs-used-in-rules = {
    expr = unreferencedInputs [ "rules" ] { job.rules = "$[[ inputs.rules ]]"; };
    expected = [ ];
  };

  test-lib-unreferenced-inputs-used-without-spaces = {
    expr = unreferencedInputs [ "rules" ] { job.rules = "$[[inputs.rules]]"; };
    expected = [ ];
  };

  test-lib-unreferenced-inputs-used-with-function = {
    expr = unreferencedInputs [ "rules" ] { job.rules = "$[[ inputs.rules | expand_vars ]]"; };
    expected = [ ];
  };

  test-lib-unreferenced-inputs-reports-unused = {
    expr = unreferencedInputs [ "rules" "deploy_rules" ] { job.rules = "$[[ inputs.rules ]]"; };
    expected = [ "deploy_rules" ];
  };

  # A longer input name must not count as a use of a shorter one.
  test-lib-unreferenced-inputs-prefix-is-not-a-use = {
    expr = unreferencedInputs [ "rules" ] { job.rules = "$[[ inputs.rules_extra ]]"; };
    expected = [ "rules" ];
  };

  test-lib-unreferenced-inputs-empty-settings = {
    expr = unreferencedInputs [ "rules" ] { };
    expected = [ "rules" ];
  };
}
