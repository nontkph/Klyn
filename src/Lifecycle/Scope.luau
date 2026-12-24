--!strict
--!optimize 2
--!native

-- Variables
local Types = require("../Core/Types")
local State = require("../Core/State")
local KeyIndex = require("../Storage/KeyIndex")
local Runner = require("../Execution/Runner")

type Record = Types.Internal

local Active = State.Active
local Paused = State.Paused
local Cleaning = State.Cleaning
local Destroying = State.Destroying
local Destroyed = State.Destroyed

local smallLimit = State.smallLimit
local cacheLimit = State.cacheLimit
local Hole = State.Hole

local extract = KeyIndex.extract
local runRange = Runner.range
local runOne = Runner.one
local drain = Runner.drain

local Scope = {}

-- Buffer Cache
local spare: { any }? = nil
local pool: { { any } } = {}
local wide: { any }? = nil

function Scope.clearCache()
	spare = nil
	wide = nil

	table.clear(pool)
	Runner.clearCache()
end

-- Constructor
function Scope.create(capacity: number?): Record
	if capacity ~= nil then
		assert(
			capacity >= 0
				and capacity <= 1048576
				and capacity % 1 == 0,
			"Invalid capacity"
		)

		return {
			_items = table.create(capacity),
			_cursor = 0,
			_state = Active,
			_capacity = capacity,
			_buffer = "reserved",
		}
	end

	if spare then
		local items = spare
		spare = nil

		return {
			_items = items,
			_cursor = 0,
			_state = Active,
		}
	end

	local poolSize = #pool

	if poolSize > 0 then
		local items = pool[poolSize]
		pool[poolSize] = nil

		return {
			_items = items,
			_cursor = 0,
			_state = Active,
		}
	end

	if wide then
		local items = wide
		wide = nil

		return {
			_items = items,
			_cursor = 0,
			_state = Active,
			_buffer = "large",
		}
	end

	return {
		_items = false,
		_cursor = 0,
		_state = Active,
	}
end

function Scope.constructor(methods: { [string]: any }): (number?) -> Types.Klyn
	return function(capacity: number?): Types.Klyn
		if capacity == nil and not spare and not wide and not pool[1] then
			return setmetatable({
				_items = false,
				_cursor = 0,
				_state = Active,
			}, methods) :: any
		end

		return setmetatable(Scope.create(capacity), methods) :: any
	end
end

-- Links
function Scope.Unlink(self: Record)
	local link = self._link
	local links = self._links

	if link then
		self._link = nil
		link:Disconnect()
	end

	if links then
		self._links = nil
		for connection in links do
			connection:Disconnect()
		end
	end
end

-- Cleanup Core
local function finish(self: Record, items: { any }, length: number)
	local buffer = rawget(self :: any, "_buffer")
	local isReserved = buffer == "reserved"
	local isLarge = length > smallLimit or buffer == "large"
	local shouldDiscard = length > cacheLimit or buffer == "huge"

	if self._state == Destroying then
		self._meta = nil
		self._holes = nil
		self._pending = nil
		self._state = Destroyed
		self._cursor = 0
		self._capacity = nil
		self._buffer = nil

		if shouldDiscard or isReserved then
			table.clear(items)
			return
		end

		table.clear(items)
		if isLarge then
			if not wide then
				wide = items
			end
		elseif not spare then
			spare = items
		elseif #pool < 7 then
			table.insert(pool, items)
		end

		return
	end

	local shouldShrink = isLarge and length <= smallLimit
	if not isReserved and (shouldDiscard or shouldShrink) then
		table.clear(items)
		self._items = false
		self._buffer = nil
		self._state = Active
		return
	end

	if isLarge and not buffer then
		self._buffer = "large"
	end

	local capacity = self._capacity or 0
	local shouldClearManually = length == 1
		or (isReserved and length * 16 < capacity)

	if shouldClearManually then
		for position = length, 1, -1 do
			items[position] = nil
		end
	else
		table.clear(items)
	end

	self._items = items
	self._state = Active
end

