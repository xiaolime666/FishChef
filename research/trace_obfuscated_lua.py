from __future__ import annotations

import argparse
import os
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / ".deps"))

from lupa import LuaError, LuaRuntime  # type: ignore  # noqa: E402


BOOTSTRAP = r'''
local raw_print = print
local callbacks = {}
local proxy_mt = {}

local function safe_string(value)
    local kind = type(value)
    if kind == "table" and getmetatable(value) == proxy_mt then
        return "<proxy:" .. rawget(value, "__path") .. ">"
    end
    if kind == "function" then
        return "<function>"
    end
    local ok, result = pcall(tostring, value)
    if ok then
        return result
    end
    return "<" .. kind .. ">"
end

local function emit(event, ...)
    local values = {}
    for index = 1, select("#", ...) do
        values[index] = safe_string(select(index, ...))
    end
    __py_log(event, table.concat(values, " | "))
end

local function new_proxy(path)
    return setmetatable({ __path = path }, proxy_mt)
end

function proxy_mt:__index(key)
    local path = rawget(self, "__path") .. "." .. safe_string(key)
    emit("index", path)

    if key == "Name" then
        return path:match("([^.]+)$") or path
    end
    if key == "ClassName" then
        return "Folder"
    end
    if key == "Parent" then
        return new_proxy(path)
    end
    if key == "Position" or key == "CFrame" or key == "Size" then
        return new_proxy(path)
    end
    if key == "Value" then
        return 0
    end
    if key == "Enabled" or key == "Visible" then
        return true
    end

    return new_proxy(path)
end

function proxy_mt:__newindex(key, value)
    emit("set", rawget(self, "__path") .. "." .. safe_string(key), value)
    rawset(self, key, value)
end

function proxy_mt:__call(...)
    local path = rawget(self, "__path")
    emit("call", path, ...)

    if path:match("%.HttpGet$") then
        return "return __external_loader()"
    end
    if path:match("%.GetService$") then
        local service = select(2, ...)
        return new_proxy("game." .. safe_string(service))
    end
    if path:match("%.WaitForChild$") or path:match("%.FindFirstChild$") then
        local child = select(2, ...)
        local parent = path:gsub("%.[^.]+$", "")
        return new_proxy(parent .. "." .. safe_string(child))
    end
    if path:match("%.GetChildren$") or path:match("%.GetDescendants$") then
        return {}
    end
    if path:match("%.IsA$") then
        return false
    end
    if path:match("%.Connect$") then
        local callback = select(2, ...)
        if type(callback) == "function" then
            callbacks[#callbacks + 1] = {
                path = path,
                callback = callback,
                kind = "event",
            }
        end
        return new_proxy(path .. ".Connection")
    end
    if path:match("CreateToggle$") or path:match("CreateButton$")
        or path:match("CreateDropdown$") or path:match("CreateInput$") then
        for index = 1, select("#", ...) do
            local value = select(index, ...)
            if type(value) == "function" then
                callbacks[#callbacks + 1] = {
                    path = path,
                    callback = value,
                    kind = path:match("([^.]+)$"),
                }
            end
        end
    end
    if path:match("%.InvokeServer$") then
        return true
    end
    return new_proxy(path .. "()")
end

function proxy_mt:__tostring()
    return "<proxy:" .. rawget(self, "__path") .. ">"
end

function proxy_mt:__len()
    return 0
end

function proxy_mt:__eq()
    return false
end

function proxy_mt:__lt()
    return false
end

function proxy_mt:__le()
    return false
end

function proxy_mt:__add(other)
    emit("arith", "add", self, other)
    return 0
end

function proxy_mt:__sub(other)
    emit("arith", "sub", self, other)
    return 0
end

function proxy_mt:__mul(other)
    emit("arith", "mul", self, other)
    return 0
end

function proxy_mt:__div(other)
    emit("arith", "div", self, other)
    return 0
end

function proxy_mt:__unm()
    return 0
end

function __external_loader()
    emit("external_loader", "called")
    return new_proxy("ExternalLibrary")
end

local real_pairs = pairs
local real_ipairs = ipairs
function pairs(value)
    if type(value) == "table" and getmetatable(value) == proxy_mt then
        return next, {}, nil
    end
    return real_pairs(value)
end

function ipairs(value)
    if type(value) == "table" and getmetatable(value) == proxy_mt then
        return function() return nil end, value, 0
    end
    return real_ipairs(value)
end

function typeof(value)
    if type(value) == "table" and getmetatable(value) == proxy_mt then
        return "Instance"
    end
    return type(value)
end

function newproxy()
    return {}
end

game = new_proxy("game")
workspace = new_proxy("workspace")
Instance = new_proxy("Instance")
Enum = new_proxy("Enum")
UDim2 = new_proxy("UDim2")
UDim = new_proxy("UDim")
Vector2 = new_proxy("Vector2")
Vector3 = new_proxy("Vector3")
CFrame = new_proxy("CFrame")
Color3 = new_proxy("Color3")
BrickColor = new_proxy("BrickColor")
TweenInfo = new_proxy("TweenInfo")
Drawing = new_proxy("Drawing")

task = {
    wait = function(...)
        emit("task.wait", ...)
        return 0
    end,
    spawn = function(callback, ...)
        emit("task.spawn", callback, ...)
        return new_proxy("task.thread")
    end,
    defer = function(callback, ...)
        emit("task.defer", callback, ...)
        return new_proxy("task.thread")
    end,
    delay = function(delay, callback, ...)
        emit("task.delay", delay, callback, ...)
        return new_proxy("task.thread")
    end,
}

wait = task.wait
spawn = task.spawn
delay = task.delay

function hookfunction(target, replacement)
    emit("hookfunction", target, replacement)
    return target
end

function hookmetamethod(target, name, replacement)
    emit("hookmetamethod", target, name, replacement)
    return function(...) emit("old_metamethod", ...) end
end

function getnamecallmethod()
    return "Unknown"
end

function newcclosure(callback)
    return callback
end

function getgenv()
    return _ENV
end

function getrenv()
    return _ENV
end

function getgc()
    emit("getgc")
    return {}
end

function getsenv()
    emit("getsenv")
    return {}
end

function getrawmetatable(value)
    emit("getrawmetatable", value)
    return getmetatable(value) or {}
end

function setreadonly(...)
    emit("setreadonly", ...)
end

function isreadonly(...)
    return false
end

function cloneref(value)
    return value
end

function fireproximityprompt(...)
    emit("fireproximityprompt", ...)
end

function fireclickdetector(...)
    emit("fireclickdetector", ...)
end

function loadstring(source, chunkname)
    emit("loadstring", source, chunkname)
    return load(source, chunkname, "t", _ENV)
end

request = function(options)
    emit("request", options)
    return { StatusCode = 200, Body = "" }
end
http_request = request
syn = { request = request }

local hook_counter = 0
debug.sethook(function()
    hook_counter = hook_counter + 1
    if hook_counter > 30000 then
        error("__INSTRUCTION_LIMIT__", 0)
    end
end, "", 10000)

io = nil
os = nil
package = nil
require = nil
dofile = nil
loadfile = nil

function __run_callbacks()
    emit("callback_count", #callbacks)
    for index, item in ipairs(callbacks) do
        emit("callback_begin", index, item.kind, item.path)
        local ok, result
        if item.kind == "CreateToggle" then
            ok, result = pcall(item.callback, true)
        elseif item.kind == "CreateDropdown" then
            ok, result = pcall(item.callback, "test")
        elseif item.kind == "CreateInput" then
            ok, result = pcall(item.callback, "1")
        else
            ok, result = pcall(item.callback)
        end
        emit("callback_end", index, ok, result)
    end
end
'''


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()

    events: list[str] = []

    def log(event: object, details: object) -> None:
        events.append(f"{event}\t{details}")

    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.globals()["__py_log"] = log
    lua.execute(BOOTSTRAP)

    source = args.input.read_text(encoding="utf-8", errors="replace")
    try:
        lua.execute(source)
    except LuaError as exc:
        events.append(f"lua_error\t{exc}")

    try:
        lua.globals()["__run_callbacks"]()
    except LuaError as exc:
        events.append(f"callback_driver_error\t{exc}")

    args.output.write_text("\n".join(events) + "\n", encoding="utf-8")
    print(f"events={len(events)} output={args.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
