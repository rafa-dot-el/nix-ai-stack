{
  lib,
  buildGoModule,
  fetchFromGitHub,
  go_1_26,
  runCommand,
}:

let
  # go.mod requires go >= 1.26.0; pinned here, not taken from the consumer's nixpkgs default.
  buildGo126Module = buildGoModule.override { go = go_1_26; };
in
buildGo126Module (finalAttrs: {
  pname = "mcp-taskfile";
  version = "0.1.0";

  src = fetchFromGitHub {
    owner = "rafa-dot-el";
    repo = "mcp-taskfile";
    tag = "v${finalAttrs.version}";
    hash = "sha256-qQiaW4mi/11fdf9qBpxkX+L8SzQ1ni9d8ILmheB/qCY=";
  };

  vendorHash = "sha256-wk98caz5H0JdLUjUVL8NPjWm0ie24bj/vr/MZPnMt2s=";

  env.CGO_ENABLED = "0";
  ldflags = [
    "-s"
    "-w"
    "-X main.version=${finalAttrs.version}"
  ];

  passthru.tests.smoke = runCommand "mcp-taskfile-smoke" { } ''
    set -euo pipefail
    export HOME=$TMPDIR

    version_text=$(${finalAttrs.finalPackage}/bin/mcp-taskfile --version)
    [ "$version_text" = "mcp-taskfile ${finalAttrs.version}" ] || { echo "[-] mcp-taskfile --version: $version_text"; exit 1; }
    echo "[+] mcp-taskfile --version: $version_text"

    # One task, so the server has exactly one tool to list.
    project=$TMPDIR/project
    mkdir -p "$project"
    cat > "$project/Taskfile.yml" <<'EOF'
    version: "3"
    tasks:
      hello:
        desc: Say hello
        cmds:
          - echo hello
    EOF

    # MCP over stdio: initialize, the initialized notification, then tools/list.
    # Stdin stays open until the tools/list reply is written: the server reports
    # EOF as a critical error and drops replies still in flight when stdin closes.
    mkfifo "$TMPDIR/requests"
    timeout 60 ${finalAttrs.finalPackage}/bin/mcp-taskfile --dir "$project" < "$TMPDIR/requests" > "$TMPDIR/replies.jsonl" 2> "$TMPDIR/stderr.log" &
    server=$!
    exec 3> "$TMPDIR/requests"
    printf '%s\n' \
      '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"smoke","version":"0"}}}' \
      '{"jsonrpc":"2.0","method":"notifications/initialized"}' \
      '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' >&3
    for _ in $(seq 600); do
      grep -q '"id":2' "$TMPDIR/replies.jsonl" && break
      sleep 0.1
    done
    exec 3>&-
    wait "$server" || true

    grep '"id":1' "$TMPDIR/replies.jsonl" | grep -q '"serverInfo"' || { echo "[-] no initialize reply"; cat "$TMPDIR/replies.jsonl"; exit 1; }
    grep '"id":2' "$TMPDIR/replies.jsonl" | grep -q '"name":"hello"' || { echo "[-] tools/list does not list hello"; cat "$TMPDIR/replies.jsonl"; exit 1; }
    echo "[+] mcp-taskfile lists the hello tool over stdio"
    touch $out
  '';

  meta = {
    description = "MCP server that exposes Taskfile tasks as tools";
    homepage = "https://github.com/rafa-dot-el/mcp-taskfile";
    changelog = "https://github.com/rafa-dot-el/mcp-taskfile/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.gpl3Plus;
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    platforms = lib.platforms.all;
    mainProgram = "mcp-taskfile";
  };
})
