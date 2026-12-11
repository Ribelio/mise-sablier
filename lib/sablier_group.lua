-- Compares what a compose project expects of a Sablier group with the containers that exist.
-- Pure: the docker calls live in sablier_docker.lua.

---@class SablierContainer
---@field name string
---@field state string docker's state: created, running, exited, paused, restarting, removing, dead
---@field service string The compose service it was created for
---@field hash string Its com.docker.compose.config-hash label: the service config it was created from

---@class SablierProject
---@field dir string
---@field name string The compose project name
---@field groups table<string, string[]> Group -> its services (sablier.enable=true, sablier.group=<group>), sorted
---@field hashes table<string, string> Service -> the config hash compose would create it with now

---@class SablierGroup
---@field services string[] The services the compose file puts in the group
---@field missing string[] Those that have no container
---@field stale SablierContainer[] Containers created from an older config of their service

local M = {}

---@param project SablierProject
---@param containers SablierContainer[] The project's containers
---@param group string
---@return SablierGroup
function M.compare(project, containers, group)
    -- By service, not by the container's sablier.group label: a container created before the
    -- service changed group still belongs to the service (and is stale, since labels are config).
    local by_service = {}
    for _, c in ipairs(containers) do
        by_service[c.service] = by_service[c.service] or {}
        table.insert(by_service[c.service], c)
    end
    local result = { services = project.groups[group] or {}, missing = {}, stale = {} }
    for _, service in ipairs(result.services) do
        local found = by_service[service]
        if not found then
            table.insert(result.missing, service)
        else
            for _, c in ipairs(found) do
                if c.hash ~= project.hashes[service] then
                    table.insert(result.stale, c)
                end
            end
        end
    end
    return result
end

---Status text: "1/2 containers", "2/2 containers, 1 stale". mise treats it as an opaque version.
---@param g SablierGroup
---@return string
function M.describe(g)
    local text = (#g.services - #g.missing) .. "/" .. #g.services .. " containers"
    if #g.stale > 0 then
        text = text .. ", " .. #g.stale .. " stale"
    end
    return text
end

return M
