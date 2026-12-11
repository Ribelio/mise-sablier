---
owner: dotfiles
slug: mise-sablier
about: "mise package manager plugin: declare Sablier groups (created, stopped containers) under [bootstrap.packages]"
---

# mise-sablier

A mise package manager plugin (Lua 5.1) for containers that Sablier starts and stops on demand.
Installed as `sablier`; packages are `"sablier:<group>"`. A group is installed when a container
labelled `sablier.enable=true` and `sablier.group=<group>` exists, running or not.

- `hooks/` the four package hooks; `lib/sablier_project.lua` finds the compose project (from
  mise's working directory up), `lib/sablier_docker.lua` runs docker, `lib/sablier_group.lua`
  compares a group's services with its containers (pure).
- `types/` LuaCATS types, copied verbatim from mise-omp.
- `mise.toml` pins stylua and selene (hk comes from the global tools). `mise.lock` is committed.

## Test

- `mise run test`: isolated mise + `test/fake-docker` and `test/fake-fnox`, a few seconds.
  `test/run.sh <case>...` runs named cases.
- `mise run check`: `hk check --all` (LuaLS, selene, stylua), then the suite. `mise run fix` formats.

## Safety

Sablier owns whether these containers run. Never start, stop, create or remove containers on a
real docker host while working here (goonzo above all). Read-only calls (`docker ps -a`,
`docker compose config`, `mise bootstrap packages status`) are fine.
The suite puts the fakes first on PATH, points `DOCKER_HOST` at a socket that does not exist,
sets HOME to a temp dir and fails if any file appears in it.
Set the `MISE_*` directory variables only the way `test/run.sh` does.

Do not tag: the maintainer tags releases.
