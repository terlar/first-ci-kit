{ lib, ... }:

let
  expandPipelineNeed =
    jobSets: need:
    if need.jobSet != null then
      map (job: {
        inherit job;
        inherit (need) optional artifacts;
      }) jobSets.${need.jobSet}.jobs
    else
      [
        {
          inherit (need) job optional artifacts;
        }
      ];
in
{
  # Resolve a job image reference against the shared imageRegistry. Only
  # entries found in the registry get the repository prefix (relative entries,
  # i.e. without "/"); any other image reference is used literally.
  resolveImage =
    repository: registry: image:
    if registry ? ${image} then
      let
        entry = registry.${image};
      in
      if repository != null && !lib.hasInfix "/" entry then "${repository}/${entry}" else entry
    else
      image;

  # Component names as found by stackDiscovery. With `stackName` set, the
  # names under `path`; otherwise "<stack>/<component>" across stacks.
  # Defaults mirror the stackDiscovery option defaults.
  discoverComponentNames =
    {
      path,
      stackName ? null,
      excludeDirs ? [ "modules" ],
      deployments ? { },
      ...
    }:
    let
      deps = {
        subdirectory = "deployments";
        detection = "directories";
        extension = ".tfvars";
      }
      // deployments;

      subdirs =
        dir:
        lib.pipe dir [
          builtins.readDir
          (lib.filterAttrs (_: type: type == "directory"))
          builtins.attrNames
        ];

      isComponent =
        dir:
        let
          entries = builtins.readDir dir;
        in
        if deps.subdirectory != null then
          (entries.${deps.subdirectory} or "") == "directory"
        else if deps.detection == "files" then
          builtins.any (lib.hasSuffix deps.extension) (builtins.attrNames entries)
        else
          builtins.any (t: t == "directory") (builtins.attrValues entries);

      componentsIn = dir: lib.filter (name: isComponent "${dir}/${name}") (subdirs dir);
    in
    if stackName != null then
      componentsIn path
    else
      lib.concatMap (stack: map (c: "${stack}/${c}") (componentsIn "${path}/${stack}")) (
        lib.filter (s: !builtins.elem s excludeDirs) (subdirs path)
      );

  documentsToYAML = lib.concatMapStringsSep "---\n" (x: (builtins.toJSON x) + "\n");

  types = import ./types.nix { inherit lib; };

  jobToNeed = job: {
    inherit job;
    artifacts = false;
    optional = true;
  };

  # Expand a single pipeline need given a jobSets attrset.
  # Returns a list of { job, optional, artifacts }.
  inherit expandPipelineNeed;

  # Expand a list of pipeline needs into a flat list of { job, optional, artifacts }.
  expandPipelineNeeds = jobSets: needs: lib.flatten (map (expandPipelineNeed jobSets) needs);

  replaceVariables =
    variables:
    let
      from = lib.pipe variables [
        builtins.attrNames
        (map (x: "{${x}}"))
      ];
      to = builtins.attrValues variables;
    in
    map (builtins.replaceStrings from to);

  gitlab-ci = import ./gitlab-ci.nix { inherit lib; };
  process-compose = import ./process-compose.nix { inherit lib; };
  stepBlocks = import ./step-blocks.nix { inherit lib; };
  variants = import ./variants.nix { inherit lib; };

  # Shell function `glob_to_regex`, inlined into scripts that match changes.paths.
  globToRegexScript =
    lib.removeSuffix "\n" (builtins.readFile ../../packages/glob-to-regex/glob-to-regex.bash) + "\n";
}
