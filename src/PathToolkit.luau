--!strict
--[[
	PathToolkit
	Small helpers for roads and trails made of a list of points.

	Everything is measured from above (X and Z), so a hill does not change the spacing.
	Heights are blended between the points you give.

	MIT License. See LICENSE.
]]

export type Side = "left" | "right"

export type Nearest = {
	position: Vector3, -- closest spot on the middle of the path
	direction: Vector3, -- flat unit vector, the way the path runs there
	distance: number, -- studs from the middle of the path, seen from above
	along: number, -- studs from the start of the path
	side: Side, -- which side of the path you are on
	height: number, -- how far above the path you are (negative is below)
}

export type Spot = {
	position: Vector3,
	direction: Vector3,
	side: Side,
	along: number,
}

export type PlaceOptions = {
	spacing: number, -- studs between spots
	offset: number, -- studs from the middle of the path
	sides: ("left" | "right" | "both" | "alternate")?, -- default "alternate"
	margin: number?, -- studs left empty at both ends, default half the spacing
}

export type Obstacle = {
	position: Vector3,
	radius: number,
}

export type Blocker = {
	index: number, -- place in the list you passed in
	overlap: number, -- how many studs it sticks into the path
	nearest: Nearest,
}

local PathToolkit = {}
PathToolkit.__index = PathToolkit

type Data = {
	_points: { Vector3 },
	_starts: { number }, -- distance from the start to each point
	_length: number,
}
export type Path = typeof(setmetatable({} :: Data, PathToolkit))

local TINY = 1e-4

local function flatDistance(a: Vector3, b: Vector3): number
	local x, z = a.X - b.X, a.Z - b.Z
	return math.sqrt(x * x + z * z)
end

local function checkPositive(value: number, name: string)
	if not (value > 0 and value < math.huge) then
		error(`{name} must be a number above 0, got {value}`, 3)
	end
end

