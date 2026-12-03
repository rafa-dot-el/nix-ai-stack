# voice.nix — local voice for hermesFull.
#
#   - Piper (TTS), faster-whisper (STT): Hermes's uv2nix venv, through the "piper" and
#     "voice" dependency groups (default.nix extraDependencyGroups).
#   - Wake word: sherpa-onnx and pypinyin come from nixpkgs' python314 set, which carries
#     the exact versions Hermes's "wake-sherpa" group pins (1.13.8, 0.55.0). The group
#     itself is not used: upstream's uv2nix set cannot build sherpa-onnx on Linux, because
#     its _sherpa_onnx.so needs libonnxruntime.so, which only sherpa-onnx-core ships, and
#     that set does not put sherpa-onnx-core on the autoPatchelf search path.
#   - sentencepiece: nixpkgs ships 0.2.1, not the 0.2.2 pin. The 0.2.2 sdist cannot be built
#     offline (its bundled C++ fetches abseil), so the cp314 wheels Hermes's uv.lock pins are
#     used, one per Linux architecture.
#   - Model assets (Piper voice, faster-whisper model): packages/voice/assets.nix, shared
#     with rafa-voice.
{ pkgsHermesRev, fetchurl, runCommand }:

let
  py = pkgsHermesRev.python314.pkgs;

  # numpy is the venv's (voice group), not nixpkgs' copy: an extraPythonPackages closure
  # with a second numpy fails upstream's collision check. dependencies drives
  # propagatedBuildInputs; dontCheckRuntimeDeps keeps the dist-info requirement unpatched.
  sherpa-onnx = py.sherpa-onnx.overridePythonAttrs (old: {
    dependencies = builtins.filter (p: (p.pname or p.name or "") != "numpy") (old.dependencies or [ ]);
    dontCheckRuntimeDeps = true;
  });

  sentencepiece = py.buildPythonPackage {
    pname = "sentencepiece";
    version = "0.2.2";
    format = "wheel";
    src = fetchurl (
      {
        x86_64-linux = {
          url = "https://files.pythonhosted.org/packages/24/b3/718847349da7b25c8220ed86d85b89080af94740b2d87a59198104ae5c51/sentencepiece-0.2.2-cp314-cp314-manylinux_2_27_x86_64.manylinux_2_28_x86_64.whl";
          hash = "sha256-jUSyAjSQX/Ait9U1950fgjrXZwyYUcxPA83DR4fNs6s=";
        };
        aarch64-linux = {
          url = "https://files.pythonhosted.org/packages/10/ca/1b6c251321901cbf8a2d2e48b8b70eb82a449011b766af52a228d0a90b6b/sentencepiece-0.2.2-cp314-cp314-manylinux_2_27_aarch64.manylinux_2_28_aarch64.whl";
          hash = "sha256-FALY7jbw2FCO6OeCrQ8x5DSEezY1Pxs/2/gcOQCLJLE=";
        };
      }.${pkgsHermesRev.stdenv.hostPlatform.system}
    );
    nativeBuildInputs = [ pkgsHermesRev.autoPatchelfHook ];
    buildInputs = [ pkgsHermesRev.stdenv.cc.cc.lib ];
    dontCheckRuntimeDeps = true;
    doCheck = false;
  };
in
{
  # extraPythonPackages of the Hermes wrapper: PYTHONPATH-injected, checked against the
  # venv for name collisions by upstream's postInstall.
  hermes-voice-dependencies = [
    sherpa-onnx
    py.pypinyin
    sentencepiece
  ];

  # The voice and STT model come from packages/voice, shared with rafa-voice.
  inherit (import ./packages/voice/assets.nix { inherit fetchurl runCommand; })
    piperVoiceDir piperVoiceName fasterWhisperModelDir fasterWhisperModelName;
}
