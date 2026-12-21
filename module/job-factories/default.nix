{
  lib,
  ci-lib,
  config,
  ...
}:

let
  inherit (ci-lib) variants;

  # Paths per branch of a raw job definition.
  # shortcut: only reads plain `branches.<b>.changes.paths` attrs, not mkMerge/mkIf-wrapped ones; evaluate the job if needed.
  branchPaths = job: lib.mapAttrs (_: b: b.changes.paths or [ ]) (job.branches or { });

  withoutPaths =
    job:
    job
    // lib.optionalAttrs (job ? branches) {
      branches = lib.mapAttrs (
        _: b: b // lib.optionalAttrs (b ? changes) { changes = removeAttrs b.changes [ "paths" ]; }
      ) job.branches;
    };

  applyMatrix =
    name: factory:
    let
      apps = factory.applications;
      first = lib.head apps;
      stepsArg = factory.variantArgs.steps;
      argNames = lib.unique (lib.concatMap lib.attrNames apps);
      varying = lib.filter (
        n: n != stepsArg && lib.any (a: (a.${n} or null) != (first.${n} or null)) apps
      ) argNames;
      vars = lib.filter (n: lib.all (a: builtins.isString (a.${n} or null)) apps) varying;
      others = lib.subtractLists vars varying;

      noSteps = a: a // lib.optionalAttrs (stepsArg != null) { ${stepsArg} = [ ]; };

      singleJob =
        result:
        let
          jobs = result.jobs or { };
        in
        lib.throwIf (lib.length (lib.attrNames jobs) != 1 || (result.jobSets or { }) != { })
          "jobFactories.${name}: mode = \"matrix\" needs fn to return exactly one job and no jobSets"
          (lib.head (lib.attrValues jobs));

      template = singleJob (factory.fn (noSteps first // lib.genAttrs vars variants.ref));

      mkVariant =
        index: app:
        let
          values = lib.genAttrs vars (n: app.${n});
          concrete = singleJob (factory.fn (noSteps app));
          consistent = variants.equalModuloFunctions (withoutPaths (variants.bind values template)) (
            withoutPaths concrete
          );
        in
        lib.throwIfNot consistent
          ''
            jobFactories.${name}: application ${toString index} renders differently from the matrix job.
            In mode = "matrix", fn may use ${lib.concatStringsSep ", " vars} only inside strings${
              lib.optionalString (others != [ ])
                "; differing non-string arguments (${lib.concatStringsSep ", " others}) may only affect change paths"
            }.
            Move the difference into a string argument or variantArgs, or use mode = "jobs".''
          {
            name =
              if factory.variantArgs.name != null then
                app.${factory.variantArgs.name}
              else if vars == [ ] then
                toString index
              else
                lib.concatMapStringsSep "-" (n: app.${n}) vars;
            value = {
              vars = values;
              changes = lib.unique (lib.concatLists (lib.attrValues (branchPaths concrete)));
              steps = lib.optionals (stepsArg != null) (app.${stepsArg} or [ ]);
            };
            paths = branchPaths concrete;
          };

      built = lib.imap0 mkVariant apps;
    in
    lib.optional (apps != [ ]) {
      jobs.${factory.matrixJobName} = lib.mkMerge [
        template
        {
          variants = lib.listToAttrs (map (v: { inherit (v) name value; }) built);
          branches = lib.mapAttrs (_: paths: { changes.paths = lib.concatLists paths; }) (
            lib.zipAttrs (map (v: v.paths) built)
          );
        }
      ];
    };

  applied = lib.pipe config.jobFactories [
    (lib.mapAttrsToList (
      name: factory:
      if factory.mode == "matrix" then applyMatrix name factory else map factory.fn factory.applications
    ))
    lib.concatLists
  ];
  applyAll = attr: lib.mkMerge (builtins.catAttrs attr applied);
in
{
  imports = [ ./interface.nix ];

  config = {
    jobs = applyAll "jobs";
    jobSets = applyAll "jobSets";
  };
}
