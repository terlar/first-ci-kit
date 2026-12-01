{ lib, ... }:

let
  top =
    (lib.evalModules {
      modules = [
        ../../top-level
        {
          pipelineDefaults.github-actions.defaultRunsOn = "ubuntu-latest";
          stepBlocks.greet.steps = _: [ { run = "echo hi"; } ];
          profiles.tools.packages = _: throw "profile packages applied during rendering";
          pipelines.sibling = { };
        }
      ];
    }).config;

  # A pipeline module evaluated on its own, outside `pipelines`.
  standalone =
    (lib.evalModules {
      modules = [
        top.pipelineModule
        (
          { allPipelines, profiles, ... }:
          {
            jobs.j = {
              commands = [ "true" ];
              github-actions.settings.siblings = lib.attrNames allPipelines;
              github-actions.settings.profiles = lib.attrNames profiles;
            };
          }
        )
      ];
    }).config;
in
{
  test-pipeline-module-standalone = {
    expr = {
      inherit (standalone.github-actions) defaultRunsOn;
      stepBlocks = lib.attrNames standalone.stepBlocks;
      inherit (standalone.jobs.j.github-actions.settings) siblings profiles;
    };
    expected = {
      defaultRunsOn = "ubuntu-latest";
      stepBlocks = [
        "greet"
        "profile-enter"
      ];
      siblings = [ "sibling" ];
      profiles = [ "tools" ];
    };
  };

  test-pipeline-module-name-fallback = {
    expr = standalone.gitlab-ci.templatePath;
    expected = "${standalone.gitlab-ci.templatesPath}/<name>/template.yml";
  };

  # Under `pipelines` the attribute name still wins over the standalone fallback.
  test-pipeline-module-name = {
    expr = top.pipelines.sibling.gitlab-ci.templatePath;
    expected = "${top.pipelines.sibling.gitlab-ci.templatesPath}/sibling/template.yml";
  };
}
