--!strict
--!optimize 2
--!native

-- Variables
local Types = require("./Types")

-- Constants
local State = {
	Active = 0,
	Cleaning = 1,
	Destroying = 2,
	Destroyed = 3,
	Paused = 4,
	smallLimit = 1024,
	cacheLimit = 4096,
	Hole = table.freeze({ Disconnect = function() end }),
}

-- Guard
function State.assertOpen(scope: Types.Internal)
	if scope._state ~= State.Active then
		error("Klyn is cleaning or destroyed", 3)
	end
end

return table.freeze(State)
