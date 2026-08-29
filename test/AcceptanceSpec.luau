--!strict
-- THE ACCEPTANCE CASE: a HUD plus a menu that takes focus, laid out for desktop and phone from ONE
-- declaration.

local Stage = require("../src")

local function build(): any
	local s = Stage.new({ breakpoints = { phone = 600, tablet = 1024 } })

	s:element("panel")
	s:element("bar")
	s:element("button")

	-- A layout strategy: stack children down the container. The game supplies it; Stage places.
	s:layout("column", function(_container: any, children: { any }, box: any)
		local each = box.height / math.max(#children, 1)
		for index, child in children do
			child.box = { x = box.x, y = box.y + (index - 1) * each, width = box.width, height = each }
		end
	end)

	s:tokens({ accent = "gold", pad = 8 })

	s:screen("hud", {
		order = 10,
		focus = "none",
		tree = {
			id = "hudRoot",
			kind = "panel",
			size = { xScale = 1, yScale = 1 },
			children = {
				{ id = "pool", kind = "bar", size = { xScale = 0.3, yOffset = 24 }, anchor = { x = 0, y = 1 } },
				{ id = "compass", kind = "bar", size = { xScale = 0.4, yOffset = 16 }, anchor = { x = 0.5, y = 0 } },
			},
		},
		-- ⚠ One declaration, adapted per band rather than branched.
		adapt = {
			phone = {
				pool = { size = { xScale = 0.8, yOffset = 40 }, anchor = { x = 0.5, y = 1 } },
				compass = { hidden = true },
			},
		},
	})

	s:screen("menu", {
		order = 100,
		focus = "exclusive",
		suppresses = { "movement", "combat" },
		tree = {
			id = "menuRoot",
			kind = "panel",
			layout = "column",
			size = { xScale = 0.5, yScale = 0.7 },
			anchor = { x = 0.5, y = 0.5 },
			children = {
				{ id = "resume", kind = "button" },
				{ id = "settings", kind = "button" },
				{ id = "quit", kind = "button" },
			},
		},
	})

	s:screen("notice", { order = 50, focus = "none", suppresses = {} })
	return s
end

return function(t: any)
	local s = build()

	-- ① THE HUD, ON DESKTOP AND ON A PHONE, FROM ONE DECLARATION.
	s:show("hud")
	local desktop = s:resolve("hud", { width = 1920, height = 1080 })
	local byId: { [string]: any } = {}
	for _, box in desktop do
		byId[box.id] = box
	end
	t.eq(#desktop, 3, "the hud lays out its root and both children on desktop")
	t.eq(byId.pool.width, 1920 * 0.3, "the pool bar takes 30% of the width")
	t.eq(byId.pool.y, 1080 - 24, "and sits at the bottom, by anchor rather than by arithmetic at the call site")
	t.ok(byId.compass ~= nil, "the compass is present on desktop")

	local phone = s:resolve("hud", { width = 400, height = 800 })
	local phoneById: { [string]: any } = {}
	for _, box in phone do
		phoneById[box.id] = box
	end
	t.eq(s:bandFor(400), "phone", "a narrow viewport is a phone")
	t.eq(phoneById.pool.width, 400 * 0.8, "the pool bar is wider in proportion on a phone")
	t.eq(phoneById.pool.x, (400 - 320) * 0.5, "and centred, because the phone band said so")
	t.eq(phoneById.compass, nil, "and the compass is hidden entirely -- by declaration, not by a branch")
	t.eq(#phone, 2, "so the phone lays out one box fewer")

	-- ⚠ THE DECLARATION DID NOT CHANGE. The same screen produced both.
	t.eq(s:bandFor(1920), "desktop", "and a wide one is desktop")
	t.eq(s:bandFor(900), "tablet", "with a band in between")

	-- ② THE MENU TAKES FOCUS, AND THE HUD STAYS VISIBLE.
	t.eq(s:focused(), nil, "a hud that claims no focus leaves nobody holding input")
	s:show("menu")
	t.eq(s:focused(), "menu", "the menu takes focus when it opens")
	t.ok(s:visible("hud"), "and the hud is STILL VISIBLE -- exclusive takes input, not the picture")

	local suppressed = s:suppressed()
	t.ok(suppressed.movement, "movement is suppressed")
	t.ok(suppressed.combat, "and combat")
	t.ok(not suppressed.view, "but not what the menu never claimed")

	s:hide("menu")
	t.eq(s:focused(), nil, "closing it hands focus back")
	local after = s:suppressed()
	t.eq(next(after), nil, "and suppresses nothing at all")

	-- ③ FOCUS IS THE HIGHEST OPEN CLAIMANT, NOT THE MOST RECENT. Opening something low behind a
	-- menu must not steal the menu's input, and "most recently opened" would.
	local order = build()
	order:screen("wheel", { order = 20, focus = "claims", suppresses = { "kit" } })
	order:show("menu")
	order:show("wheel")
	t.eq(order:focused(), "menu", "a screen opened later but ordered lower does not steal focus")

	-- ④ SUPPRESSION ACCUMULATES ACROSS OPEN SCREENS rather than being read off the top one --
	-- otherwise the lower screen's claim is silently dropped.
	local both = Stage.new()
	both:screen("a", { order = 1, focus = "claims", suppresses = { "movement" } })
	both:screen("b", { order = 2, focus = "claims", suppresses = { "combat" } })
	both:show("a")
	both:show("b")
	local stacked = both:suppressed()
	t.ok(stacked.movement, "the lower screen's suppression survives")
	t.ok(stacked.combat, "alongside the upper one's")

	-- ⚠ But an EXCLUSIVE screen suppresses everything below it, which is what makes it exclusive
	-- rather than merely topmost.
	local exclusive = Stage.new()
	exclusive:screen("low", { order = 1, focus = "claims", suppresses = { "movement" } })
	exclusive:screen("high", { order = 2, focus = "exclusive", suppresses = { "combat" } })
	exclusive:screen("above", { order = 3, focus = "none", suppresses = { "view" } })
	exclusive:show("low")
	exclusive:show("high")
	exclusive:show("above")
	local under = exclusive:suppressed()
	t.ok(under.movement, "an exclusive screen keeps what is below it suppressed")
	t.ok(under.combat, "and its own")
	t.ok(not under.view, "while a screen ABOVE it is not folded in")

	-- ⑤ A LAYOUT STRATEGY IS THE GAME'S. The column stacked three buttons without Stage knowing
	-- what a column is.
	s:show("menu")
	local menu = s:resolve("menu", { width = 1000, height = 1000 })
	local buttons: { any } = {}
	for _, box in menu do
		if box.kind == "button" then
			table.insert(buttons, box)
		end
	end
	t.eq(#buttons, 3, "three buttons are laid out")
	t.ok(buttons[2].y > buttons[1].y, "stacked downward")
	t.ok(buttons[3].y > buttons[2].y, "in order")
	t.eq(buttons[1].height, (1000 * 0.7) / 3, "each taking a third of the panel")

	-- The theme is data a caller reads, not something Stage interprets.
	t.eq(s:token("accent"), "gold", "a theme token is readable")
	t.eq(s:token("missing"), nil, "and an unset one is simply absent")
end
