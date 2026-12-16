# Basalt from its prebuilt Linux release archive: the engine binaries
# patched against nixpkgs' CUDA 13 runtime, and the Python server
# beside them with a nix-built interpreter as its `.venv` (where
# `basalt serve` looks for one: `.venv/bin/python` in its own tree).
#
# The archive is built for Blackwell (sm_120); it needs an NVIDIA
# driver of the R580 branch or newer.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  autoAddDriverRunpath,
  makeWrapper,
  cudaPackages_13,
  python3,
  ffmpeg,
  addDriverRunpath,
  # FFmpeg's shared libraries on the library path: video input for
  # the models that take it. Loaded at run time; off, video is off.
  withVideo ? true,
}:
let
  python = python3.withPackages (
    ps: with ps; [
      # requirements.txt of the release
      numpy
      jinja2
      markupsafe
      regex
      pyyaml
      tqdm
      pillow
      pypdf
      psutil
    ]
  );

  # Libraries the engine and the server load at run time: the driver's
  # (NVML for /metrics) and, with video, FFmpeg's.
  runtimeLibraryPath =
    lib.makeLibraryPath (lib.optional withVideo ffmpeg.lib) + ":${addDriverRunpath.driverLink}/lib";
in
stdenv.mkDerivation (finalAttrs: {
  pname = "basalt";
  version = "0.7.3";

  src = fetchurl {
    url = "https://github.com/jesdga95/basalt/releases/download/v${finalAttrs.version}/basalt-v${finalAttrs.version}-linux-x64.tar.gz";
    hash = "sha256-gAOVplIBV+Agltk5dUjo2g9JIHfhO0yPvECWWRMoUqM=";
  };

  nativeBuildInputs = [
    autoPatchelfHook
    autoAddDriverRunpath
    makeWrapper
  ];

  buildInputs = [
    stdenv.cc.cc.lib
    cudaPackages_13.cuda_cudart
    cudaPackages_13.libcublas
  ];

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    tree=$out/share/basalt
    mkdir -p $tree $out/bin
    cp -r bin serve tools data requirements.txt $tree/
    mkdir -p $out/share/doc/basalt
    cp -r docs README.md LICENSE THIRD_PARTY_LICENSES $out/share/doc/basalt/

    mkdir -p $tree/.venv/bin
    ln -s ${python}/bin/python $tree/.venv/bin/python

    # Wrappers exec the binaries in place, so each still finds its
    # tree (serve/, data/, .venv) from /proc/self/exe.
    for b in basalt basalt-bench basalt-probe basalt-vision; do
      makeWrapper $tree/bin/$b $out/bin/$b \
        --suffix LD_LIBRARY_PATH : ${runtimeLibraryPath}
    done

    runHook postInstall
  '';

  passthru = { inherit python; };

  meta = {
    description = "Local LLM inference engine for NVIDIA Blackwell GPUs, with OpenAI- and Anthropic-compatible APIs";
    homepage = "https://github.com/jesdga95/basalt";
    changelog = "https://github.com/jesdga95/basalt/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "basalt";
  };
})