-- Makes a path. Points that sit on top of the one before are skipped.
function PathToolkit.new(points: { Vector3 }): Path
	local kept: { Vector3 } = {}
	local starts: { number } = {}
	local length = 0
	for _, point in points do
		local last = kept[#kept]
		if last == nil then
			table.insert(kept, point)
			table.insert(starts, 0)
		else
			local step = flatDistance(last, point)
			if step > TINY then
				length += step
				table.insert(kept, point)
				table.insert(starts, length)
			end
		end
	end
	if #kept < 2 then
		error("a path needs at least 2 points in different places", 2)
	end
	return setmetatable({ _points = kept, _starts = starts, _length = length }, PathToolkit)
end

function PathToolkit.getLength(self: Path): number
	return self._length
end

-- The spot `along` studs from the start, and the direction of the path there.
function PathToolkit.pointAt(self: Path, along: number): (Vector3, Vector3)
	local points, starts = self._points, self._starts
	along = math.clamp(along, 0, self._length)

	-- binary search for the piece that holds this distance
	local low, high = 1, #points - 1
	while low < high do
		local middle = (low + high + 1) // 2
		if starts[middle] <= along then
			low = middle
		else
			high = middle - 1
		end
	end

	local a, b = points[low], points[low + 1]
	local size = starts[low + 1] - starts[low]
	local t = (along - starts[low]) / size
	local x, z = b.X - a.X, b.Z - a.Z
	return Vector3.new(a.X + x * t, a.Y + (b.Y - a.Y) * t, a.Z + z * t), Vector3.new(x / size, 0, z / size)
end

-- The closest spot on the path to a position.
function PathToolkit.getNearest(self: Path, position: Vector3): Nearest
	local points, starts = self._points, self._starts
	local bestSquared, bestPiece, bestT = math.huge, 1, 0
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local x, z = b.X - a.X, b.Z - a.Z
		local px, pz = position.X - a.X, position.Z - a.Z
		local t = math.clamp((px * x + pz * z) / (x * x + z * z), 0, 1)
		local dx, dz = px - x * t, pz - z * t
		local squared = dx * dx + dz * dz
		if squared < bestSquared then
			bestSquared, bestPiece, bestT = squared, i, t
		end
	end

	local a, b = points[bestPiece], points[bestPiece + 1]
	local size = starts[bestPiece + 1] - starts[bestPiece]
	local x, z = (b.X - a.X) / size, (b.Z - a.Z) / size
	local spot =
		Vector3.new(a.X + (b.X - a.X) * bestT, a.Y + (b.Y - a.Y) * bestT, a.Z + (b.Z - a.Z) * bestT)
	-- the right-hand side of a path heading (x, z) is (-z, x)
	local toRight = (position.X - spot.X) * -z + (position.Z - spot.Z) * x
	return {
		position = spot,
		direction = Vector3.new(x, 0, z),
		distance = math.sqrt(bestSquared),
		along = starts[bestPiece] + size * bestT,
		side = if toRight >= 0 then "right" else "left",
		height = position.Y - spot.Y,
	}
end

-- Even points along the path, both ends included. The step is adjusted a little so it fits exactly.
function PathToolkit.resample(self: Path, step: number): { Vector3 }
	checkPositive(step, "step")
	local pieces = math.max(1, math.round(self._length / step))
	local result: { Vector3 } = {}
	for i = 0, pieces do
		local point = self:pointAt(self._length * i / pieces)
		table.insert(result, point)
	end
	return result
end

-- Evenly spaced spots beside the path, for lamps, fences, trees or signs.
-- A spot that would land on another part of the path (inside a tight bend) tries the other side,
-- and is left out if that does not work either.
function PathToolkit.place(self: Path, options: PlaceOptions): { Spot }
	local spacing, offset = options.spacing, options.offset
	checkPositive(spacing, "spacing")
	checkPositive(offset, "offset")
	local sides = options.sides or "alternate"
	local margin = math.max(0, options.margin or spacing / 2)

	local function trySpot(along: number, side: Side): Spot?
		local middle, direction = self:pointAt(along)
		local sign = if side == "right" then 1 else -1
		local position =
			Vector3.new(middle.X - direction.Z * offset * sign, middle.Y, middle.Z + direction.X * offset * sign)
		if self:getNearest(position).distance < offset * 0.9 then
			return nil
		end
		return { position = position, direction = direction, side = side, along = along }
	end

	local result: { Spot } = {}
	local count = math.floor((self._length - margin * 2) / spacing + TINY)
	for i = 0, count do
		local along = margin + i * spacing
		if sides == "both" then
			for _, side in { "left", "right" } :: { Side } do
				local spot = trySpot(along, side)
				if spot then
					table.insert(result, spot)
				end
			end
		else
			local side: Side = if sides == "alternate" then (if i % 2 == 0 then "left" else "right") else (sides :: Side)
			local spot = trySpot(along, side) or trySpot(along, if side == "left" then "right" else "left")
			if spot then
				table.insert(result, spot)
			end
		end
	end
	return result
end

-- Finds things that stick into the path.
-- halfWidth: studs from the middle to the edge. maxHeight: ignore things further above or below than this.
function PathToolkit.getBlockers(
	self: Path,
	obstacles: { Obstacle },
	halfWidth: number,
	maxHeight: number?
): { Blocker }
	checkPositive(halfWidth, "halfWidth")
	local limit = maxHeight or math.huge
	local result: { Blocker } = {}
	for index, obstacle in obstacles do
		local nearest = self:getNearest(obstacle.position)
		local overlap = halfWidth + obstacle.radius - nearest.distance
		if overlap > 0 and math.abs(nearest.height) <= limit then
			table.insert(result, { index = index, overlap = overlap, nearest = nearest })
		end
	end
	return result
end

-- Thins out a crowded group so no two are closer than minDistance (measured in 3D).
-- The most crowded go first, then anything that still fits is put back, so no big gaps are left.
-- Returns the indexes to keep and the indexes to remove, both in order.
function PathToolkit.thin(positions: { Vector3 }, minDistance: number): ({ number }, { number })
	checkPositive(minDistance, "minDistance")
	local total = #positions
	local near: { { number } } = {}
	for i = 1, total do
		near[i] = {}
	end
	local limit = minDistance * minDistance
	for i = 1, total do
		local a = positions[i]
		for j = i + 1, total do
			local b = positions[j]
			local x, y, z = a.X - b.X, a.Y - b.Y, a.Z - b.Z
			if x * x + y * y + z * z < limit then
				table.insert(near[i], j)
				table.insert(near[j], i)
			end
		end
	end

	local crowd: { number } = {}
	local kept: { boolean } = {}
	for i = 1, total do
		crowd[i] = #near[i]
		kept[i] = true
	end
	while true do
		local worst, most = 0, 0
		for i = 1, total do
			if kept[i] and crowd[i] > most then
				worst, most = i, crowd[i]
			end
		end
		if worst == 0 then
			break
		end
		kept[worst] = false
		for _, j in near[worst] do
			crowd[j] -= 1
		end
	end

	for i = 1, total do
		if not kept[i] then
			local fits = true
			for _, j in near[i] do
				if kept[j] then
					fits = false
					break
				end
			end
			kept[i] = fits
		end
	end

	local keep: { number }, remove: { number } = {}, {}
	for i = 1, total do
		table.insert(if kept[i] then keep else remove, i)
	end
	return keep, remove
end

return PathToolkit
