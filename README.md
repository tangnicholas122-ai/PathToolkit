# PathToolkit

A small Luau module for Roblox roads and trails. Give it a list of points and it can:

- space lamps, fences or trees evenly along the path
- thin out a group of things that are too close together
- find things that are blocking the path
- tell you the closest spot on the path, and which side of it you are on

One file, no dependencies, fully typed.

## Install

Copy `src/PathToolkit.luau` into a ModuleScript named `PathToolkit` in ReplicatedStorage.
With Rojo, `default.project.json` is included.

## Use

```lua
local PathToolkit = require(game.ReplicatedStorage.PathToolkit)

local path = PathToolkit.new({
	Vector3.new(0, 5, 0),
	Vector3.new(120, 8, 40),
	Vector3.new(260, 5, 30),
})

-- a lamp spot every 80 studs, 12 studs from the middle, switching sides
for _, spot in path:place({ spacing = 80, offset = 12 }) do
	print(spot.position, spot.side)
end
```

`examples/PlaceLamps.server.luau` is a full script that reads points from Workspace.

## Functions

| Function | What it does |
| --- | --- |
| `PathToolkit.new(points)` | Makes a path from 2 or more `Vector3` points |
| `path:getLength()` | Length in studs |
| `path:pointAt(along)` | Position and direction at a distance from the start |
| `path:getNearest(position)` | Closest spot, with distance, side and height |
| `path:resample(step)` | Evenly spaced points, both ends included |
| `path:place(options)` | Evenly spaced spots beside the path |
| `path:getBlockers(obstacles, halfWidth, maxHeight?)` | Things that stick into the path |
| `PathToolkit.thin(positions, minDistance)` | Indexes to keep and indexes to remove |

Options for `place`: `spacing`, `offset`, `sides` (`"left"`, `"right"`, `"both"` or `"alternate"`) and `margin`.

## Good to know

- Path distances are measured from above, so hills do not change the spacing. `thin` measures in 3D.
- `place` returns spots at the height of the path. Raycast down if your ground is uneven.
- `thin` compares every pair, so split very large groups (thousands) into areas first.

## Tests

`sh tests/run.sh` runs the tests with the [`luau`](https://github.com/luau-lang/luau/releases) command.
In Studio, run `require(spec)(require(PathToolkit))`.

## License

MIT
