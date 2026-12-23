{ lib, ci-lib, ... }:

let
  test-lib = rec {
    assertRunTests =
      tests:
      lib.pipe tests [
        lib.runTests
        (map (
          test@{
            name,
            expected,
            result,
          }:
          if builtins.isAttrs expected && builtins.isAttrs result then
            {
              inherit name;
              expected = filterDivergedAttrsRecursive expected result;
              result = filterDivergedAttrsRecursive result expected;
            }
          else
            test
        ))
        (lib.generators.toPretty { })
        (res: lib.assertMsg (res == "[ ]") res)
      ];

    filterDivergedAttrsRecursive =
      lhs: rhs:
      let
        pred = path: v: (!lib.hasAttrByPath path rhs || (lib.getAttrFromPath path rhs) != v);
        recurse =
          path: set:
          lib.listToAttrs (
            lib.concatMap (
              name:
              let
                v = set.${name};
                p = path ++ [ name ];
              in
              if pred p v then [ (lib.nameValuePair name (if lib.isAttrs v then recurse p v else v)) ] else [ ]
            ) (lib.attrNames set)
          );
      in
      recurse [ ] lhs;

    evalConfig =
      modules:
      let
        eval = lib.evalModules {
          modules = [
            ./..
            # Stable refs so expectations don't churn when Renovate bumps the pinned defaults.
            {
              github-actions.actionRegistry = lib.mapAttrs (_: lib.mkOverride 900) {
                checkout = "actions/checkout@v7";
                upload-artifact = "actions/upload-artifact@v7";
                download-artifact = "actions/download-artifact@v8";
              };
            }
          ]
          ++ (lib.toList modules);
        };
      in
      eval.config;

    eval-github-actions = modules: (evalConfig modules).github-actions.settings;

    eval-gitlab-ci = modules: (evalConfig modules).gitlab-ci.settings;
    eval-gitlab-ci-documents = modules: (evalConfig modules).gitlab-ci.fileDocuments;

    # Evaluate the deferredModule settings value through lib.evalModules so
    # that the result is a plain config attrset (e.g. { processes = { … } })
    # rather than the raw deferred module wrapper with _file annotations.
    eval-process-compose =
      modules:
      let
        inherit ((evalConfig modules).process-compose) settings;
      in
      (lib.evalModules {
        modules = [
          { _module.freeformType = lib.types.anything; }
          settings
        ];
      }).config;
  };

  tests = lib.pipe ./. [
    lib.filesystem.listFilesRecursive
    (builtins.filter (
      path:
      path != ./default.nix
      && lib.hasSuffix ".nix" (toString path)
      # Exclude fixture files (plain Nix attrsets used by tests, not test modules themselves)
      && !(lib.hasInfix "/fixtures/" (toString path))
    ))
    (map (path: import path { inherit lib ci-lib test-lib; }))
    lib.mergeAttrsList
  ];
in
test-lib.assertRunTests tests
