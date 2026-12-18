-- Small text helpers shared by the interface.

local Format = {}

-- Seconds as minutes and seconds: 221 becomes "03:41".
function Format.clock(seconds)
	local whole = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d", whole // 60, whole % 60)
end

return Format
