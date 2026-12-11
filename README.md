# mise-sablier

A [mise](https://mise.jdx.dev) package manager plugin for [Sablier](https://sablierapp.dev) groups:
docker containers that must exist, stopped, so Sablier can start them on demand. It lets a stack
declare them in its `mise.toml`, next to the projects it keeps running with `[bootstrap.compose]`:

```toml
[bootstrap.packages]
"sablier:college" = "latest"
```

`mise bootstrap packages apply`, run in the stack's directory, creates the group's containers
without starting them. `status` shows whether they exist, and `prune --manager sablier` removes the
containers of groups that mise created and no config declares any more.

## Install

Pin a tag. A full commit SHA after the `#` also works and cannot move; mise rejects
abbreviated SHAs.

```toml
# mise.toml
[bootstrap.plugins]
sablier = "https://github.com/Ribelio/mise-sablier#v0.1.0"
```

```sh
mise bootstrap plugins apply
# or, without a config entry:
mise plugins install package:sablier 'https://github.com/Ribelio/mise-sablier#v0.1.0'
```

Without `#`, you get the default branch.

`docker` (with the compose plugin) and `fnox` must be on `PATH`, or in your global `[tools]`.
mise does not install them for you. Tools declared only in a project's `mise.toml` are not visible
to plugins.

## Package names

```
"sablier:<group>" = "latest"
```

`<group>` is the value of the `sablier.group` label. A service is in the group when its compose
file gives it both labels:

```yaml
services:
  anki-sync-server:
    labels:
      - sablier.enable=true
      - sablier.group=college
```

## Which compose project

A package entry has no option for a path, and mise tells a package plugin nothing about the
config file that declared it. A stack's `mise.toml` is active only when mise runs in that
directory or below it, so mise-sablier uses the compose project there: the nearest directory, from
mise's working directory up, that holds `compose.yaml`, `compose.yml`, `docker-compose.yaml` or
`docker-compose.yml`, which is where `docker compose` itself looks.

Declare each group in the `mise.toml` next to the compose file that defines it, and run
`apply` in that directory. If there is no compose file, or the project has no service in the
group, `apply` fails and says so. It never guesses another project.

If the project directory has a `fnox.toml`, every compose command runs as
`fnox exec -- docker compose ...` there: compose interpolates the whole file, secrets included,
even to read it.

## What it does

| Command | docker calls |
| --- | --- |
| `status`, `apply` (reading) | `docker ps -a --filter label=sablier.enable=true` once, for every group |
| `apply` | `docker compose config --format json` to find the group's services, then `docker compose up --no-start --no-deps <services>` in the project directory |
| `upgrade` | none (see below) |
| `prune --manager sablier` | `docker stop` then `docker rm` of the group's containers, by name |

It never starts a container: Sablier does that when a request arrives. `--no-deps` leaves the
services a group depends on alone. With `--dry-run`, `apply` reads the compose config and prints
`would create <services> (stopped) in <dir>`. It never asks questions and never uses `sudo`.

A group counts as installed when at least one of its containers exists, running or stopped. The
version in `status` is the number of containers, such as `1 container`.

## Limitations

- **No version pins.** A request such as `"sablier:college" = "2"` is skipped with mise's warning.
- **`upgrade` changes nothing.** `docker compose up --no-start` recreates a container whose config
  changed, and that stops it if Sablier has it running. After editing a group's compose file,
  run `docker compose up --no-start` (under `fnox exec --` if the stack has a `fnox.toml`) in the
  stack yourself, when the group is idle.
- **One container is enough.** A group with two services counts as installed when either exists.
- **Prune stops a running container.** It removes what you asked it to remove, as
  `docker compose rm -s -f` would. It runs only on groups mise created and no config declares.
- Run `apply` from the stack's directory. From anywhere else it finds another project or none.

## Platforms and tested versions

Linux (`os = ["linux"]`), tested with mise 2026.12.6 and Docker Compose 5.8.0. CI runs the
suite on Ubuntu for every push, and against the published tag for every release.

## External programs it runs

`docker` (`ps`, `stop`, `rm`, `compose config`, `compose up --no-start --no-deps`) and
`fnox exec`, as listed above.

## Development

```sh
mise install        # stylua, selene
mise run test       # isolated mise against a fake docker and fnox; needs jq
mise run check      # lua-language-server, selene, stylua, then the tests; needs hk 2.2+ on PATH
SABLIER_PLUGIN_URL='https://github.com/Ribelio/mise-sablier#v0.1.0' test/run.sh   # a release, not the tree
```

The tests never touch your real docker. See `AGENTS.md`.

## License

MIT
