--!strict
--!optimize 2
--!native

-- Variables
local Types = require("../Core/Types")
local State = require("../Core/State")

type Internal = Types.Internal
type Meta = Types.Meta
type Key = Types.Key

local Hole = State.Hole
local smallLimit = State.smallLimit
local cacheLimit = State.cacheLimit

-- Metadata
local function getMetadata(self: Internal): Meta
	local metadata = self._meta

	if metadata then
		return metadata
	end

	local created: Meta = {
		Index = {},
		Values = nil,
		Custom = nil,
	}

	self._meta = created
	return created
end

-- Buffer
local function shouldDecay(self: Internal, length: number): boolean
	local buffer = self._buffer

	return length <= smallLimit
		and (buffer == "large" or buffer == "huge")
end

local function trackBuffer(self: Internal, length: number)
	if length <= smallLimit or self._buffer == "reserved" then
		return
	end

	if length > cacheLimit then
		self._buffer = "huge"
	elseif not self._buffer then
		self._buffer = "large"
	end
end

-- Compaction
local function compact(self: Internal, metadata: Meta): number
	local items = self._items :: { any }
	local length = #items
	local holes = rawget(self :: any, "_holes") or 0
	local decay = shouldDecay(self, length)

	if holes == 0 and not decay then
		return 0
	end

	local liveCount = length - holes
	local shouldShrink = decay or (
		self._buffer ~= "reserved"
		and length > smallLimit
		and liveCount * 4 <= length
	)

	local target: { any } = if shouldShrink
		then table.create(liveCount)
		else items

	local indices = metadata.Index
	local values = metadata.Values

	local relocations: { number }? = if next(indices) ~= nil
		then table.create(length) :: { number }
		else nil

	local compactedValues: { [number]: any }? = nil
	local writeIndex = 0

	for readIndex = 1, length do
		local entry = items[readIndex]

		if rawequal(entry, Hole) then
			continue
		end

		writeIndex += 1
		target[writeIndex] = entry

		if relocations then
			relocations[readIndex] = writeIndex
		end

		if values then
			local value = values[readIndex]

			if value ~= nil then
				local destination: { [number]: any } = compactedValues or {}

				destination[writeIndex] = value
				compactedValues = destination
			end
		end
	end

	if relocations then
		for key, position in indices do
			indices[key] = relocations[position]
		end
	end

	metadata.Values = compactedValues

	if shouldShrink then
		local compactedIndices: { [Key]: number } = {}

		for key, position in indices do
			compactedIndices[key] = position
		end

		metadata.Index = compactedIndices

		self._items = target
		self._buffer = if liveCount > cacheLimit then "huge"
			elseif liveCount > smallLimit then "large" else nil
	else
		for position = writeIndex + 1, length do
			items[position] = nil
		end
	end

	self._holes = 0
	return holes
end

local function maintain(self: Internal): number
	if self._state == State.Destroyed then
		return 0
	end

	State.assertOpen(self)

	local metadata = self._meta
	if not metadata then
		return 0
	end

	return compact(self, metadata)
end

-- Insert
local function insert(self: Internal, key: Key, entry: any, value: any?)
	do
		local items = self._items
		local metadata = self._meta

		if items and metadata then
			local length = #items
			local holes = rawget(self :: any, "_holes") or 0
			local shouldCompact = holes >= 32 and holes * 2 >= length

			if shouldCompact or shouldDecay(self, length) then
				compact(self, metadata)
			end
		end
	end

	if not self._items then
		self._items = {}
	end

	local items = self._items :: { any }
	local metadata = getMetadata(self)
	local position = #items + 1

	items[position] = entry
	metadata.Index[key] = position

	if value ~= nil then
		local values: { [number]: any } = metadata.Values or {}

		values[position] = value
		metadata.Values = values
	end
end

-- Extract
local function extract(self: Internal, key: Key): (any, any)
	local metadata = self._meta

	if not metadata then
		return nil, nil
	end

	local position = metadata.Index[key]

	if not position then
		return nil, nil
	end

	local items = self._items :: { any }
	local values = metadata.Values
	local custom = metadata.Custom
	local length = #items
	local buffer = self._buffer
	if not values and not custom and buffer ~= "reserved" then
		local entry = items[position]
		local holes = self._holes or 0
		metadata.Index[key] = nil

		if length > cacheLimit then
			self._buffer = "huge"
		elseif length > smallLimit and not buffer then
			self._buffer = "large"
		end

		if position == length then
			items[position] = nil
			length -= 1
		else
			items[position] = Hole
			holes += 1
			self._holes = holes
		end

		if length == holes then
			self._meta = nil
			self._holes = nil
			if length > 0 or self._buffer then
				self._items = false
				self._buffer = nil
			end
		end

		return entry, entry
	end

	local entry = items[position]
	local value = values and values[position]

	metadata.Index[key] = nil
	if values then
		values[position] = nil
	end

	if custom and value ~= nil and rawequal(value, value) then
		custom[value] = nil
	end

	local holes = self._holes or 0

	trackBuffer(self, length)

	if position == length then
		items[length] = nil
		length -= 1
	else
		items[position] = Hole
		holes += 1
	end

	self._holes = holes
	local reserved = self._buffer == "reserved"
	if length == 0 then
		self._holes = nil
		self._meta = nil
		if not reserved and self._buffer ~= nil then
			self._items = false
			self._buffer = nil
		end
	elseif length == holes and not reserved then
		self._items = false
		self._meta = nil
		self._holes = nil
		self._buffer = nil
	end

	return entry, if value == nil then entry else value
end

-- Export
return table.freeze({
	compact = maintain,
	metadata = getMetadata,
	insert = insert,
	extract = extract,
})
