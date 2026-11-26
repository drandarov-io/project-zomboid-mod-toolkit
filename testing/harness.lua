-- Minimal spec runner for Project Zomboid mod tests, started by run_tests.ps1:
--   luajit harness.lua <mod root> <spec file relative to the root>...
--
-- Spec files run with these globals:
--   describe(name, fn), it(name, fn), before_each(fn)
--   expect.eq / near / truthy / falsy / fails
--   harness.root, harness.sandbox(globals), harness.load(env, relPath), harness.events()
--
-- Mod files are loaded into a sandbox: a fresh global table per test that falls
-- back to the real globals, so state a test or the mod creates never leaks into
-- the next test. Chunk names are relative to the mod root, so errors read like
-- "42/media/lua/client/Foo.lua:12: ...".

local root = assert(arg[1], "usage: luajit harness.lua <mod root> <spec file>...")
package.path = root .. "/tests/?.lua;" .. package.path

local function loadChunk(relPath)
    local file = assert(io.open(root .. "/" .. relPath, "rb"))
    local src = file:read("*a")
    file:close()
    return assert(loadstring(src, "@" .. relPath))
end

---------------------------------------------------------------------------
-- Assertions
---------------------------------------------------------------------------

local function show(v)
    if type(v) == "string" then return string.format("%q", v) end
    if type(v) ~= "table" then return tostring(v) end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local parts = {}
    for i, k in ipairs(keys) do
        parts[i] = (k == i and "" or tostring(k) .. "=") .. show(v[k])
    end
    return "{" .. table.concat(parts, ", ") .. "}"
end

local function same(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" or getmetatable(a) or getmetatable(b) then return false end
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

-- Raised as a table so the runner prints the spec line without a traceback.
local function fail(msg, note)
    local info = debug.getinfo(3, "Sl")
    error({ assertion = info.short_src .. ":" .. info.currentline .. ": " .. (note and note .. ": " or "") .. msg })
end

expect = {
    -- Plain tables are compared by content.
    eq = function(actual, expected, note)
        if not same(actual, expected) then fail("expected " .. show(expected) .. ", got " .. show(actual), note) end
    end,
    near = function(actual, expected, tolerance, note)
        tolerance = tolerance or 1e-9
        if type(actual) ~= "number" or math.abs(actual - expected) > tolerance then
            fail("expected " .. show(expected) .. " +/- " .. tolerance .. ", got " .. show(actual), note)
        end
    end,
    truthy = function(v, note) if not v then fail("expected a truthy value, got " .. show(v), note) end end,
    falsy = function(v, note) if v then fail("expected a falsy value, got " .. show(v), note) end end,
    fails = function(fn, pattern, note)
        local ok, err = pcall(fn)
        if ok then fail("expected an error", note) end
        if pattern and not tostring(err):find(pattern) then
            fail("error " .. show(tostring(err)) .. " does not match " .. show(pattern), note)
        end
    end,
}

---------------------------------------------------------------------------
-- Sandbox helpers
---------------------------------------------------------------------------

harness = { root = root }

function harness.sandbox(globals)
    return setmetatable(globals or {}, { __index = _G })
end

function harness.load(env, relPath, ...)
    return setfenv(loadChunk(relPath), env)(...)
end

-- A stand-in for the game's Events table. Any Events.X.Add/Remove works;
-- fire("X", ...) calls the handlers added so far and handlers.X lists them.
function harness.events()
    local handlers = {}
    local events = setmetatable({}, {
        __index = function(self, name)
            local list = {}
            handlers[name] = list
            local event = {
                Add = function(fn) list[#list + 1] = fn end,
                Remove = function(fn)
                    for i = #list, 1, -1 do if list[i] == fn then table.remove(list, i) end end
                end,
            }
            rawset(self, name, event)
            return event
        end,
    })
    local function fire(name, ...)
        for _, fn in ipairs(handlers[name] or {}) do fn(...) end
    end
    return events, fire, handlers
end

---------------------------------------------------------------------------
-- Collection and run
---------------------------------------------------------------------------

local tests, path, hooks = {}, {}, {}

function describe(name, fn)
    path[#path + 1] = name
    local outer = hooks
    hooks = { unpack(outer) }
    fn()
    hooks = outer
    path[#path] = nil
end

function before_each(fn) hooks[#hooks + 1] = fn end

function it(name, fn)
    tests[#tests + 1] = { file = harness.file, path = { unpack(path) }, name = name, fn = fn, hooks = { unpack(hooks) } }
end

for i = 2, #arg do
    harness.file, hooks = arg[i]:gsub("\\", "/"), {}
    loadChunk(harness.file)()
end

-- Runtime errors keep the traceback frames from the mod and its tests.
local function onError(err)
    if type(err) == "table" and err.assertion then return err.assertion end
    local frames = {}
    for line in debug.traceback("", 2):gmatch("[^\n]+") do
        if line:find("^%s+[%w_./-]+%.lua:%d+:") and not line:find("harness%.lua") then
            frames[#frames + 1] = "  " .. line:gsub("^%s+", "")
        end
    end
    return tostring(err) .. (#frames > 0 and "\n" .. table.concat(frames, "\n") or "")
end

local passed, failed, file, shown = 0, 0, nil, {}
for _, t in ipairs(tests) do
    if t.file ~= file then
        file, shown = t.file, {}
        print(file)
    end
    for depth, name in ipairs(t.path) do
        if shown[depth] ~= name then
            for d = depth, #shown do shown[d] = nil end
            shown[depth] = name
            print(string.rep("  ", depth) .. name)
        end
    end
    local ok, err = xpcall(function()
        for _, hook in ipairs(t.hooks) do hook() end
        t.fn()
    end, onError)
    local indent = string.rep("  ", #t.path + 1)
    if ok then
        passed = passed + 1
        print(indent .. "ok    " .. t.name)
    else
        failed = failed + 1
        print(indent .. "FAIL  " .. t.name .. "\n" .. indent .. "      " .. err:gsub("\n", "\n" .. indent .. "      "))
    end
end

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and #tests > 0 and 0 or 1)
