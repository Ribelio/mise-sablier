-- Runs docker. A container belongs to Sablier group <g> when it carries both labels
-- sablier.enable=true and sablier.group=<g> (https://sablierapp.dev). Names travel through
-- the environment, never spliced into the command line.
local cmd = require("cmd")
local file = require("file")
local json = require("json")

local M = {}

---@param label string What to show in the error
---@param command string Shell code; names go through env
---@param opts CmdExecOpts
---@return string
local function run(label, command, opts)
    local ok, out = pcall(cmd.exec, command, opts)
    if not ok then
        error("`" .. label .. "` failed: " .. tostring(out), 0)
    end
    return out
end

---`docker compose` for the project in dir. Compose interpolates the whole file for every
---subcommand, so a stack whose secrets live in its fnox.toml needs them even to read its config.
---@param dir string
---@return string
local function compose(dir)
    if file.exists(file.join_path(dir, "fnox.toml")) then
        return "fnox exec -- docker compose"
    end
    return "docker compose"
end

---Read the compose project in dir: its name, its Sablier groups and each service's config hash.
---Two read-only compose calls.
---@param dir string
---@return SablierProject
function M.project(dir)
    local c = compose(dir)
    local config = json.decode(run(c .. " config", c .. " config --format json", { cwd = dir, timeout = 60 }))
    local groups = {}
    for service, def in pairs(config.services or {}) do
        -- compose config normalises labels to a map, whichever form the file uses.
        local labels = def.labels or {}
        local group = labels["sablier.group"]
        if labels["sablier.enable"] == "true" and group then
            groups[group] = groups[group] or {}
            table.insert(groups[group], service)
        end
    end
    for _, services in pairs(groups) do
        table.sort(services)
    end
    -- One "<service> <hash>" line per service: the hash compose stores in the
    -- com.docker.compose.config-hash label of a container it creates now.
    local hashes = {}
    local out = run(c .. " config --hash", c .. " config --hash '*'", { cwd = dir, timeout = 60 })
    for service, hash in out:gmatch("(%S+) (%S+)") do
        hashes[service] = hash
    end
    return { dir = dir, name = config.name, groups = groups, hashes = hashes }
end

---Every container of a compose project, running or not, leaving out `compose run` one-offs.
---@param project string The compose project name
---@return SablierContainer[]
function M.containers(project)
    local out = run(
        "docker ps -a (project " .. project .. ")",
        'docker ps -a --filter "label=com.docker.compose.project=$SABLIER_PROJECT"'
            .. " --filter label=com.docker.compose.oneoff=False"
            .. [[ --format '{{.Names}}|{{.State}}|{{.Label "com.docker.compose.service"}}|]]
            .. [[{{.Label "com.docker.compose.config-hash"}}']],
        { env = { SABLIER_PROJECT = project }, timeout = 30 }
    )
    local containers = {}
    for name, state, service, hash in out:gmatch("([^|\n]*)|([^|\n]*)|([^|\n]*)|([^|\n]*)") do
        table.insert(containers, { name = name, state = state, service = service, hash = hash })
    end
    return containers
end

---Count the containers of every group, in any project, running or not. Read-only, one call.
---@return table<string, integer>
function M.group_counts()
    local out = run(
        "docker ps -a",
        [[docker ps -a --filter label=sablier.enable=true --format '{{.Label "sablier.group"}}']],
        { timeout = 30 }
    )
    local counts = {}
    for group in out:gmatch("[^\n]+") do
        counts[group] = (counts[group] or 0) + 1
    end
    return counts
end

---@param group string
---@return {name: string, state: string}[] containers Every container of the group, in any project
function M.group_containers(group)
    local out = run(
        "docker ps -a (group " .. group .. ")",
        'docker ps -a --filter label=sablier.enable=true --filter "label=sablier.group=$SABLIER_GROUP"'
            .. " --format '{{.Names}}|{{.State}}'",
        { env = { SABLIER_GROUP = group }, timeout = 30 }
    )
    local containers = {}
    for name, state in out:gmatch("([^|\n]*)|([^|\n]*)") do
        table.insert(containers, { name = name, state = state })
    end
    return containers
end

---A container's state now, read right before acting on it.
---@param name string
---@return string
function M.state(name)
    local out = run(
        "docker inspect " .. name,
        [[docker inspect --format '{{.State.Status}}' "$SABLIER_NAME"]],
        { env = { SABLIER_NAME = name }, timeout = 30 }
    )
    return (out:gsub("%s+$", ""))
end

---Remove stopped containers. Without -f, docker refuses a running one, so a container that
---Sablier started a moment ago fails this call instead of being stopped.
---@param names string[]
function M.remove(names)
    local list = table.concat(names, " ")
    -- $SABLIER_NAMES is split into words on purpose: container names have no spaces.
    run("docker rm " .. list, "docker rm $SABLIER_NAMES", { env = { SABLIER_NAMES = list }, timeout = 120 })
end

---Create the services' containers without starting them, recreating any whose config changed.
-----no-deps leaves their dependencies alone: an always-on dependency whose config changed would
---otherwise be recreated, which stops it.
---@param dir string
---@param services string[]
function M.create(dir, services)
    local c = compose(dir) .. " up --no-start --no-deps"
    local list = table.concat(services, " ")
    -- $SABLIER_SERVICES is split into words on purpose: compose service names have no spaces.
    run(c .. " " .. list, c .. " $SABLIER_SERVICES", { cwd = dir, env = { SABLIER_SERVICES = list }, timeout = 300 })
end

return M
