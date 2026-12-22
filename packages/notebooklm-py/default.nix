{
  lib,
  python3Packages,
  fetchFromGitHub,
  playwright-driver,
  makeWrapper,
}:

let
  hardening = import ../../lib/hardening.nix { inherit lib; };
in
python3Packages.buildPythonApplication rec {
  pname = "notebooklm-py";
  version = "0.8.7";
  pyproject = true;

  # Built from the upstream git tag v0.8.6 (commit pinned), not from PyPI.
  src = fetchFromGitHub {
    owner = "teng-lin";
    repo = "notebooklm-py";
    rev = "9c6e085cb5f2371348f008b7e609ed9fdeb59f2b";
    hash = "sha256-AHePARhtxDlKWnwA0Ow9ri8vpATMMuA/Ka6H077QzPg=";
  };

  build-system = with python3Packages; [ hatchling hatch-fancy-pypi-readme ];

  nativeBuildInputs = [ makeWrapper ];

  # Core requirements plus the `browser` extra (playwright, for `notebooklm login`).
  # The `mcp` extra (notebooklm-mcp) needs fastmcp==4.1.0, which needs mcp 2.x, mcp-types,
  # httpx2 and more that nixpkgs does not carry yet: deferred until nixpkgs has fastmcp 4.x
  # (2026-11-01). `notebooklm login` needs no patch: checks.notebooklm-py-login-offline.
  dependencies = with python3Packages; [
    httpx
    click
    rich
    filelock
    idna
    typing-extensions
    playwright
  ];

  doCheck = false;

  pythonImportsCheck = [
    "notebooklm"
    "notebooklm.client"
    "notebooklm.auth"
  ];

  makeWrapperArgs = [
    "--set" "PLAYWRIGHT_BROWSERS_PATH" "${playwright-driver.browsers}"
  ] ++ hardening.toWrapperArgs hardening.env.notebooklm-py;

  passthru.hardeningEnv = hardening.env.notebooklm-py;

  meta = {
    description = "Unofficial Python API and CLI for Google NotebookLM";
    homepage = "https://github.com/teng-lin/notebooklm-py";
    license = lib.licenses.mit;
    mainProgram = "notebooklm";
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    platforms = lib.platforms.linux;
  };
}
