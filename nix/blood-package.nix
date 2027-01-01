# Paquete Nix del binario Blood de loon-launch (ADITIVO: el paquete Rust de
# `default.nix` sigue siendo `packages.loon-launch` y `default`).
#
# Receta (patrón de PORT en `~/Proyectos/port/flake.nix:40-233`, que sigue en
# 0.0.28) con el compilador Blood 0.0.30 fijado por tarball/hash oficial y
# el chroot con `unshare -Urm` para el sandbox de compilación de Blood.
{
  lib,
  stdenv,
  fetchurl,
  runCommand,
  util-linux,
  coreutils,
  bash,
  clang,
  lld,
  patchelf,
  glibc,
  wayland,
  libxkbcommon,
  libxcb,
  harfbuzz,
  freetype,
  fontconfig,
  vulkan-loader,
}:

let
  # Blood 0.0.30: mismo tarball y hash que el release oficial
  # (sha256 hex 9b79537d6096747979ea1d63d92a14aacd4a041ab8e1b4c6e8e74329ab421083).
  bloodTool = fetchurl {
    url = "https://github.com/anomalyco/blood/releases/download/v0.0.30/blood-0.0.30-linux-x86_64.tar.gz";
    hash = "sha256-Y0cJpd89zqC2kirW1IxCbP6SmH8UV8ShPmeKtJFc8as=";
  };

  # El tarball trae un binario con intérprete GNU `/lib64/ld-linux-...`.
  # No se puede parchear con patchelf: Blood hashea su propia imagen
  # (`/proc/self/exe`) y la compara con la `image` sellada en
  # `std-store/sysroot.k2`; cambiar el binario invalida el std-store.
  # Por eso el build lo ejecuta sin tocar dentro de un chroot armado con
  # `unshare -Urm` en el sandbox (ver buildPhase).
  # (`blood/package.lock` de este repo tiene `deps: []`, así que no hace falta
  # la caché offline `bloodPkgCache` que sí usa PORT.)
  bloodToolchain = runCommand "blood-0.0.30-linux-x86_64" { } ''
    mkdir -p "$out"
    tar -xzf ${bloodTool} -C "$out"
    chmod +x "$out/blood" "$out/blood-dev"
  '';

  # Mismas libs en ejecución que PORT (`~/Proyectos/port/flake.nix:115-125`):
  # el `libwgpu_native.so` vendorizado hace dlopen de `libvulkan.so.1`.
  bloodRuntimeLibs = [
    wayland
    libxkbcommon
    libxcb
    harfbuzz
    freetype
    fontconfig.lib
    vulkan-loader
    stdenv.cc.cc.lib
    stdenv.cc.libc
  ];
  bloodLibPaths = lib.concatMapStringsSep ":" (p: "${p}/lib") bloodRuntimeLibs;
