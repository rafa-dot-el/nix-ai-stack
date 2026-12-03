# Eval-time provenance gate. Every package of this flake declares meta.sourceProvenance.
# A package whose provenance is not exactly [ fromSource ] must be allowlisted with a reason,
# and an allowlist entry must name a package that exists and is not fromSource-only.
{ lib, runCommand, packages }:
let
  hermesReason = "Hermes Python deps are uv2nix wheels (upstream nix/python.nix sourcePreference = wheel); accepted exception";
  closedReason = "closed source, vendor binary, no source available";

  allowlist = {
    claude-code = closedReason;
    claude-desktop = closedReason;
    claude-desktop-fhs = "FHS wrapper around closed-source claude-desktop vendor binary";
    antigravity-cli = closedReason;
    antigravity-hub = closedReason;
    goose-cli = "statically links the prebuilt librusty_v8 archive (packages/goose-cli/fetchers.nix)";
    goose-desktop = "bundles the Electron runtime from nixpkgs and the goose binary";
    rafa-voice = "bundles fetched model weights (Piper ONNX voice, faster-whisper model); no sourceTypes value for weights, binaryNativeCode is the closest category";
  } // lib.genAttrs [
    "default" "hermesFull" "hermes-slim" "desktop" "hermes-desktop-x11" "hermes-desktop-wayland"
    "hermes-desktop" "ociImage" "minimal"
  ] (_: hermesReason);

  # Provenance as shortNames (e.g. [ "fromSource" ]), or null when the package declares none.
  provenanceNames = p:
    let prov = (p.meta or { }).sourceProvenance or null;
    in if prov == null then null else map (s: s.shortName) prov;

  # The gate over one package set and one allowlist: a list of failure lines, [] when it passes.
  gate = { packages, allowlist }:
    let
      # null when the package passes, else the reason it fails.
      verdict = name: p:
        let names = provenanceNames p;
        in
        if names == null then "no meta.sourceProvenance"
        else if names == [ "fromSource" ] then null
        else if allowlist ? ${name} then null
        else "provenance [${lib.concatStringsSep " " names}] is not [ fromSource ] and not allowlisted";

      # null when the allowlist entry is current, else the reason it is stale.
      staleVerdict = name:
        if !(packages ? ${name}) then "allowlist entry names a package that is not in packages"
        else if provenanceNames packages.${name} == [ "fromSource" ] then "allowlist entry names a fromSource-only package"
        else null;

      packageLines = lib.mapAttrsToList (name: p:
        let r = verdict name p;
        in lib.optionalString (r != null) "${name}: ${r}") packages;
      allowlistLines = lib.mapAttrsToList (name: _:
        let r = staleVerdict name;
        in lib.optionalString (r != null) "allowlist ${name}: ${r}") allowlist;
    in
    lib.filter (line: line != "") (packageLines ++ allowlistLines);

  # Fake packages for the rule tests: only meta.sourceProvenance is read.
  fake = names: { meta.sourceProvenance = map (n: lib.sourceTypes.${n}) names; };

  unitTests = {
    testMissingProvenanceFails = {
      expr = gate { packages = { a = { meta = { }; }; }; allowlist = { }; };
      expected = [ "a: no meta.sourceProvenance" ];
    };
    testUnlistedNonSourceFails = {
      expr = gate { packages = { a = fake [ "binaryNativeCode" ]; }; allowlist = { }; };
      expected = [ "a: provenance [binaryNativeCode] is not [ fromSource ] and not allowlisted" ];
    };
    testAllowlistedNonSourcePasses = {
      expr = gate { packages = { a = fake [ "fromSource" "binaryNativeCode" ]; }; allowlist = { a = "reason"; }; };
      expected = [ ];
    };
    testStaleFromSourceOnlyEntryFails = {
      expr = gate { packages = { a = fake [ "fromSource" ]; }; allowlist = { a = "reason"; }; };
      expected = [ "allowlist a: allowlist entry names a fromSource-only package" ];
    };
    testStaleMissingNameEntryFails = {
      expr = gate { packages = { }; allowlist = { x = "reason"; }; };
      expected = [ "allowlist x: allowlist entry names a package that is not in packages" ];
    };
    testCleanSetPasses = {
      expr = gate {
        packages = { a = fake [ "fromSource" ]; b = fake [ "fromSource" "binaryNativeCode" ]; };
        allowlist = { b = "reason"; };
      };
      expected = [ ];
    };
  };

  unitFailures = lib.runTests unitTests;
  problems = gate { inherit packages allowlist; };
  show = v: lib.generators.toPretty { } v;
in
runCommand "check-provenance" { } (
  if unitFailures == [ ] && problems == [ ] then ''
    echo "[+] provenance: ${toString (builtins.length (builtins.attrNames packages))} packages and ${toString (builtins.length (builtins.attrNames allowlist))} allowlist entries checked; ${toString (builtins.length (builtins.attrNames unitTests))} rule tests passed"
    touch $out
  ''
  else ''
    ${lib.concatMapStrings (f: "echo ${lib.escapeShellArg "[-] rule test ${f.name}: got ${show f.result}, expected ${show f.expected}"}\n") unitFailures}
    ${lib.concatMapStrings (l: "echo ${lib.escapeShellArg "[-] ${l}"}\n") problems}
    exit 1
  ''
)
