--!strict
--!optimize 2
--!native

-- Variables
local Types = require("../Core/Types")
local State = require("../Core/State")
local Index = require("./KeyIndex")
local Runner = require("../Execution/Runner")

type Internal = Types.Internal
type Key = Types.Key

local assertOpen = State.assertOpen
local getMetadata = Index.metadata
local insert = Index.insert
local extract = Index.extract
local runOne = Runner.one

local Registration = {}

-- Validation
local function isTask(object: any): boolean
	local kind = type(object)
	if kind == "function" or kind == "thread" then
		return true
	elseif kind == "table" then
		return type(object.Disconnect) == "function"
			or type(object.Destroy) == "function"
			or type(object.destroy) == "function"
	elseif kind == "userdata" then
		local resource = typeof(object)
		return resource == "RBXScriptConnection" or resource == "Instance"
	end
	return false
end

-- Add
local function addAutomatic(self: Internal, object: any): any
	local kind = typeof(object)
	if kind ~= "function" and kind ~= "thread" and kind ~= "Instance" and kind ~= "RBXScriptConnection" then
		if kind ~= "table" or (type(object.Disconnect) ~= "function"
			and type(object.Destroy) ~= "function" and type(object.destroy) ~= "function") then
			error("Invalid cleanup task", 2)
		end
	end

	local items = self._items
	if items then
		table.insert(items, object)
	elseif items == false then
		local created = table.create(16)
		created[1] = object
		self._items = created
	else
		error("Inactive scope", 2)
	end
	return object
end

-- Bulk Add
local function append(self: Internal, source: { any }, count: number)
	if count == 0 then
		return
	end
	assertOpen(self)
	if not self._items then
		self._items = table.create(count)
	end
	local items = self._items :: { any }
	local length = #items
	if length > count * 2 then
		for i = 1, count do
			table.insert(items, source[i])
		end
	else
		table.move(source, 1, count, length + 1, items)
	end
end

function Registration.AddArray(self: Internal, objects: { any })
	assertOpen(self)
	local length = rawlen(objects)
	local snapshot = table.create(length)
	local count = 0
	for key, object in next, objects do
		if type(key) ~= "number" or key < 1 or key > length or key % 1 ~= 0 then
			error("Expected a dense array", 2)
		end
		snapshot[key] = object
		count += 1
	end
	if count ~= length then
		error("Array contains holes", 2)
	end
	for i = 1, length do
		if not isTask(snapshot[i]) then
			error("Invalid cleanup task", 2)
		end
	end
	assertOpen(self)
	append(self, snapshot, length)
end

function Registration.AddBulk(self: Internal, ...: any)
	assertOpen(self)
	local count = select("#", ...)
	if count == 0 then
		return
	end

	if self._items and count <= 4 then
		local first, second, third, fourth = ...
		if
			not isTask(first)
			or (count >= 2 and not isTask(second))
			or (count >= 3 and not isTask(third))
			or (count == 4 and not isTask(fourth))
		then
			error("Invalid cleanup task", 2)
		end
		assertOpen(self)
		local current = self._items
		local items: { any }
		if current then
			items = current
		else
			items = table.create(count)
			self._items = items
		end
		table.insert(items, first)
		if count >= 2 then
			table.insert(items, second)
		end
		if count >= 3 then
			table.insert(items, third)
		end
		if count == 4 then
			table.insert(items, fourth)
		end
		return
	end

	local values = { ... }
	for i = 1, count do
		if not isTask(values[i]) then
			error("Invalid cleanup task", 2)
		end
	end

	assertOpen(self)
	if self._items == false then
		self._items = values
	else
		append(self, values, count)
	end
end

-- Custom Cleanup
function Registration.AddWith(self: Internal, object: any, method: any, key: Key?): any
	assertOpen(self)
	if object == nil then
		error("Cannot add nil", 2)
	end

	local kind = type(method)
	local cleanup: () -> ()
	if kind == "function" then
		cleanup = function()
			method(object)
		end
	elseif kind == "string" and method ~= "" then
		assert(type(object[method]) == "function", "Missing cleanup method")
		cleanup = function()
			object[method](object)
		end
	else
		error("Invalid cleanup method", 2)
	end
	assertOpen(self)
	local previous: any = nil
	if key ~= nil then
		if type(key) == "number" and key ~= key then
			error("Invalid key", 2)
		end
		local data = self._meta
		local index = data and data.Index[key]
		if data and index then
			local original = data.Values and data.Values[index]
			local entry = (self._items :: { any })[index]
			if rawequal(if original == nil then entry else original, object) then
				return object
			end
			previous = entry
		end
	end

	local objectType = type(object)
	local trackTarget = objectType == "table" or objectType == "userdata"
		or objectType == "thread" or objectType == "function"
	if trackTarget then
		local data = getMetadata(self)
		local custom = data.Custom
		if custom and custom[object] then
			error("Duplicate custom cleanup target", 2)
		end
	end

	if key ~= nil then
		if previous ~= nil then
			extract(self, key)
		end
		insert(self, key, cleanup, object)
	else
		addAutomatic(self, cleanup)
	end
	if trackTarget then
		local data = getMetadata(self)
		local custom: { [any]: boolean? } = data.Custom or {}
		custom[object] = true
		data.Custom = custom
	end
	if previous ~= nil then
		runOne(previous)
	end
	return object
end

-- Keyed Access
function Registration.Get(self: Internal, key: Key): any
	local data = self._meta
	if not data then
		return nil
	end
	local index = data.Index[key]
	if not index then
		return nil
	end
	local value = data.Values and data.Values[index]
	if value ~= nil then
		return value
	end
	return (self._items :: { any })[index]
end

function Registration.Has(self: Internal, key: Key): boolean
	local data = self._meta
	return data ~= nil and data.Index[key] ~= nil
end

function Registration.Pop(self: Internal, key: Key): any
	local _, value = extract(self, key)
	return value
end

function Registration.Remove(self: Internal, key: Key): boolean
	local entry = extract(self, key)
	if entry == nil then
		return false
	end
	runOne(entry)
	return true
end

function Registration.Replace(self: Internal, key: Key, object: any): any
	assertOpen(self)
	if not isTask(object) or key == nil or (type(key) == "number" and key ~= key) then
		error("Invalid replacement", 2)
	end
	assertOpen(self)

	local data = self._meta
	local index = data and data.Index[key]
	if not data or not index then
		insert(self, key, object, nil)
		return object
	end

	local items = self._items :: { any }
	local entry = items[index]
	local original = data.Values and data.Values[index]
	if rawequal(if original == nil then entry else original, object) then
		return object
	end

	if index == #items and original == nil then
		items[index] = object
	else
		extract(self, key)
		insert(self, key, object, nil)
	end
	runOne(entry)
	return object
end

function Registration.Add(self: Internal, object: any, method: any?, key: Key?): any
	if method ~= nil then
		return Registration.AddWith(self, object, method, key)
	elseif key ~= nil then
		return Registration.Replace(self, key, object)
	end
	return addAutomatic(self, object)
end

Registration.Set = Registration.Replace
return table.freeze(Registration)
