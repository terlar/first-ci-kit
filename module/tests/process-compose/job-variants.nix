{ ci-lib, test-lib, ... }:

{
  test-process-compose-job-variants = {
    expr =
      (test-lib.eval-process-compose {
        jobs.lint = {
          variants = {
            go = {
              vars.language = "go";
              steps = [ { run = "setup-go"; } ];
            };
            js.vars.language = "js";
          };
          commands = [ "lint ${ci-lib.variants.ref "language"}" ];
        };
      }).processes;
    expected = {
      lint_go = {
        command = "if [ \"$variant\" = go ]; then\nsetup-go\nfi\nlint go";
        environment = [
          "language=go"
          "variant=go"
        ];
      };
      lint_js = {
        command = "if [ \"$variant\" = go ]; then\nsetup-go\nfi\nlint js";
        environment = [
          "language=js"
          "variant=js"
        ];
      };
      lint = {
        command = ''echo "Job lint complete"'';
        depends_on = {
          lint_go.condition = "process_completed_successfully";
          lint_js.condition = "process_completed_successfully";
        };
      };
    };
  };
}
