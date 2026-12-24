--!strict
--!optimize 2
--!native

-- Variables
local Types = require("../Core/Types")
local State = require("../Core/State")
local Scope = require("../Lifecycle/Scope")
local Registration = require("../Storage/Registration")

type Internal = Types.Internal
type RenderOwners = { [string]: {}? }

local assertOpen = State.assertOpen
local Hooks = {}
local renderOwners: RenderOwners? = nil

-- Ownership
local function active(scope: Internal): boolean
	while scope._state == State.Active do
		local owner = scope._owner
		if not owner then
			return true
		end
		scope = owner.scope
	end
	return false
end

-- Instance And Signal
function Hooks.Clone(self: Internal, instance: Instance): Instance
	assertOpen(self)
	local clone = instance:Clone()
	if not clone then
		error("Instance cannot be cloned", 2)
	end
	Registration.Add(self, clone)
	return clone
end

function Hooks.Connect(self: Internal, signal: RBXScriptSignal, callback: (...any) -> ()): RBXScriptConnection
	assertOpen(self)
	assert(type(callback) == "function", "Expected callback")
	local connection: RBXScriptConnection
	connection = signal:Connect(function(...)
		if connection.Connected and active(self) then
			callback(...)
		end
	end)
	Registration.Add(self, connection)
	return connection
end

function Hooks.Once(self: Internal, signal: RBXScriptSignal, callback: (...any) -> ()): RBXScriptConnection
	assertOpen(self)
	assert(type(callback) == "function", "Expected callback")
	local key = {}
	local connection = signal:Once(function(...)
		if Registration.Pop(self, key) ~= nil and active(self) then
			callback(...)
		end
	end)
	Registration.Set(self, key, connection)
	return connection
end

-- Scheduling
function Hooks.Delay(self: Internal, seconds: number, callback: () -> ()): thread
	assertOpen(self)
	assert(seconds >= 0 and seconds < math.huge, "Expected finite delay")
	assert(type(callback) == "function", "Expected callback")
	local key = {}
	local timer = task.delay(seconds, function()
		if Registration.Pop(self, key) ~= nil and active(self) then
			callback()
		end
	end)
	Registration.Set(self, key, timer)
	return timer
end

function Hooks.AddPromise(self: Internal, promise: any): any
	assertOpen(self)
	if type(promise.cancel) ~= "function" then
		error("Missing promise.cancel", 2)
	end
	return Registration.AddWith(self, promise, "cancel", nil)
end

function Hooks.BindToRenderStep(
	self: Internal,
	name: string,
	priority: number,
	callback: (number) -> ()
)
	assertOpen(self)
	assert(type(callback) == "function", "Expected callback")

	local runService = game:GetService("RunService")
	local owners: RenderOwners = renderOwners or {}
	local token = {}

	renderOwners = owners

	if owners[name] ~= nil then
		owners[name] = nil
		runService:UnbindFromRenderStep(name)
	end

	runService:BindToRenderStep(name, priority, function(dt: number)
		if active(self) then
			callback(dt)
		end
	end)

	owners[name] = token

	Registration.Add(self, function()
		if owners[name] ~= token then
			return
		end

		owners[name] = nil
		runService:UnbindFromRenderStep(name)
	end)
end

-- Linking
function Hooks.LinkToInstance(self: Internal, instance: Instance): RBXScriptConnection
	assertOpen(self)
	local connection: RBXScriptConnection
	connection = instance.Destroying:Once(function()
		if self._link ~= connection then
			return
		end
		self._link = nil
		Scope.Destroy(self)
	end)
	local previous = self._link
	self._attached = true
	self._link = connection
	if previous then
		previous:Disconnect()
	end
	return connection
end

function Hooks.LinkAdditional(self: Internal, instance: Instance): RBXScriptConnection
	assertOpen(self)
	local links: { [RBXScriptConnection]: boolean? } = self._links or {}
	self._attached = true
	self._links = links

	local connection: RBXScriptConnection
	connection = instance.Destroying:Once(function()
		if self._links ~= links or not links[connection] then
			return
		end
		links[connection] = nil
		Scope.Destroy(self)
	end)
	links[connection] = true
	return connection
end

return table.freeze(Hooks)
