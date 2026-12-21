{ lib }:

let
  prefix = "@first-ci-kit:matrix:";
  suffix = "@";

  # Apply `f` to every string in `value`, keys included; functions pass through.
  mapStrings =
    f: value:
    if builtins.isString value then
      f value
    else if builtins.isList value then
      map (mapStrings f) value
    else if builtins.isAttrs value && !lib.isDerivation value then
      lib.mapAttrs' (name: v: lib.nameValuePair (f name) (mapStrings f v)) value
    else
      value;
in
rec {
  # Backend-neutral reference to matrix variable `name`. Rendered per backend
  # (`${{ matrix.<name> }}`, `${<name>}`) or replaced by the value in jobs mode.
  ref = name: "${prefix}${name}${suffix}";

  # Replace references in `value` with `render name`, for the given var names.
  substitute =
    names: render: value:
    let
      from = map ref names;
      to = map render names;
    in
    mapStrings (builtins.replaceStrings from to) value;

  # Replace references with the matching value from `vars`.
  bind = vars: substitute (lib.attrNames vars) (name: vars.${name});

  # Vars of every variant plus the automatic `variant`, keyed by variant name.
  withVariant = lib.mapAttrs (name: v: v.vars // { variant = name; });

  # Every var name referenceable in a job with these variants.
  varNames =
    variants:
    lib.unique ([ "variant" ] ++ lib.concatMap (v: lib.attrNames v.vars) (lib.attrValues variants));

  # Shell script entries running each variant's steps only for that variant,
  # selected by the `variant` env var. `toLines` renders steps to lines.
  scriptLines =
    toLines: variants:
    lib.concatLists (
      lib.mapAttrsToList (
        variant: v:
        let
          lines = toLines v.steps;
        in
        lib.optional (lines != [ ]) ''
          if [ "$variant" = ${lib.escapeShellArg variant} ]; then
          ${lib.concatStringsSep "\n" lines}
          fi''
      ) variants
    );

  # Structural equality ignoring functions (module definitions may contain them).
  equalModuloFunctions =
    a: b:
    if builtins.isFunction a && builtins.isFunction b then
      true
    else if builtins.isList a && builtins.isList b then
      builtins.length a == builtins.length b && lib.all lib.id (lib.zipListsWith equalModuloFunctions a b)
    else if builtins.isAttrs a && builtins.isAttrs b && !lib.isDerivation a then
      lib.attrNames a == lib.attrNames b
      && lib.all (name: equalModuloFunctions a.${name} b.${name}) (lib.attrNames a)
    else
      a == b;

  # Glob (as used in changes.paths) to an anchored ERE; mirrors gha-path-changes.
  globToRegex =
    glob:
    let
      escaped = builtins.replaceStrings [ "." ] [ "\\." ] glob;
      marks = [
        "__DIRANY__"
        "__SLASHANY__"
        "__ANYSLASH__"
        "__ANYANY__"
      ];
      marked = builtins.replaceStrings [ "/**/" "/**" "**/" "**" ] marks escaped;
      single = builtins.replaceStrings [ "*" ] [ "[^/]*" ] marked;
    in
    builtins.replaceStrings marks [ "/(.*/)?" "(/.*)?" "(.*/)?" ".*" ] single;

  globsToRegex = globs: "^(${lib.concatMapStringsSep "|" globToRegex globs})$";

  # GitHub step `if` combining `cond` with the step's own `if`, if any.
  andIf =
    cond: step:
    if step ? "if" then
      "(${cond}) && (${lib.removeSuffix "}}" (lib.removePrefix "\${{" step."if")})"
    else
      cond;
}
