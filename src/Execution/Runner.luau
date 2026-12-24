--!strict
--!optimize 2
--!native

-- Variables
local Types = require("../Core/Types")
local State = require("../Core/State")
type Record = Types.Internal

-- Resource Cleanup
local function engine(item: any)
	local kind = typeof(item)
	if kind == "RBXScriptConnection" then
		item:Disconnect()
	elseif kind == "Instance" then
		item:Destroy()
	elseif kind == "thread" then
		local status = coroutine.status(item)
		if status == "suspended" then
			task.cancel(item)
		elseif status ~= "dead" then
			error("Cannot cancel an active thread")
		end
	else
		error("Unsupported task " .. kind)
	end
end

local methods: { string } = { "Disconnect", "Destroy", "destroy" }
local function invoke(item: any)
	for _, name in methods do
		local fn = item[name]
		if type(fn) == "function" then
			(fn:: (any) -> ())(item)
			return
		end
	end
	error("Missing cleanup method", 2)
end

local function failed(item: any, reason: any)
	if type(item) == "thread" and coroutine.status(item) == "suspended" then
		local ok, closed = pcall(coroutine.close, item)
		if ok and closed then
			return
		end
	end
	warn("[Klyn] Cleanup failed", if type(reason) == "string" then reason else typeof(reason))
end

local function abandon(worker: thread, ok: boolean, reason: any, item: any)
	if ok then
		pcall(task.cancel, worker)
		if coroutine.status(worker) == "suspended" then
			pcall(coroutine.close, worker)
		end
		warn("[Klyn] Cleanup attempted to yield")
	else
		pcall(coroutine.close, worker)
		failed(item, reason)
	end
end

-- Worker Thread
local done = table.freeze({})
local idle: thread? = nil

local function dispatch(job: any, a: any, b: any, c: any, d: any)
	job(a, b, c, d)
end

local function serve()
	while true do
		local job, a, b, c, d = coroutine.yield(done)
		dispatch(job, a, b, c, d)
		job, a, b, c, d = nil, nil, nil, nil, nil
	end
end

local function execute(job: any, a: any?, b: any?, c: any?, d: any?): (thread?, boolean, any)
	local worker = idle
	if worker and coroutine.status(worker) == "suspended" then
		idle = nil
	else
		idle = nil
		worker = coroutine.create(serve)
		coroutine.resume(worker :: thread)
	end
	local ok, reason = coroutine.resume(worker :: thread, job, a, b, c, d)
	if ok and reason == done then
		idle = worker
		return nil, true, nil
	end
	return worker, ok, reason
end

local function clearCache()
	local worker = idle
	idle = nil

	if worker and coroutine.status(worker) == "suspended" then
		coroutine.close(worker)
	end
end

-- Single Task
local function call(fn: () -> ())
	fn()
end

local function one(item: any)
	local kind = type(item)
	if kind == "function" or kind == "table" then
		local worker, ok, reason = execute(if kind == "function" then call else invoke, item)
		if worker then
			abandon(worker, ok, reason, item)
		end
	else
		local ok, reason = pcall(engine, item)
		if not ok then
			failed(item, reason)
		end
	end
end

-- Batch Drain
local function batch(scope: Record, items: { any }, top: number, bottom: number)
	for i = top, bottom, -1 do
		local item = items[i]
		scope._cursor = i
		local kind = type(item)
		if kind == "table" then
			local method = item.Disconnect
			if type(method) ~= "function" then
				method = item.Destroy
				if type(method) ~= "function" then
					method = item.destroy
					if type(method) ~= "function" then
						error("Missing cleanup method")
					end
				end
			end
			(method :: (any) -> ())(item)
		elseif kind == "function" then
			(item :: () -> ())()
		elseif kind == "thread" then
			local status = coroutine.status(item)
			if status == "suspended" then
				task.cancel(item)
			elseif status ~= "dead" then
				error("Cannot cancel an active thread")
			end
		else
			local resource = typeof(item)
			if resource == "RBXScriptConnection" then
				item:Disconnect()
			elseif resource == "Instance" then
				item:Destroy()
			else
				error("Unsupported task " .. resource)
			end
		end
	end
end

local function resources(scope: Record, items: { any }, top: number, bottom: number): number
	for i = top, bottom, -1 do
		local item = items[i]
		local kind = typeof(item)
		if kind == "function" or kind == "table" then
			return i
		end
		scope._cursor = i
		if kind == "RBXScriptConnection" then
			item:Disconnect()
		elseif kind == "Instance" then
			item:Destroy()
		elseif kind == "thread" then
			local status = coroutine.status(item)
			if status == "suspended" then
				task.cancel(item)
			elseif status ~= "dead" then
				error("Cannot cancel an active thread")
			end
		else
			error("Unsupported task " .. kind)
		end
	end
	return bottom - 1
end

local function callbacks(scope: Record, items: { any }, top: number, bottom: number)
	for i = top, bottom, -1 do
		local fn = items[i]
		if type(fn) ~= "function" then
			return batch(scope, items, i, bottom)
		end
		scope._cursor = i
		local callback = fn :: () -> ()
		callback()
	end
end

-- Scheduler
local function pause(scope: Record, items: { any }, top: number)
	local holes = scope._holes or 0
	for i = #items, top + 1, -1 do
		if rawequal(items[i], State.Hole) then
			holes -= 1
		end
		items[i] = nil
	end
	scope._holes = holes
	scope._pending = items
	scope._state = State.Paused
	error("Cannot start cleanup worker")
end

local function range(scope: Record, items: { any }, top: number, bottom: number, firstKind: string?)
	if top == bottom then
		one(items[top])
		return
	end
	while top >= bottom do
		scope._cursor = 0
		local kind = firstKind or type(items[top])
		firstKind = nil
		if kind == "userdata" or kind == "thread" then
			local ok, nextIndex = pcall(resources, scope, items, top, bottom)
			if ok then
				top = nextIndex :: number
			else
				if scope._cursor == 0 then
					pause(scope, items, top)
				end
				failed(items[scope._cursor], nextIndex)
				top = scope._cursor - 1
			end
			continue
		end
		local worker, ok, reason =
			execute(if kind == "function" then callbacks else batch, scope, items, top, bottom)
		if not worker then
			return
		end
		local index = scope._cursor
		if index > top or index < bottom then
			abandon(worker :: thread, ok, reason, nil)
			pause(scope, items, top)
		end
		abandon(worker :: thread, ok, reason, items[index])
		top = index - 1
	end
end

local function drain(scope: Record, items: { any }, n: number)
	local kind = type(items[n])
	if kind == "thread" or kind == "userdata" then
		return range(scope, items, n, 1, kind)
	end
	scope._cursor = 0
	local worker, ok, reason = execute(if kind == "function" then callbacks else batch, scope, items, n, 1)
	if not worker then
		return
	end

	local index = scope._cursor
	if index == 0 then
		abandon(worker :: thread, ok, reason, nil)
		pause(scope, items, n)
	end
	abandon(worker :: thread, ok, reason, items[index])
	if index > 1 then
		range(scope, items, index - 1, 1)
	end
end

-- Compact Export
return table.freeze({ one = one, range = range, drain = drain, clearCache = clearCache })
