#!/usr/bin/lua

local ubus   = require("ubus")
local uloop  = require("uloop")

uloop.init()
conn = ubus.connect()
local wans = {}
local is_wan = {}
local current_wan = ""
local interval = 5000

local function log(msg) 
    os.execute("logger -t wan-manager '" .. msg .. "'") 
end

local hosts = {}
local no_hosts_logged = false

local function reachable(dev)
    if not dev then return false end
    for _, h in ipairs(hosts) do
        if os.execute("ping -I " .. dev .. " -c1 -W2 " .. h .. " >/dev/null 2>&1") == 0 then
            return true
        end
    end
    return false
end

local last_state = {}

local FAIL_LIMIT, OK_LIMIT = 3, 3
local count = {}

local function check(name, w)
    local ok = (w.up and reachable(w.dev)) and true or false
    if last_state[name] == nil then last_state[name] = ok end

    local x = require("uci").cursor()
    FAIL_LIMIT = tonumber(x:get("wan-manager", "general", "max_failed")) or 3

    if ok ~= last_state[name] then
        count[name] = (count[name] or 0) + 1
        if count[name] >= (ok and OK_LIMIT or FAIL_LIMIT) then
            last_state[name] = ok
            count[name] = 0
            log(name .. " (" .. tostring(w.dev) .. ") is now " .. (ok and "online" or "offline"))
        end
    else
        count[name] = 0
    end
    return last_state[name]
end

local function load_wan_names()
    is_wan = {}
    local x = require("uci").cursor()
    x:foreach("firewall", "zone", function(z)
        if z.name == "wan" then
            local nets = z.network
            if type(nets) == "string" then
                for n in nets:gmatch("%S+") do is_wan[n] = true end
            elseif type(nets) == "table" then
                for _, n in ipairs(nets) do is_wan[n] = true end
            end
        end
    end)
end

function rescan() 
    wans = {}
    load_wan_names()
    local d = conn:call("network.interface", "dump", {})
    for _, iface in ipairs(d.interface) do
        if is_wan[iface.interface] then
            wans[iface.interface] = { up = iface.up, dev = iface.l3_device, metric = iface.metric }
        end
    end
end

local function switch_to(target, prio)
    log("switching " .. (current_wan ~= "" and current_wan or "none") .. " -> " .. target)
    local x = require("uci").cursor()


    local m = 100
    local done = {}
    for _, name in ipairs(prio) do
        if wans[name] then
            m = m + 1
            x:set("network", name, "metric", tostring(m))
            done[name] = true
        end
    end
    for name in pairs(wans) do
        if not done[name] then
            m = m + 1
            x:set("network", name, "metric", tostring(m))
        end
    end
    x:set("network", target,  "metric", "1")
    current_wan = target

    x:commit("network")
    conn:call("network", "reload", {})
end

function update()
    rescan()
    local x = require("uci").cursor()
    local prio = x:get("wan-manager", "general", "priority") or {}
    interval = (tonumber(x:get("wan-manager", "general", "interval")) or 5) * 1000
    
    hosts = x:get("wan-manager", "general", "ping_host") or {}
    if type(hosts) == "string" then hosts = { hosts } end
    if #hosts == 0 then
        if not no_hosts_logged then
            log("no ping_host configured, connectivity checks disabled")
            no_hosts_logged = true
        end
        return
    end
    no_hosts_logged = false

    for name, w in pairs(wans) do
        if w.metric == 1 and current_wan == "" then
            current_wan = name
            break
        end
    end

    local state = {}
    for name, w in pairs(wans) do
        state[name] = check(name, w)
    end

    for _, name in ipairs(prio) do
        if state[name] then
            if current_wan == name then
                return
            end

            switch_to(name, prio)
            return
        end
    end

    for name in pairs(wans) do
        if state[name] then
            if current_wan == name then
                return
            end

            switch_to(name, prio)
            return
        end
    end
end

local timer
timer = uloop.timer(function()
    update()
    timer:set(interval)
end, interval)

uloop.run()