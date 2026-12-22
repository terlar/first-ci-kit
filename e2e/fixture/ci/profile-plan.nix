{
  # Child pipeline: a GitHub reusable workflow and a GitLab component. Plain
  # shell commands keep runs fast; the plan file exercises the artifact round trip.
  first-ci-kit.pipelines.profile-plan = {
    inputs = {
      stack.description = "Stack name";
      component.description = "Component name";
      deployment.description = "Deployment name";
    };

    gitlab-ci = {
      defaultStage = "main";
      transformJobName =
        name: "$[[ inputs.stack ]]_$[[ inputs.component ]]_$[[ inputs.deployment ]]_${name}";
      inputs = {
        rules = {
          type = "array";
          default = [ ];
          description = "GitLab CI rules for the plan job.";
        };
        deploy_rules = {
          type = "array";
          default = [ ];
          description = "GitLab CI rules for the deploy job.";
        };
        plan_needs = {
          type = "array";
          default = [ ];
          description = "Jobs that must complete before plan runs.";
        };
      };
    };

    github-actions = {
      defaultRunsOn = "ubuntu-latest";
      changes.enable = true;
    };

    jobs = {
      plan = {
        gitlab-ci.rules = "$[[ inputs.rules ]]";
        gitlab-ci.needs = "$[[ inputs.plan_needs ]]";
        commands = [
          "mkdir -p out"
          "echo \"plan $STACK/$COMPONENT/$DEPLOYMENT\" > \"out/plan-$STACK-$COMPONENT-$DEPLOYMENT\""
        ];
        artifacts.upload = {
          name = "\${{ inputs.stack }}-\${{ inputs.component }}-\${{ inputs.deployment }}-plan";
          paths = [ "out/plan-$STACK-$COMPONENT-$DEPLOYMENT" ];
          retentionDays = 1;
        };
      };

      deploy = {
        # The caller's event: pull requests plan only.
        github-actions."if" = "\${{ github.event_name == 'push' }}";
        gitlab-ci.rules = "$[[ inputs.deploy_rules ]]";
        needs = [ { job = "plan"; } ];
        commands = [
          "grep \"plan $STACK/$COMPONENT/$DEPLOYMENT\" \"out/plan-$STACK-$COMPONENT-$DEPLOYMENT\""
        ];
        artifacts.download = {
          name = "\${{ inputs.stack }}-\${{ inputs.component }}-\${{ inputs.deployment }}-plan";
          path = "out";
        };
      };
    };
  };
}
