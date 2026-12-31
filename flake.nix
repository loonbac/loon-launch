{
  description = "loon-launch — app launcher Wayland para niri (Rust/GTK4)";

  # Rev exacto de nixpkgs que usa el consumidor loon-flakes (rama
  # feat/nixos-26-11), no la rama flotante: con `inputs.nixpkgs.follows` el
  # sistema evalúa el store path que sale de NUESTRO lock, así que los narHash
  # tienen que coincidir. Al moverlo, avisar a loon-flakes: si sus revs
  # divergen, la caché publicada no le sirve a nadie.
  # Mantener sincronizado con `NIXPKGS_REV` de `.github/workflows/cache.yml`.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/c8885d2a398f53541d10ffc942829889bb43c941";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      loon-launch = pkgs.callPackage ./default.nix { };
      # Paquete Blood ADITIVO (T6): `packages.loon-launch` y `default` siguen
      # siendo el paquete Rust de `default.nix`.
      loon-launch-blood = pkgs.callPackage ./nix/blood-package.nix { };
    in
    {
      packages.${system} = {
        inherit loon-launch loon-launch-blood;
        default = loon-launch;
      };

      # Entorno con las librerías nativas que `pkg-config` necesita, para que
      # `nix develop --command cargo test` funcione sin montar el nix-shell a
      # mano. `inputsFrom` replica buildInputs y nativeBuildInputs del paquete.
      devShells.${system}.default = pkgs.mkShell {
        inputsFrom = [ loon-launch ];
      };

      # Instalación por nombre en NixOS, sin overlay ni specialArgs:
      # `imports = [ inputs.loon-launch.nixosModules.default ];`
      # `programs.loon-launch.enable = true;`
      nixosModules.default = import ./nix/module.nix;
    };
}
