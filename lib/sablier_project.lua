-- Finds the compose project that defines a group. Package hooks are told nothing about the
-- config that declared a package (ctx holds only `packages`, each with `name` and `version`),
-- and a package entry takes no options of its own. What links a declaration to its stack is the
-- directory: a stack's mise.toml is active only when mise runs in that directory or below it,
-- and hooks run in mise's working directory. So the project is the nearest directory, from
-- there up, holding a compose file: the same search `docker compose` does without `-f`.
local cmd = require("cmd")
local file = require("file")

local M = {}

-- The names `docker compose` looks for, in its order.
local COMPOSE_FILES = { "compose.yaml", "compose.yml", "docker-compose.yaml", "docker-compose.yml" }

---mise's working directory, which is also every hook's.
---@return string
function M.cwd()
    return (cmd.exec("pwd"):gsub("%s+$", ""))
end

---@param start string An absolute directory
---@return string? dir The nearest directory at or above start with a compose file
function M.find_dir(start)
    local dir = start
    while true do
        for _, name in ipairs(COMPOSE_FILES) do
            if file.exists(file.join_path(dir, name)) then
                return dir
            end
        end
        if dir == "/" then
            return nil
        end
        dir = dir:match("^(.*)/[^/]*$")
        if dir == "" then
            dir = "/"
        end
    end
end

return M
