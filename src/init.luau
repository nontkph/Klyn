--!strict
--!optimize 2
--!native

--[[
	Klyn
	by nontkph_40404

	Cleanup scopes for instances, connections, threads and callbacks.

	local scope = Klyn.new()
	scope:Add(workspace.ChildAdded:Connect(print))
	scope:Destroy()
]]

-- Variables
local Types = require("@self/Core/Types")
local State = require("@self/Core/State")
local Hooks = require("@self/Roblox/Hooks")
local Scope = require("@self/Lifecycle/Scope")
local KeyIndex = require("@self/Storage/KeyIndex")
local Registration = require("@self/Storage/Registration")

-- Syntax Helper
export type Klyn = Types.Klyn
export type Handle = Types.Handle
export type Key = Types.Key
export type Task = Types.Task
export type CleanupMethod<T> = Types.CleanupMethod<T>

-- Define Methods
local methods: { [string]: any } = {
	Add = Registration.Add,
	AddArray = Registration.AddArray,
	AddBulk = Registration.AddBulk,
	AddWith = Registration.AddWith,
	Set = Registration.Set,
	Get = Registration.Get,
	Has = Registration.Has,
	Pop = Registration.Pop,
	Compact = KeyIndex.compact,
	Remove = Registration.Remove,
	Replace = Registration.Replace,

	Unlink = Scope.Unlink,
	CleanFor = Scope.CleanFor,
	CleanStep = Scope.CleanStep,
	Clean = Scope.Clean,
	Destroy = Scope.Destroy,
	Count = Scope.Count,
	IsCleaning = Scope.IsCleaning,
	IsDestroyed = Scope.IsDestroyed,

	Clone = Hooks.Clone,
	Connect = Hooks.Connect,
	Once = Hooks.Once,
	Delay = Hooks.Delay,
	AddPromise = Hooks.AddPromise,
	BindToRenderStep = Hooks.BindToRenderStep,
	LinkToInstance = Hooks.LinkToInstance,
	LinkAdditional = Hooks.LinkAdditional,
}
methods.__index = methods

-- Constructor
local new = Scope.constructor(methods)
function methods.Extend(self: Types.Internal, capacity: number?): Klyn
	State.assertOpen(self)
	local child = new(capacity)
	local owner = { scope = self }
	local internal = child :: Types.Internal

	internal._attached = true
	internal._owner = owner
	Registration.Set(self, owner, child)
	return child
end

table.freeze(methods)
local runtime: { [string]: any } = table.clone(methods)
runtime.__index = nil
runtime.Create = Scope.create

function runtime.Extend(parent: Types.Internal, capacity: number?): Types.Internal
	State.assertOpen(parent)
	local child = Scope.create(capacity)
	local owner = { scope = parent }

	child._attached = true
	child._owner = owner
	Registration.AddWith(parent, child, Scope.Destroy, owner)
	return child
end

-- Compact Export
return table.freeze({
	new = new,
	Runtime = (table.freeze(runtime) :: any) :: Types.Runtime,
	ClearCache = Scope.clearCache,
})
