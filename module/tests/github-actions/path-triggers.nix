{ test-lib, ... }:

{
  # pathTriggers is enabled by default: job changes.paths propagate to
  # on.push/on.pull_request.paths when the event is triggered.
  test-github-actions-path-triggers-enabled-by-default = {
    expr =
      (test-lib.eval-github-actions {
        jobs.job1.branches.default = {
          triggers.onPush = true;
          changes.paths = [ "a/**" ];
        };
      }).on.push.paths;
    expected = [ "a/**" ];
  };

  # Explicitly disabling pathTriggers suppresses path filters.
  test-github-actions-path-triggers-disabled-explicitly = {
    expr =
      (test-lib.eval-github-actions {
        github-actions.pathTriggers.enable = false;
        jobs.job1.branches.default = {
          triggers.onPush = true;
          changes.paths = [ "a/**" ];
        };
      }).on.push
        ? paths;
    expected = false;
  };

  # Enabled: on.push.paths / on.pull_request.paths are the union of every
  # enabled job's branches.*.changes.paths, restricted to branches that
  # trigger that event.
  test-github-actions-path-triggers-union = {
    expr =
      let
        result = test-lib.eval-github-actions {
          github-actions.pathTriggers.enable = true;
          jobs = {
            job1.branches.default = {
              triggers.onPush = true;
              changes.paths = [ "a/**" ];
            };
            job2.branches.release = {
              triggers = {
                onPush = true;
                onMergeRequest = true;
              };
              changes.paths = [
                "b/*"
                "a/**"
              ];
            };
          };
        };
      in
      {
        push = result.on.push.paths;
        pull_request = result.on.pull_request.paths;
      };
    expected = {
      push = [
        "a/**"
        "b/*"
      ];
      pull_request = [
        "a/**"
        "b/*"
      ];
    };
  };

  # A disabled job's changes.paths are excluded from the union.
  test-github-actions-path-triggers-skips-disabled-jobs = {
    expr =
      (test-lib.eval-github-actions {
        github-actions.pathTriggers.enable = true;
        jobs = {
          job1.branches.default = {
            triggers.onPush = true;
            changes.paths = [ "a/**" ];
          };
          job2 = {
            enable = false;
            branches.default = {
              triggers.onPush = true;
              changes.paths = [ "b/*" ];
            };
          };
        };
      }).on.push.paths;
    expected = [ "a/**" ];
  };

  # pathTriggers.extraPaths is folded into the union alongside job paths.
  test-github-actions-path-triggers-extra-paths = {
    expr =
      (test-lib.eval-github-actions {
        github-actions.pathTriggers = {
          enable = true;
          extraPaths = [ "x.nix" ];
        };
        jobs.job1.branches.default = {
          triggers.onPush = true;
          changes.paths = [ "a/**" ];
        };
      }).on.push.paths;
    expected = [
      "a/**"
      "x.nix"
    ];
  };

  # A job triggered by an event without changes.paths runs on any change, so
  # that event gets no path filter. Other events keep theirs.
  test-github-actions-path-triggers-skip-event-with-unfiltered-job = {
    expr =
      let
        result = test-lib.eval-github-actions {
          jobs = {
            lint.branches.default.triggers.onMergeRequest = true;
            deploy.branches.default = {
              triggers = {
                onPush = true;
                onMergeRequest = true;
              };
              changes.paths = [ "a/**" ];
            };
          };
        };
      in
      {
        push = result.on.push.paths or null;
        pull_request = result.on.pull_request.paths or null;
      };
    expected = {
      push = [ "a/**" ];
      pull_request = null;
    };
  };

  # A disabled unfiltered job does not suppress the filter.
  test-github-actions-path-triggers-ignores-disabled-unfiltered-job = {
    expr =
      (test-lib.eval-github-actions {
        jobs = {
          lint = {
            enable = false;
            branches.default.triggers.onPush = true;
          };
          deploy.branches.default = {
            triggers.onPush = true;
            changes.paths = [ "a/**" ];
          };
        };
      }).on.push.paths;
    expected = [ "a/**" ];
  };

  # A job without own paths but with triggers follows its triggering jobs, so
  # it does not suppress the filter.
  test-github-actions-path-triggers-keeps-filter-for-triggered-job = {
    expr =
      (test-lib.eval-github-actions {
        jobs = {
          deploy.branches.default = {
            triggers.onPush = true;
            changes.paths = [ "a/**" ];
          };
          smoke-test = {
            branches.default.triggers.onPush = true;
            triggers = [ "deploy" ];
          };
        };
      }).on.push.paths;
    expected = [ "a/**" ];
  };
}
