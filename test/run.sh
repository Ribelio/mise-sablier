#!/usr/bin/env bash
# Runs the plugin through an isolated mise against a fake docker and fnox (test/fake-*).
# Needs mise, bash and jq. Never touches the real docker: the fakes are first on PATH,
# DOCKER_HOST points at a socket that does not exist, HOME is a temp dir, and each case
# checks that nothing appeared in it.
set -u

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
command -v mise >/dev/null || { echo "mise not found" >&2; exit 2; }
command -v jq >/dev/null || { echo "jq not found" >&2; exit 2; }

# ---- helpers (run inside a case's subshell) --------------------------------

die() {
  echo "    FAIL: $*" >&2
  exit 1
}
has() { case $1 in *"$2"*) ;; *) die "expected '$2' in:"$'\n'"$1" ;; esac; }
lacks() { case $1 in *"$2"*) die "did not expect '$2' in:"$'\n'"$1" ;; *) ;; esac; }
eq() { [ "$1" = "$2" ] || die "expected '$2', got '$1'${3:+ ($3)}"; }

calls() { cat "$DOCKER_FAKE_LOG" 2>/dev/null || true; }
# Every call that is not a read: `docker ps` and `docker compose config`.
mutating_calls() { calls | grep -v -e '| docker ps ' -e '| \(fnox \)\?docker compose config ' || true; }
# name, state and group of every container, sorted.
containers() { jq -r '.containers[] | "\(.name) \(.state) \(.labels["sablier.group"] // "-")"' "$DOCKER_FAKE_STATE" | sort; }
# add_container NAME GROUP STATE: a container that exists already (GROUP - for none).
add_container() {
  jq --arg n "$1" --arg g "$2" --arg s "$3" \
    '.containers += [{name: $n, state: $s, labels: (if $g == "-" then {} else {"sablier.enable": "true", "sablier.group": $g} end)}]' \
    "$DOCKER_FAKE_STATE" >"$DOCKER_FAKE_STATE.new" && mv "$DOCKER_FAKE_STATE.new" "$DOCKER_FAKE_STATE"
}
set_state() { jq --arg n "$1" --arg s "$2" '.containers |= map(if .name == $n then .state = $s else . end)' "$DOCKER_FAKE_STATE" >"$DOCKER_FAKE_STATE.new" && mv "$DOCKER_FAKE_STATE.new" "$DOCKER_FAKE_STATE"; }

# config GROUP... : write mise.toml declaring each group as "latest".
config() {
  {
    echo "[bootstrap.packages]"
    for g in "$@"; do echo "\"sablier:$g\" = \"latest\""; done
  } >"$PROJECT/mise.toml"
}

# A stack named "study": anki and quiz in group college, notes in group household, web always on.
stack() {
  cat >"$PROJECT/compose.yml" <<'JSON'
{
  "name": "study",
  "services": {
    "anki": {"labels": {"sablier.enable": "true", "sablier.group": "college"}},
    "quiz": {"labels": {"sablier.enable": "true", "sablier.group": "college"}},
    "notes": {"labels": {"sablier.enable": "true", "sablier.group": "household"}},
    "web": {"labels": {"traefik.enable": "true"}}
  }
}
JSON
}

# Isolated mise + fake docker for one case, as in mise's "Test in an isolated mise".
setup() {
  c=$tmp/$1
  mkdir -p "$c"/{config,system,data,cache,state,project/configs,fakebin,home}
  for v in $(env | sed -n 's/^\(MISE_[A-Za-z0-9_]*\)=.*/\1/p'); do unset "$v"; done
  export HOME="$c/home" PROJECT="$c/project"
  export MISE_CONFIG_DIR="$c/config" MISE_SYSTEM_CONFIG_DIR="$c/system" MISE_GLOBAL_CONFIG_FILE="$c/global.toml"
  export MISE_DATA_DIR="$c/data" MISE_CACHE_DIR="$c/cache" MISE_STATE_DIR="$c/state"
  export MISE_ENV_CACHE=0 MISE_YES=1
  cp "$root/test/fake-docker" "$c/fakebin/docker"
  cp "$root/test/fake-fnox" "$c/fakebin/fnox"
  export PATH="$c/fakebin:$PATH"
  # If a real docker were reached anyway, it would find no daemon.
  export DOCKER_HOST="unix://$c/no-docker.sock"
  export DOCKER_FAKE_STATE="$c/docker-state.json" DOCKER_FAKE_LOG="$c/docker-calls.log"
  unset DOCKER_FAKE_FAIL_UP DOCKER_CONTEXT
  echo '{"containers": []}' >"$DOCKER_FAKE_STATE"
  eq "$(command -v docker)" "$c/fakebin/docker" "the fake docker must shadow the real one"
  eq "$(command -v fnox)" "$c/fakebin/fnox" "the fake fnox must shadow the real one"
  cd "$PROJECT" || die "no project dir"
  # SABLIER_PLUGIN_URL tests a published revision (mise's "Test the published revision"):
  # a link would also carry uncommitted and ignored files that a release does not contain.
  if [ -n "${SABLIER_PLUGIN_URL:-}" ]; then
    mise plugins install package:sablier "$SABLIER_PLUGIN_URL" >/dev/null 2>&1 || die "mise plugins install $SABLIER_PLUGIN_URL failed"
  else
    mise plugins link sablier "$root" >/dev/null 2>&1 || die "mise plugins link failed"
  fi
}

