--!strict
local Stage = require("../src")

local function fresh(): any
	local s = Stage.new()
	s:element("panel")
	s:layout("column", function() end)
	return s
end

return function(t: any)
	t.err(function()
		fresh():screen("a", { focus = "none" })
	end, "no display order", "a screen with no order is refused")

	-- ⚠ Two screens at the same order would draw in table order, which is not an order at all, and
	-- the bug is one screen occasionally on top.
	t.err(function()
		local s = fresh()
		s:screen("a", { order = 1 })
		s:screen("b", { order = 1 })
	end, "already has", "two screens at the same order are refused")

	t.err(function()
		fresh():screen("a", { order = 1, focus = "sometimes" })
	end, "not none, claims or exclusive", "an unknown focus mode is refused")

	t.err(function()
		local s = fresh()
		s:screen("a", { order = 1 })
		s:screen("a", { order = 2 })
	end, "already declared", "a duplicate screen is refused")

	t.err(function()
		fresh():screen("a", { order = 1, tree = { kind = "ghost" } })
	end, "not registered", "a tree using an unregistered element kind is refused")

	t.err(function()
		fresh():screen("a", { order = 1, tree = { kind = "panel", layout = "ghost" } })
	end, "not registered", "a tree using an unregistered layout is refused")

	-- ⚠ Nested, not just at the root: a bad kind three levels down is the one nobody spots.
	t.err(function()
		fresh():screen("a", {
			order = 1,
			tree = { kind = "panel", children = { { kind = "panel", children = { { kind = "ghost" } } } } },
		})
	end, "not registered", "a bad element kind deep in the tree is refused too")

	t.err(function()
		local s = fresh()
		s:element("panel")
	end, "already registered", "registering an element kind twice is refused")

	t.err(function()
		fresh():layout("bad", nil :: any)
	end, "needs a function", "a layout with no function is refused")

	t.err(function()
		fresh():show("ghost")
	end, "not declared", "showing an undeclared screen is refused")

	t.err(function()
		fresh():resolve("ghost", { width = 100, height = 100 })
	end, "not declared", "resolving an undeclared screen is refused")

	-- Hiding something that is not open is a no-op rather than an error: a caller closing a screen
	-- twice is common and harmless, and throwing would make cleanup paths defensive for nothing.
	local quiet = fresh()
	quiet:screen("a", { order = 1 })
	quiet:hide("a")
	t.ok(not quiet:isOpen("a"), "hiding a closed screen is harmless")
	quiet:show("a")
	quiet:show("a")
	t.eq(quiet:stats().openScreens, 1, "showing twice opens it once")
	quiet:hide("a")
	t.eq(quiet:stats().openScreens, 0, "and one hide closes it")

	-- A screen with no tree resolves to nothing rather than erroring: plenty of screens are pure
	-- state with their contents built elsewhere.
	local treeless = fresh()
	treeless:screen("bare", { order = 1 })
	t.eq(#treeless:resolve("bare", { width = 100, height = 100 }), 0, "a treeless screen lays out nothing")

	-- A node with no `kind` is a container: it places its children and draws nothing itself.
	local container = fresh()
	container:screen("c", {
		order = 1,
		tree = { id = "group", children = { { id = "one", kind = "panel" }, { id = "two", kind = "panel" } } },
	})
	local boxes = container:resolve("c", { width = 100, height = 100 })
	t.eq(#boxes, 2, "a kindless node draws nothing but still places its children")
	t.eq(boxes[1].id, "one", "in declaration order")

	-- ⚠ AN ABSENT SCALE IS ZERO, matching UDim2. A bar with only an offset is that many pixels
	-- tall, not full height -- the mistake that is invisible until something anchors to the bottom.
	local implicit = fresh()
	implicit:screen("i", { order = 1, tree = { id = "bar", kind = "panel", size = { xScale = 0.3, yOffset = 24 } } })
	local bar = implicit:resolve("i", { width = 1000, height = 800 })[1]
	t.eq(bar.height, 24, "an absent yScale is zero, so the bar is 24 pixels tall")
	t.eq(bar.width, 300, "while the given xScale still applies")

	-- Sizes are scale plus offset, the way the engine expresses them.
	local sized = fresh()
	sized:screen("s", {
		order = 1,
		tree = { id = "r", kind = "panel", size = { xScale = 0.5, xOffset = 20, yScale = 0.25 } },
	})
	local box = sized:resolve("s", { width = 200, height = 400 })[1]
	t.eq(box.width, 200 * 0.5 + 20, "width is scale plus offset")
	t.eq(box.height, 400 * 0.25, "and height likewise")

	-- The output list is reusable, so a per-change resolve need not allocate.
	local mine: { any } = {}
	sized:resolve("s", { width = 200, height = 400 }, mine)
	t.eq(#mine, 1, "a supplied list is filled")
	sized:resolve("s", { width = 200, height = 400 }, mine)
	t.eq(#mine, 1, "and cleared before refilling rather than appended to")

	-- Bands, at their exact edges.
	local bands = Stage.new({ breakpoints = { phone = 600, tablet = 1024 } })
	t.eq(bands:bandFor(600), "phone", "the phone breakpoint is inclusive")
	t.eq(bands:bandFor(601), "tablet", "one pixel past it is a tablet")
	t.eq(bands:bandFor(1024), "tablet", "the tablet breakpoint is inclusive too")
	t.eq(bands:bandFor(1025), "desktop", "and past it is desktop")
end
