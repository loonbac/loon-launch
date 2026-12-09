# Caché Cachix de loon-launch con el nixpkgs del consumidor (26.11)

## Specs

- S1: `replicar en loon-launch lo que la sesión port ya hizo para port — compilar en GitHub Actions, de forma eficiente, lo más rápido posible, para no compilarlo en local` — el paquete `.#loon-launch` se compila en Actions y se publica en la caché `loon-flakes`.
- S2: `Nuevo .github/workflows/cache.yml ADITIVO (su CI normal intacto): solo x86_64-linux (ubuntu-24.04); triggers push[master] + workflow_dispatch (SIN schedule ...; SIN pull_request ...); job que construye el paquete de la app y hace push a Cachix loon-flakes con el CACHIX_AUTH_TOKEN que ya exista en el repo (ningún secreto nuevo); CLI de cachix vía el nix del propio rev (sin acciones de terceros, respetar hardening actions/*).`
- S3: `Fijar inputs.nixpkgs de loon-launch al rev c8885d2 (pin por SHA, no rama flotante) + relock, de modo que los narHash coincidan con los del consumidor.`
- S4: `el build con tee sin pipefail podía dar verde sin publicar nada — usa set -o pipefail o verifica el push explícitamente.`
- S5: `Sin cambios de comportamiento/API de loon-launch: solo CI/caché/nixpkgs.` y `Sin permisos nuevos: si hiciera falta un NUEVO destino de publicación, secreto o credencial que hoy no existe en tu repo, NO lo crees: detén y repórtalo como bloqueador.`
- S6: `Repórtame al cerrar: URL del run de cache.yml en verde, derivation path publicado (store path), decisiones deliberadas (qué dejaste sin hacer y por qué) y trampas (p. ej. divergencia de revs nixpkgs).`

## Tasks

- [x] T1 (S3): pin de `inputs.nixpkgs` a `c8885d2a398f53541d10ffc942829889bb43c941` + `nix flake lock` (narHash `sha256-XLk/3XG8HewsCup96zvoSelliDgIY5J/uQJTBHFRLLk=`).
- [x] T2 (S1,S2,S4,S5): `.github/workflows/cache.yml` con Nix single-user, build con `pipefail`, tests en todos los disparos, push a Cachix con el secreto existente y verificación del narinfo publicado.
- [x] T3 (S6): verificación en nixos-laptop del store path que el lock produce (`nix build .#loon-launch --dry-run` + `drvPath`).
- [x] T5 (S1,S2): receta de port aplicada verbatim (nombre, job `publish`, sin `disable-local-patch.sh` porque no existe aquí; el paso `Cache de Nix` se retiró por R4-001 en la corrección de esta revisión).
- [ ] T6 (S6): run de `Cachix loon-launch 26.11` en `main` en verde tras el cambio de nombre y confirmación del store path publicado.
- [ ] T4 (S1,S6): push de rama, PR y run de `cache.yml` en verde sobre `main`; reportar URL, store path y trampas a la sesión loon-flakes.

## Log

- L1 (verbatim de la sesión loon-flakes, orden de trabajo): `replicar en loon-launch lo que la sesión port ya hizo para port — compilar en GitHub Actions, de forma eficiente, lo más rápido posible, para no compilarlo en local.`
- L2: evidencia del consumidor: loon-flakes pasa de nixpkgs `a033e66` (nixos-26.05) a `c8885d2a398f53541d10ffc942829889bb43c941` (nixos-26.11) en la rama `feat/nixos-26-11`; consumo vía `github:loonbac/loon-launch` con `inputs.nixpkgs.follows = "nixpkgs"`.
- L3: receta de referencia verificada en port (PRs loonbac/port#30 y #31, ramas `feat/cache-2611` y `feat/cache-2611-pipefail`): `.github/workflows/cache.yml` aditivo, push[master] + workflow_dispatch, nix single-user, cachix CLI desde `github:NixOS/nixpkgs/<rev>#cachix`, `set -o pipefail` en el build.
- L4 (decisión deliberada, diverge de la letra de S2): este repo ya tenía un `cache.yml` cuyo único runner de tests es `nix develop --command cargo test --locked` (no existe `ci/`). Se conserva el trigger `pull_request` y el paso de Tests solo en PRs, para no perder la cobertura de pruebas que la orden dice no tocar (`su CI normal intacto`). En PRs no se publica: el push está guardado por `github.ref`/`event_name`, así que un fork sin secreto solo construye y prueba.
- L9 (seguimiento, corrección): el workflow adopta nombre `Cachix loon-launch 26.11`, job `publish` y concurrency `cachix-loon-launch-2611`, como la receta de port. Se comprobó con la API que `main` NO tiene branch protection ni rulesets (`404 Branch not protected`, `[]`), así que renombrar no rompe ningún required check, y con eso quedan sin efecto los hallazgos R3-001/R4-003 de la revisión nativa. Sustituye a L5.
- L10 (seguimiento, corrección): se había restaurado el `actions/cache` de la receta; la revisión nativa de este candidato lo volvió a marcar (R4-001, CRITICAL): restaurar `/nix/store` sin la base de validez deja rutas no registradas. Se retiró de nuevo, aunque los runs de port pasan con esa caché: manda el hallazgo, no la anécdota de dos corridas. Se conserva la verificación de narinfo del workflow propio como red de seguridad.
- L11 (seguimiento, corrección): se quita `sudo` dentro de la rama que instala `sudo` (bug de la receta, nunca se alcanza en `ubuntu-24.04`): si no hay root ni sudo, el paso falla con error explícito.
- L8 (corrección de la revisión nativa): `cargo test --locked` vuelve a correr en TODOS los disparos y antes de publicar (R3-002/R4-001): nada entra a la caché sin pasar la suite. Se retira el `actions/cache` de `/nix/store` (R4-002): restaurar el store sin la base de validez deja rutas no registradas, y las dependencias ya vienen del Cachix público de nixpkgs.
- L6: secreto `CACHIX_AUTH_TOKEN` ya existe en el repo (2026-11-09) y no se creó ninguno nuevo. Destino de publicación: `loon-flakes` (el mismo que ya usaba el workflow anterior).
- L7: store path verificado en nixos-laptop con el lock nuevo: `.drv` = `/nix/store/1khzick3jwz675f9pvxsjqf241m3mavh-loon-launch-0.1.0.drv`.