# Run mise, capturing stdout+stderr in $out and the exit status in $rc.
m() {
  out=$(mise "$@" 2>&1)
  rc=$?
}

# Nothing leaked into HOME (a real docker would write ~/.docker).
finish() {
  [ -z "$(ls -A "$HOME")" ] || die "files appeared in HOME: $(ls -A "$HOME")"
}

# ---- cases -------------------------------------------------------------------

case_empty_config() {
  : >"$PROJECT/mise.toml"
  m bootstrap packages status
  eq "$rc" 0
  m bootstrap packages apply
  eq "$rc" 0
  eq "$(mutating_calls)" ""
  finish
}

case_installed_group_is_left_alone() {
  stack
  add_container study-anki-1 college exited
  config college
  m bootstrap packages status
  eq "$rc" 0
  has "$out" "1 container"
  has "$out" "installed"
  m bootstrap packages apply
  eq "$rc" 0
  eq "$(mutating_calls)" ""
  eq "$(containers)" "study-anki-1 exited college" "never started"
  finish
}

case_missing_group_is_created_stopped() {
  stack
  config college
  m bootstrap packages status
  eq "$rc" 0
  has "$out" "missing"
  m bootstrap packages apply
  eq "$rc" 0
  has "$out" "create anki quiz (stopped) in $PROJECT"
  eq "$(mutating_calls)" "$PROJECT| docker compose up --no-start --no-deps anki quiz"
  eq "$(containers)" $'study-anki-1 created college\nstudy-quiz-1 created college' "only the group, none started"
  m bootstrap packages status
  has "$out" "2 containers"
  lacks "$out" "missing"
  finish
}

# Naming one package on the command line touches only that group.
case_subset_on_the_command_line() {
  stack
  config college household
  m bootstrap packages apply sablier:college
  eq "$rc" 0
  eq "$(mutating_calls)" "$PROJECT| docker compose up --no-start --no-deps anki quiz"
  eq "$(containers)" $'study-anki-1 created college\nstudy-quiz-1 created college' "household left alone"
  finish
}

case_project_is_found_from_a_subdirectory() {
  stack
  config college
  cd "$PROJECT/configs" || die "no configs dir"
  m bootstrap packages apply
  eq "$rc" 0
  eq "$(mutating_calls)" "$PROJECT| docker compose up --no-start --no-deps anki quiz"
  finish
}

case_stack_secrets_come_from_fnox() {
  stack
  : >"$PROJECT/fnox.toml"
  config college
  m bootstrap packages apply
  eq "$rc" 0
  has "$(calls)" "$PROJECT| fnox docker compose config --format json"
  eq "$(mutating_calls)" "$PROJECT| fnox docker compose up --no-start --no-deps anki quiz"
  finish
}

case_dry_run_changes_nothing() {
  stack
  config college household
  before=$(cat "$DOCKER_FAKE_STATE")
  m bootstrap packages apply --dry-run
  eq "$rc" 0
  has "$out" "would create anki quiz (stopped) in $PROJECT"
  has "$out" "would create notes (stopped) in $PROJECT"
  eq "$(mutating_calls)" ""
  eq "$(cat "$DOCKER_FAKE_STATE")" "$before"
  finish
}