in
stdenv.mkDerivation {
  pname = "loon-launch-blood";
  version = "0.2.0";

  src = lib.cleanSourceWith {
    src = ../.;
    name = "loon-launch-blood-source";
    filter = path: type:
      let base = lib.baseNameOf (toString path);
      in type == "directory"
        || !(lib.elem base [ "target" "result" "dist" ".blood" ]);
  };

  nativeBuildInputs = [ util-linux coreutils bash patchelf ];

  # `blood build` necesita clang y lld (BLOOD_CC apunta al clang de nixpkgs) y
  # un HOME escribible para su estado. El workspace se copia al build dir por
  # Nix; Blood crea `.blood/` al lado. No se reescriben los `include_dirs`
  # relativos de `blood/vendor/ui/pkg/ui/package.blood`: el sandbox de
  # compilación C de Blood rechaza rutas absolutas de /nix/store.
  BLOOD_CC = "${clang}/bin/clang";
  BLOOD_STD_STORE = "${bloodToolchain}/std-store";

  buildPhase = ''
    runHook preBuild
    export HOME="$TMPDIR"
    SRC="$(basename "$PWD")"
    # El binario de Blood necesita su intérprete /lib64 en un chroot (no se
    # puede parchear: ver bloodToolchain). En el sandbox sí hay user namespaces:
    # `unshare -Urm` da root con un mount ns privado. El workspace queda en
    # /build/$SRC y el store en /nix. Mismo patrón que
    # `~/Proyectos/port/flake.nix:153-189`.
    # Fallback sin user namespaces (runners de GitHub recientes lo deniegan:
    # `write failed /proc/self/uid_map`): build directo sin chroot, que
    # requiere sandbox = false en el nix de CI (el host tiene /lib64).
    if unshare -Urm true 2>/dev/null; then
    unshare -Urm bash -c "
      set -e
      R=\"$TMPDIR/root\"
      mkdir -p \"\$R\"/{nix,proc,dev,tmp,etc,build,lib64,bin}
      mount --rbind /nix \"\$R/nix\"
      mount --bind ${glibc}/lib \"\$R/lib64\"
      mount --rbind /proc \"\$R/proc\"
      mount --rbind /dev \"\$R/dev\"
      mount --rbind /etc \"\$R/etc\"
      mount --rbind /bin \"\$R/bin\"
      mount --rbind /build \"\$R/build\"
      chroot \"\$R\" bash -c '
        set -e
        export HOME=/tmp
        export BLOOD_STD_STORE=${bloodToolchain}/std-store
        export BLOOD_CC=${clang}/bin/clang
        export PATH=\"${lib.makeBinPath [ lld clang ]}:/bin\"
        export BLOOD_LLVM_BIN=\"${lld}/bin\"
        cd /build/$SRC/blood
        ${bloodToolchain}/blood build loon_launch.main -o /build/loon-launch
      '
    "
    else
      export BLOOD_LLVM_BIN="${lld}/bin"
      # Blood pide el linker como ld.lld-<major de clang> y el wrapper de
      # nixpkgs lo rechaza si ese nombre no está en PATH: se enlaza el
      # ld.lld de Nix con los nombres versionados que Blood puede pedir.
      mkdir -p "$TMPDIR/lld-links"
      for v in 14 15 16 17 18 19 20 21 22; do
        ln -sf "${lld}/bin/ld.lld" "$TMPDIR/lld-links/ld.lld-$v"
      done
      export PATH="$TMPDIR/lld-links:${lib.makeBinPath [ lld clang ]}:$PATH"
      cd blood
      ${bloodToolchain}/blood build loon_launch.main -o "$TMPDIR/loon-launch"
      cd ..
    fi
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 "$TMPDIR/loon-launch" "$out/bin/loon-launch"
    # El binario enlaza contra `libwgpu_native.so` (DT_NEEDED) y este .so hace
    # dlopen de `libvulkan.so.1` en ejecución. DT_RUNPATH no es transitivo: un
    # dlopen solo consulta el RUNPATH del propio .so, así que instalamos la
    # copia vendorizada en `$out/lib` y le ponemos RUNPATH (postFixup).
    install -Dm755 blood/vendor/ui/pkg/ui/linux/third_party/libs/libwgpu_native.so \
      "$out/lib/libwgpu_native.so"
    # Mismas cabeceras que el paquete Rust (`default.nix:18-21`).
    mkdir -p "$out/share/loon-launch"
    cp -r assets/headers "$out/share/loon-launch/headers"
    runHook postInstall
  '';

  postFixup = ''
    patchelf --set-interpreter "$(cat ${stdenv.cc.libc}/nix-support/dynamic-linker)" "$out/bin/loon-launch"
    patchelf --set-rpath "${bloodLibPaths}" "$out/lib/libwgpu_native.so"
    patchelf --set-rpath "$out/lib:${bloodLibPaths}" "$out/bin/loon-launch"
  '';

  meta = {
    description = "loon-launch (Blood rewrite): app launcher Wayland para niri";
    license = lib.licenses.mit;
    mainProgram = "loon-launch";
    # La toolchain de Blood viene de un release x86_64-linux.
    platforms = [ "x86_64-linux" ];
  };
}
