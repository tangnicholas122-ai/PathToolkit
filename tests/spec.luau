--!nocheck
-- Returns a function so the same tests run from the command line and inside Studio:
--   require(path.to.spec)(require(path.to.PathToolkit))
return function(PathToolkit)
	local passed, failed = 0, 0
	local function test(name, run)
		local ok, message = pcall(run)
		if ok then
			passed += 1
		else
			failed += 1
			print("FAIL  " .. name .. "\n      " .. tostring(message))
		end
	end
	local function near(a, b, slack)
		if math.abs(a - b) > (slack or 1e-3) then
			error(`expected {b}, got {a}`, 2)
		end
	end
	local function at(v, x, y, z)
		near(v.X, x)
		near(v.Y, y)
		near(v.Z, z)
	end
	local V = Vector3.new
	local corner = PathToolkit.new({ V(0, 0, 0), V(100, 10, 0), V(100, 10, 100) })

	test("length is measured from above", function()
		near(corner:getLength(), 200)
	end)
	test("repeated points are skipped", function()
		near(PathToolkit.new({ V(0, 0, 0), V(0, 5, 0), V(10, 0, 0), V(10, 0, 0) }):getLength(), 10)
	end)
	test("too few points is an error", function()
		for _, points in { {}, { V(1, 1, 1) }, { V(1, 1, 1), V(1, 9, 1) } } do
			assert(not pcall(PathToolkit.new, points))
		end
	end)
	test("pointAt blends position and height", function()
		local p, d = corner:pointAt(50)
		at(p, 50, 5, 0)
		at(d, 1, 0, 0)
		p, d = corner:pointAt(150)
		at(p, 100, 10, 50)
		at(d, 0, 0, 1)
	end)
	test("pointAt stays on the path", function()
		at(corner:pointAt(-20), 0, 0, 0)
		at(corner:pointAt(999), 100, 10, 100)
	end)
	test("getNearest reports distance, side and height", function()
		local n = corner:getNearest(V(50, 25, 8))
		near(n.distance, 8)
		near(n.along, 50)
		near(n.height, 20)
		assert(n.side == "right") -- heading +X, +Z is on the right
		assert(corner:getNearest(V(50, 0, -8)).side == "left")
	end)
	test("getNearest past the end uses the end point", function()
		local n = corner:getNearest(V(100, 10, 130))
		near(n.distance, 30)
		near(n.along, 200)
	end)
	test("resample is even and keeps both ends", function()
		local points = corner:resample(30)
		at(points[1], 0, 0, 0)
		at(points[#points], 100, 10, 100)
		assert(#points == 8)
	end)
	test("place alternates at the right spacing and offset", function()
		local spots = PathToolkit.new({ V(0, 0, 0), V(100, 0, 0) }):place({ spacing = 20, offset = 6 })
		assert(#spots == 5, #spots)
		for i, spot in spots do
			near(spot.along, 10 + (i - 1) * 20)
			near(math.abs(spot.position.Z), 6)
			assert(spot.side == (if i % 2 == 1 then "left" else "right"))
		end
	end)
	test("place side matches getNearest side", function()
		for _, side in { "left", "right" } do
			for _, spot in corner:place({ spacing = 25, offset = 5, sides = side, margin = 10 }) do
				assert(corner:getNearest(spot.position).side == spot.side)
			end
		end
	end)
	test("place on both sides gives pairs", function()
		local path = PathToolkit.new({ V(0, 0, 0), V(100, 0, 0) })
		assert(#path:place({ spacing = 50, offset = 5, sides = "both" }) == 4)
	end)
	test("place never lands on the path in a hairpin", function()
		local hairpin = PathToolkit.new({ V(0, 0, 0), V(100, 0, 0), V(100, 0, 12), V(0, 0, 12) })
		local spots = hairpin:place({ spacing = 10, offset = 10, sides = "right" })
		assert(#spots > 0)
		for _, spot in spots do
			assert(hairpin:getNearest(spot.position).distance >= 9 - 1e-3)
		end
	end)
	test("place on a path shorter than the margins is empty", function()
		assert(#PathToolkit.new({ V(0, 0, 0), V(5, 0, 0) }):place({ spacing = 50, offset = 5 }) == 0)
	end)
	test("getBlockers finds overlaps and ignores other levels", function()
		local found = corner:getBlockers({
			{ position = V(50, 5, 8), radius = 4 }, -- 2 studs in
			{ position = V(50, 5, 30), radius = 4 }, -- clear
			{ position = V(50, 90, 0), radius = 4 }, -- far overhead
		}, 6, 20)
		assert(#found == 1 and found[1].index == 1)
		near(found[1].overlap, 2)
	end)
	test("thin keeps the minimum distance and wastes no room", function()
		local random = Random and Random.new(4)
		local seed = 4
		local function roll()
			if random then
				return random:NextNumber() * 200
			end
			seed = (seed * 16807) % 2147483647
			return seed / 2147483647 * 200
		end
		for _, size in { 60, 120, 200, 300, 400, 500 } do
			local positions = {}
			for i = 1, size do
				positions[i] = V(roll(), 0, roll())
			end
			local keep, remove = PathToolkit.thin(positions, 20)
			assert(#keep + #remove == size and #remove > 0)
			local function gap(i, j)
				local a, b = positions[i], positions[j]
				return math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2)
			end
			for a = 1, #keep do
				for b = a + 1, #keep do
					assert(gap(keep[a], keep[b]) >= 20)
				end
			end
			for _, i in remove do
				local blocked = false
				for _, j in keep do
					blocked = blocked or gap(i, j) < 20
				end
				assert(blocked, "removed one that would have fit")
			end
		end
	end)
	test("thin leaves a spread-out or empty group alone", function()
		local keep, remove = PathToolkit.thin({ V(0, 0, 0), V(50, 0, 0) }, 20)
		assert(#keep == 2 and #remove == 0)
		assert(#PathToolkit.thin({}, 20) == 0)
	end)
	test("bad numbers are errors", function()
		for _, bad in { 0, -5, 0 / 0, math.huge } do
			assert(not pcall(corner.resample, corner, bad))
			assert(not pcall(PathToolkit.thin, {}, bad))
			assert(not pcall(corner.place, corner, { spacing = bad, offset = 5 }))
		end
	end)

	print(`{passed} passed, {failed} failed`)
	return failed == 0
end
