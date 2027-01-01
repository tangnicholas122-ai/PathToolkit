--!strict
-- Puts a simple post along a path.
-- Setup: make a Folder named "PathPoints" in Workspace with Parts named 1, 2, 3... along your road.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local PathToolkit = require(ReplicatedStorage.PathToolkit)

local markers = Workspace:WaitForChild("PathPoints"):GetChildren()
table.sort(markers, function(a, b)
	return (tonumber(a.Name) or 0) < (tonumber(b.Name) or 0)
end)

local points: { Vector3 } = {}
for _, marker in markers do
	if marker:IsA("BasePart") then
		table.insert(points, marker.Position)
	end
end

local path = PathToolkit.new(points)
local lamps = Instance.new("Folder")
lamps.Name = "Lamps"

for _, spot in path:place({ spacing = 120, offset = 12 }) do
	-- find the ground under the spot
	local hit = Workspace:Raycast(spot.position + Vector3.new(0, 50, 0), Vector3.new(0, -200, 0))
	if hit then
		local post = Instance.new("Part")
		post.Name = "Post"
		post.Anchored = true
		post.Size = Vector3.new(1, 12, 1)
		post.CFrame = CFrame.lookAlong(hit.Position + Vector3.new(0, 6, 0), spot.direction)
		post.Parent = lamps
	end
end

lamps.Parent = Workspace