case_status_changes_nothing() {
  stack
  add_container study-anki-1 college running
  config college household
  before=$(cat "$DOCKER_FAKE_STATE")
  m bootstrap packages status
  eq "$rc" 0
  eq "$(mutating_calls)" ""
  eq "$(calls | grep -c .)" 1 "one docker ps for the whole batch"
  eq "$(cat "$DOCKER_FAKE_STATE")" "$before"
  finish
}

case_no_compose_project_is_a_loud_error() {
  config college
  m bootstrap packages apply
  [ "$rc" != 0 ] || die "apply without a compose file should fail"
  has "$out" "no compose file in $PROJECT or above it"
  has "$out" "run mise in the stack directory"
  eq "$(mutating_calls)" ""
  finish
}

case_group_not_in_project_is_a_loud_error() {
  stack
  config media
  m bootstrap packages apply
  [ "$rc" != 0 ] || die "apply of a group the project does not define should fail"
  has "$out" "the compose project in $PROJECT has no service labelled sablier.enable=true and sablier.group=media"
  has "$out" 'declare "sablier:media" in the mise.toml of the stack that defines it'
  eq "$(mutating_calls)" ""
  finish
}

case_failing_create_is_reported() {
  stack
  config college
  DOCKER_FAKE_FAIL_UP=1 m bootstrap packages apply
  [ "$rc" != 0 ] || die "apply should fail when compose up fails"
  has "$out" "simulated failure"
  has "$out" "docker compose up --no-start --no-deps anki quiz"
  eq "$(containers)" ""
  finish
}

case_upgrade_changes_nothing() {
  stack
  add_container study-anki-1 college running
  config college
  m bootstrap packages upgrade
  eq "$rc" 0
  has "$out" "nothing to upgrade"
  eq "$(mutating_calls)" ""
  eq "$(containers)" "study-anki-1 running college"
  finish
}

case_pinned_version_is_skipped() {
  stack
  printf '[bootstrap.packages]\n"sablier:college" = "2"\n' >"$PROJECT/mise.toml"
  m bootstrap packages apply
  eq "$rc" 0
  has "$out" "pin"
  eq "$(mutating_calls)" ""
  finish
}

case_prune_removes_only_that_group() {
  stack
  add_container hand-made-1 media exited # created by hand, before mise
  add_container web-1 - running          # not a Sablier container at all
  config college household media
  m bootstrap packages apply
  eq "$rc" 0
  set_state study-anki-1 running # Sablier woke it
  # Drop college and media; prune is the only thing that may remove containers.
  config household
  m bootstrap packages prune --manager sablier --dry-run
  eq "$rc" 0
  lacks "$(calls)" "docker rm"
  : >"$DOCKER_FAKE_LOG"
  m bootstrap packages prune --manager sablier
  eq "$rc" 0
  # By container name, so wherever prune runs: the stack's compose file is not needed.
  eq "$(mutating_calls | sed 's/^[^|]*| //')" $'docker stop study-anki-1 study-quiz-1\ndocker rm study-anki-1 study-quiz-1'
  eq "$(containers)" $'hand-made-1 exited media\nstudy-notes-1 created household\nweb-1 running -'
  finish
}

case_docker_missing_reports_unavailable() {
  mkdir -p "$c/minbin"
  for b in mise sh env bash; do ln -s "$(command -v "$b")" "$c/minbin/$b"; done
  config college
  PATH="$c/minbin" command -v docker >/dev/null && die "docker is still on the minimal PATH"
  out=$(PATH="$c/minbin" mise bootstrap packages status 2>&1)
  eq "$?" 0
  has "$out" "required binary 'docker' not found"
  PATH="$c/minbin" mise bootstrap packages apply >/dev/null 2>&1
  eq "$(calls)" "" "no docker call without docker"
  finish
}

# ---- runner ------------------------------------------------------------------

cases=$(declare -F | sed -n 's/^declare -f \(case_.*\)$/\1/p')
[ $# -gt 0 ] && cases=$(printf 'case_%s\n' "$@")
failed=0 passed=0
for name in $cases; do
  printf '%s\n' "${name#case_}"
  if (
    setup "${name#case_}"
    "$name"
  ); then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    echo "  ^ ${name#case_} failed" >&2
  fi
done
echo "$passed passed, $failed failed"
[ "$failed" = 0 ]
