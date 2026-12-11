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

---Count the containers of every group, running or not. Read-only, one call for the whole batch.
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
---@return string[] names Every container of the group, running or not
function M.group_containers(group)
    local out = run(
        "docker ps -a (group " .. group .. ")",
        'docker ps -a --filter label=sablier.enable=true --filter "label=sablier.group=$SABLIER_GROUP" --format "{{.Names}}"',
        { env = { SABLIER_GROUP = group }, timeout = 30 }
    )
    local names = {}
    for name in out:gmatch("[^\n]+") do
        names[#names + 1] = name
    end
    return names
end

---Stop then remove containers, as `docker compose rm -s -f` does, but by name: at prune time the
---declaration, and maybe the stack, is gone, so there may be no compose file to load.
---@param names string[]
function M.remove(names)
    local list = table.concat(names, " ")
    -- $SABLIER_NAMES is split into words on purpose: container names have no spaces.
    run("docker stop/rm " .. list, "docker stop $SABLIER_NAMES && docker rm $SABLIER_NAMES", {
        env = { SABLIER_NAMES = list },
        timeout = 120,
    })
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

---@param dir string The compose project directory
---@param group string
---@return string[] services The project's services in the group, sorted
function M.group_services(dir, group)
    local c = compose(dir) .. " config --format json"
    local config = json.decode(run(c, c, { cwd = dir, timeout = 60 }))
    local services = {}
    for name, service in pairs(config.services or {}) do
        -- compose config normalises labels to a map, whichever form the file uses.
        local labels = service.labels or {}
        if labels["sablier.enable"] == "true" and labels["sablier.group"] == group then
            services[#services + 1] = name
        end
    end
    table.sort(services)
    return services
end

---Create the services' containers without starting them. --no-deps leaves their dependencies
---alone: an always-on dependency whose config changed would otherwise be recreated, which stops it.
---@param dir string
---@param services string[]
function M.create(dir, services)
    local c = compose(dir) .. " up --no-start --no-deps"
    local list = table.concat(services, " ")
    -- $SABLIER_SERVICES is split into words on purpose: compose service names have no spaces.
    run(c .. " " .. list, c .. " $SABLIER_SERVICES", { cwd = dir, env = { SABLIER_SERVICES = list }, timeout = 300 })
end

return M
