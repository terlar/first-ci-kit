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

  # Only compared, so blanking (rather than removing) the paths suffices.
  withoutPaths =
    job:
    lib.recursiveUpdate job {
      branches = lib.mapAttrs (_: _: { changes.paths = null; }) (job.branches or { });
    };

  applyMatrix =
    name: factory:
    let
      inherit (factory) applications variantArgs;
      stepsArg = variantArgs.steps;

      differs = n: lib.length (lib.unique (map (a: a.${n} or null) applications)) > 1;
      # Differing string args become matrix vars; any other differing arg must not affect the job.
      partitioned = lib.pipe applications [
        (lib.concatMap lib.attrNames)
        lib.unique
        (lib.remove stepsArg)
        (lib.filter differs)
        (lib.partition (n: lib.all (a: lib.isString (a.${n} or null)) applications))
      ];
      vars = partitioned.right;
      others = partitioned.wrong;

      noSteps = a: a // lib.optionalAttrs (stepsArg != null) { ${stepsArg} = [ ]; };

      singleJob =
        result:
        let
          jobs = lib.attrValues (result.jobs or { });
        in
        lib.throwIf (lib.length jobs != 1 || (result.jobSets or { }) != { })
          "jobFactories.${name}: mode = \"matrix\" needs fn to return exactly one job and no jobSets"
          (lib.head jobs);

      callJob = lib.flip lib.pipe [
        noSteps
        factory.fn
        singleJob
      ];

      template = callJob (lib.head applications // lib.genAttrs vars variants.ref);
      concretes = map callJob applications;

      variantName =
        index: application:
        if variantArgs.name != null then
          application.${variantArgs.name}
        else if vars == [ ] then
          toString index
        else
          lib.concatMapStringsSep "-" (n: application.${n}) vars;

      mkVariant =
        index: application:
        let
          values = lib.getAttrs vars application;
          concrete = lib.elemAt concretes index;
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
          (
            lib.nameValuePair (variantName index application) {
              vars = values;
              changes = lib.pipe concrete [
                branchPaths
                lib.attrValues
                lib.concatLists
                lib.unique
              ];
              steps = lib.optionals (stepsArg != null) (application.${stepsArg} or [ ]);
            }
          );
    in
    lib.optional (applications != [ ]) {
      jobs.${factory.matrixJobName} = lib.mkMerge [
        template
        {
          variants =
            let
              list = lib.imap0 mkVariant applications;
              names = map (v: v.name) list;
            in
            lib.throwIf (lib.length (lib.unique names) != lib.length names)
              "jobFactories.${name}: duplicate variant names ${toString names}; set variantArgs.name to a unique argument"
              (lib.listToAttrs list);
          branches = lib.pipe concretes [
            (map branchPaths)
            (lib.zipAttrsWith (_: lib.concatLists))
            (lib.mapAttrs (_: paths: { changes.paths = paths; }))
          ];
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
  applyAll = attr: lib.mkMerge (lib.catAttrs attr applied);
in
{
  imports = [ ./interface.nix ];

  config = {
    jobs = applyAll "jobs";
    jobSets = applyAll "jobSets";
  };
}