local function flush(self: Record, limit: number?, deadline: number?): boolean
	local items = self._items or rawget(self :: any, "_pending")
	local isDestroying = self._state == Destroying

	if not items then
		if isDestroying then
			self._items = nil
			self._meta = nil
			self._holes = nil
			self._state = Destroyed
			self._capacity = nil
			self._buffer = nil
			self._cursor = 0
		end

		return true
	end

	local length = #items

	if length == 0 and not isDestroying and self._state ~= Paused then
		self._meta = nil
		self._holes = nil
		return true
	end

	self._items = nil
	self._pending = nil
	local metadata = self._meta
	self._meta = nil
	if metadata then
		table.clear(metadata.Index)
		if metadata.Values then table.clear(metadata.Values) end
		if metadata.Custom then table.clear(metadata.Custom) end
	end

	if not isDestroying then
		self._state = Cleaning
	end

	local holes = rawget(self :: any, "_holes") or 0
	local remaining = if length == holes then 0 else length
	local batchSize = limit or length

	while remaining > 0 do
		local firstIndex = math.max(1, remaining - batchSize + 1)

		runRange(self, items, remaining, firstIndex)

		remaining = firstIndex - 1

		if remaining == 0 then
			break
		end

		if self._state == Destroying then
			batchSize = remaining
		elseif not deadline or os.clock() >= deadline then
			break
		else
			batchSize = math.min(64, batchSize * 2)
		end
	end

	if remaining > 0 then
		local remainingHoles = rawget(self :: any, "_holes") or 0

		for position = length, remaining + 1, -1 do
			if remainingHoles > 0 and rawequal(items[position], Hole) then
				remainingHoles -= 1
			end

			items[position] = nil
		end

		if self._buffer ~= "reserved" and length > smallLimit then
			local isHuge = length > cacheLimit or self._buffer == "huge"
			self._buffer = if isHuge then "huge" else "large"
		end

		self._holes = remainingHoles
		self._pending = items
		self._state = Paused

		return false
	end

	self._holes = nil
	finish(self, items, length)

	return true
end

local function step(self: Record, limit: number, deadline: number?): boolean
	local state = self._state
	if state == Destroyed then return true end

	assert(state == Active or state == Paused, "Cannot step running cleanup" )
	return flush(self, limit, deadline)
end

-- Public Cleanup
function Scope.CleanStep(self: Record, limit: number): boolean
	assert(limit >= 1 and limit % 1 == 0, "Expected positive integer")
	return step(self, limit, nil)
end

function Scope.CleanFor(self: Record, milliseconds: number): boolean
	assert(milliseconds > 0 and milliseconds < math.huge,"Expected finite positive budget")
	local deadline = os.clock() + milliseconds * 0.001
	return step(self, 1, deadline)
end

function Scope.Clean(self: Record)
	local items = self._items
	if not items then
		if self._state == Paused then flush(self) end
		return
	end

	local length = #items
	if length == 0 then
		self._meta = nil
		self._holes = nil
		return
	end

	local requiresFlush = length > smallLimit or rawget(self :: any, "_meta") or rawget(self :: any, "_buffer")
	if requiresFlush then
		flush(self)
		return
	end

	self._state = Cleaning
	self._items = nil
	if length == 1 then
		local item = items[1]

		items[1] = nil
		runOne(item)
	else
		drain(self, items, length)
		table.clear(items)
	end

	if self._state == Cleaning then
		self._items = items
		self._state = Active
	else
		finish(self, items, 0)
	end
end

function Scope.Destroy(self: Record)
	local state = self._state
	if state == Destroyed or state == Destroying then return end

	if rawget(self :: any, "_attached") then
		local owner = self._owner
		if owner then
			self._owner = nil
			extract(owner.scope, owner)
		end

		Scope.Unlink(self)
	end

	local items = self._items

	if items == false then
		self._meta = nil
		self._holes = nil
		self._items = nil
		self._state = Destroyed
		self._capacity = nil
		self._buffer = nil
		self._cursor = 0
		return
	end

	if items and not rawget(self :: any, "_buffer") and not rawget(self :: any, "_meta") then
		local length = #items
		if length <= smallLimit then
			self._items = nil
			self._state = Destroying

			if length == 1 then
				local item = items[1]
				items[1] = nil
				runOne(item)
			elseif length > 1 then
				drain(self, items, length)
				table.clear(items)
			end

			self._holes = nil
			self._state = Destroyed
			self._cursor = 0
			if not spare then
				spare = items
			elseif #pool < 7 then
				table.insert(pool, items)
			end
			return
		elseif length <= cacheLimit then
			self._state = Destroying
			self._items = nil
			runRange(self, items, length, 1)
			finish(self, items, length)
			return
		end
	end

	self._state = Destroying

	if state ~= Cleaning then
		flush(self)
	end
end

-- Status
function Scope.Count(self: Record): number
	local items = self._items or self._pending

	if not items then
		return 0
	end

	local holes = rawget(self :: any, "_holes") or 0
	return #items - holes
end

function Scope.IsCleaning(self: Record): boolean
	local state = self._state
	return state ~= Active and state ~= Destroyed
end

function Scope.IsDestroyed(self: Record): boolean
	return self._state == Destroyed
end

-- Export
return table.freeze(Scope)
