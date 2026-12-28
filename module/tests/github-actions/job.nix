{ lib, test-lib, ... }:

{
  test-github-actions-job-basic = {
    expr = test-lib.eval-github-actions {
      github-actions.defaultRunsOn = "ubuntu-latest";
      jobs.job1 = {
        checkout = true;
        commands = [ "echo 'Run your script here'" ];
      };
    };
    expected = {
      jobs.job1 = {
        runs-on = "ubuntu-latest";
        steps = [
          { uses = "actions/checkout@v7"; }
          { run = "echo 'Run your script here'"; }
        ];
      };
    };
  };

  test-github-actions-job-transform-name = {
    expr = test-lib.eval-github-actions {
      github-actions.transformJobName = builtins.replaceStrings [ ":" ] [ "_" ];
      jobs = {
        "job:a" = { };
        "job:b".needs = [
          { job = "job:a"; }
        ];
      };
    };
    expected = {
      jobs = {
        job_a = {
          steps = [ { uses = "actions/checkout@v7"; } ];
        };
        job_b = {
          needs = [ "job_a" ];
          steps = [ { uses = "actions/checkout@v7"; } ];
        };
      };
    };
  };

  test-github-actions-job-enable = {
    expr = test-lib.eval-github-actions {
      jobs = {
        job-a = { };
        job-b.enable = false;
        job-c.needs = [
          { job = "job-a"; }
          { job = "job-b"; }
        ];
      };
    };
    expected = {
      jobs = {
        job-a = {
          steps = [ { uses = "actions/checkout@v7"; } ];
        };
        job-c = {
          needs = [ "job-a" ];
          steps = [ { uses = "actions/checkout@v7"; } ];
        };
      };
    };
  };

  test-github-actions-job-per-backend-disable = {
    expr = test-lib.eval-github-actions {
      github-actions.defaultRunsOn = "ubuntu-latest";
      jobs = {
        job-a = {
          commands = [ "echo job-a" ];
        };
        job-b = {
          commands = [ "echo job-b" ];
          github-actions.enable = false;
        };
        job-c = {
          commands = [ "echo job-c" ];
          needs = [ { job = "job-b"; } ];
        };
      };
    };
    expected = {
      jobs = {
        job-a = {
          runs-on = "ubuntu-latest";
          steps = [
            { uses = "actions/checkout@v7"; }
            { run = "echo job-a"; }
          ];
        };
        job-c = {
          runs-on = "ubuntu-latest";
          steps = [
            { uses = "actions/checkout@v7"; }
            { run = "echo job-c"; }
          ];
        };
      };
    };
  };

  test-github-actions-job-global-disable-overrides-per-backend-enable = {
    expr = test-lib.eval-github-actions {
      github-actions.defaultRunsOn = "ubuntu-latest";
      jobs = {
        job-a = {
          commands = [ "echo job-a" ];
        };
        job-b = {
          commands = [ "echo job-b" ];
          enable = false;
          github-actions.enable = true;
        };
      };
    };
    expected = {
      jobs = {
        job-a = {
          runs-on = "ubuntu-latest";
          steps = [
            { uses = "actions/checkout@v7"; }
            { run = "echo job-a"; }
          ];
        };
      };
    };
  };

  # fetchDepth = 0 on a job adds with.fetch-depth = 0 to the checkout step.
  test-github-actions-job-fetch-depth = {
    expr = test-lib.eval-github-actions {
      github-actions.defaultRunsOn = "ubuntu-latest";
      jobs.job1 = {
        checkout.fetchDepth = 0;
        commands = [ "git log" ];
      };
    };
    expected = {
      jobs.job1 = {
        runs-on = "ubuntu-latest";
        steps = [
          {
            uses = "actions/checkout@v7";
            "with"."fetch-depth" = 0;
          }
          { run = "git log"; }
        ];
      };
    };
  };

  test-github-actions-action-registry-defaults-pinned = {
    expr = lib.pipe (lib.evalModules { modules = [ ../../top-level ]; }).config.actionRegistry [
      lib.attrValues
      (refs: refs != [ ] && lib.all (ref: builtins.match ".*@[0-9a-f]{40}" ref != null) refs)
    ];
    expected = true;
  };

  test-github-actions-job-action-registry-checkout = {
    expr = test-lib.eval-github-actions {
      github-actions.defaultRunsOn = "ubuntu-latest";
      github-actions.actionRegistry.checkout = "actions/checkout@abc";
      jobs.job1 = {
        checkout = true;
        commands = [ "echo hello" ];
      };
    };
    expected = {
      jobs.job1 = {
        runs-on = "ubuntu-latest";
        steps = [
          { uses = "actions/checkout@abc"; }
          { run = "echo hello"; }
        ];
      };
    };
  };

  test-github-actions-job-action-registry-keeps-other-defaults = {
    expr = test-lib.eval-github-actions {
      github-actions.defaultRunsOn = "ubuntu-latest";
      github-actions.actionRegistry.checkout = "actions/checkout@abc";
      jobs.job1 = {
        commands = [ "build" ];
        artifacts.download.name = "in";
        artifacts.upload = {
          name = "out";
          paths = [ "out" ];
        };
      };
    };
    expected = {
      jobs.job1 = {
        runs-on = "ubuntu-latest";
        steps = [
          { uses = "actions/checkout@abc"; }
          {
            uses = "actions/download-artifact@v8";
            "with".name = "in";
          }
          { run = "build"; }
          {
            uses = "actions/upload-artifact@v7";
            "with" = {
              name = "out";
              path = "out";
            };
          }
        ];
      };
    };
  };

  # Deprecated alias of actionRegistry.checkout.
  test-github-actions-job-custom-checkout-action = {
    expr = test-lib.eval-github-actions {
      github-actions.defaultRunsOn = "ubuntu-latest";
      github-actions.checkoutAction = "actions/checkout@v5";
      jobs.job1 = {
        checkout = true;
        commands = [ "echo hello" ];
      };
    };
    expected = {
      jobs.job1 = {
        runs-on = "ubuntu-latest";
        steps = [
          { uses = "actions/checkout@v5"; }
          { run = "echo hello"; }
        ];
      };
    };
  };

  # fetchDepth = null (default) omits the with block entirely.
  test-github-actions-job-fetch-depth-null-omits-with = {
    expr = test-lib.eval-github-actions {
      jobs.job1.commands = [ "echo hi" ];
    };
    expected = {
      jobs.job1.steps = [
        { uses = "actions/checkout@v7"; }
        { run = "echo hi"; }
      ];
    };
  };

  # ref adds with.ref to the checkout step.
  test-github-actions-job-ref = {
    expr = test-lib.eval-github-actions {
      github-actions.defaultRunsOn = "ubuntu-latest";
      jobs.job1 = {
        checkout.ref = "production";
        commands = [ "tofu apply" ];
      };
    };
    expected = {
      jobs.job1 = {
        runs-on = "ubuntu-latest";
        steps = [
          {
            uses = "actions/checkout@v7";
            "with".ref = "production";
          }
          { run = "tofu apply"; }
        ];
      };
    };
  };

  # ref and fetchDepth both set merge into the same with block.
  test-github-actions-job-ref-and-fetch-depth = {
    expr = test-lib.eval-github-actions {
      github-actions.defaultRunsOn = "ubuntu-latest";
      jobs.job1 = {
        checkout.ref = "production";
        checkout.fetchDepth = 1;
        commands = [ "tofu apply" ];
      };
    };
    expected = {
      jobs.job1 = {
        runs-on = "ubuntu-latest";
        steps = [
          {
            uses = "actions/checkout@v7";
            "with" = {
              ref = "production";
              "fetch-depth" = 1;
            };
          }
          { run = "tofu apply"; }
        ];
      };
    };
  };

  # ref = null (default) omits the with.ref field.
  test-github-actions-job-ref-null-omits-with = {
    expr = test-lib.eval-github-actions {
      jobs.job1.commands = [ "echo hi" ];
    };
    expected = {
      jobs.job1.steps = [
        { uses = "actions/checkout@v7"; }
        { run = "echo hi"; }
      ];
    };
  };

  # ref referencing an env var is translated to the env context.
  test-github-actions-job-ref-env-var = {
    expr = test-lib.eval-github-actions {
      jobs.job1 = {
        checkout.ref = "$REF";
        env.REF = "production";
        commands = [ "echo hi" ];
      };
    };
    expected = {
      jobs.job1 = {
        env.REF = "production";
        steps = [
          {
            uses = "actions/checkout@v7";
            "with".ref = "\${{ env.REF }}";
          }
          { run = "echo hi"; }
        ];
      };
    };
  };

  # ref referencing workflow-level env is translated too.
  test-github-actions-job-ref-workflow-env-var = {
    expr =
      (test-lib.eval-github-actions {
        github-actions.settings.env.REF = "production";
        jobs.job1 = {
          checkout.ref = "\${REF}";
          commands = [ "echo hi" ];
        };
      }).jobs.job1.steps;
    expected = [
      {
        uses = "actions/checkout@v7";
        "with".ref = "\${{ env.REF }}";
      }
      { run = "echo hi"; }
    ];
  };
}
