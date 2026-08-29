--!strict
-- Stage -- the UI layer. Screens, layers, focus, theme and layout, all declared.
--
-- ⚠⚠ THE FOCUS STACK AND THE SUPPRESSION IT IMPLIES ARE ONE THING. A screen claiming input and an
-- input system being suppressed are the same event seen from two sides, and keeping them apart is
-- how a game ends up with exactly one line that writes the suppression flag and no idea who else
-- should have.
--
-- ⚠ Stage REPORTS what is suppressed; it does not reach into an input system. Who owns suppression
-- is the game's call, and on a predicted game it has to be a side both halves agree on.
--
-- ⚠ Layout is resolved as DATA -- a flat list of boxes -- so it is testable with a viewport and no
-- engine, and so a game can adapt to a phone by declaration rather than by branching.

local Stage = {}
Stage.__index = Stage

function Stage.new(config: any?): any
	local settings = config or {}
	return setmetatable({
		elements = {},
		layouts = {},
		screens = {},
		screenOrder = {},
		theme = {},
		breakpoints = settings.breakpoints or { phone = 600, tablet = 1024 },

		open = {},
		openOrder = {},

		-- Reused across layout resolves: a layout runs per screen per change, and a fresh list
		-- would allocate one table per element every time.
		boxes = {},

		counts = { opens = 0, closes = 0, layouts = 0, boxesLaid = 0, focusChanges = 0 },
	}, Stage)
end

--- Register an element kind. The game says what a `panel` or a `bar` IS; Stage only places them.
function Stage:element(kind: string, spec: any?): any
	if type(kind) ~= "string" or kind == "" then
		error("an element kind needs a name", 2)
	end
	if self.elements[kind] ~= nil then
		error(("element kind '%s' is already registered"):format(kind), 2)
	end
	self.elements[kind] = spec or {}
	return self
end

--- Register a layout strategy: how a container places its children.
function Stage:layout(name: string, fn: (container: any, children: { any }, box: any) -> ()): any
	if type(name) ~= "string" or name == "" then
		error("a layout needs a name", 2)
	end
	if type(fn) ~= "function" then
		error(("layout '%s' needs a function"):format(name), 2)
	end
	self.layouts[name] = fn
	return self
end

function Stage:tokens(tokens: { [string]: any }): any
	for key, value in tokens do
		self.theme[key] = value
	end
	return self
end

function Stage:token(name: string): any
	return self.theme[name]
end

--- Declare a screen.
---
--- ⚠ `focus` is one of: `none` (takes no input), `claims` (takes input but leaves lower screens
--- visible), `exclusive` (takes input and suppresses everything below).
local FOCUS = table.freeze({ none = true, claims = true, exclusive = true })

function Stage:screen(name: string, spec: any): any
	if type(name) ~= "string" or name == "" then
		error("a screen needs a name", 2)
	end
	if self.screens[name] ~= nil then
		error(("screen '%s' is already declared"):format(name), 2)
	end
	local row = spec or {}
	local focus = row.focus or "none"
	if not FOCUS[focus] then
		error(("screen '%s' has focus '%s', which is not none, claims or exclusive"):format(name, tostring(focus)), 2)
	end
	if type(row.order) ~= "number" then
		-- ⚠ Refused rather than defaulted. Two screens defaulting to the same order draw in table
		-- order, which is not an order at all -- and the bug is one screen occasionally on top.
		error(("screen '%s' has no display order"):format(name), 2)
	end
	for existing, other in self.screens do
		if other.order == row.order then
			error(("screen '%s' has order %d, which '%s' already has"):format(name, row.order, existing), 2)
		end
	end
	if row.tree ~= nil then
		local bad = self:_checkTree(name, row.tree)
		if bad then
			error(bad, 2)
		end
	end
	self.screens[name] = {
		order = row.order,
		focus = focus,
		suppresses = row.suppresses or {},
		tree = row.tree,
		adapt = row.adapt,
	}
	table.insert(self.screenOrder, name)
	table.sort(self.screenOrder, function(a, b)
		return self.screens[a].order < self.screens[b].order
	end)
	return self
end

function Stage:_checkTree(screen: string, node: any): string?
	if type(node) ~= "table" then
		return ("screen '%s' has a tree node that is not a table"):format(screen)
	end
	if node.kind ~= nil and self.elements[node.kind] == nil then
		return ("screen '%s' uses element kind '%s', which is not registered"):format(screen, tostring(node.kind))
	end
	if node.layout ~= nil and self.layouts[node.layout] == nil then
		return ("screen '%s' uses layout '%s', which is not registered"):format(screen, tostring(node.layout))
	end
	for _, child in (node.children or {}) do
		local bad = self:_checkTree(screen, child)
		if bad then
			return bad
		end
	end
	return nil
end

function Stage:show(name: string): any
	if self.screens[name] == nil then
		error(("screen '%s' is not declared"):format(name), 2)
	end
	if self.open[name] then
		return self
	end
	self.open[name] = true
	table.insert(self.openOrder, name)
	self.counts.opens += 1
	self.counts.focusChanges += 1
	return self
end

function Stage:hide(name: string): any
	if not self.open[name] then
		return self
	end
	self.open[name] = nil
	for index, other in self.openOrder do
		if other == name then
			table.remove(self.openOrder, index)
			break
		end
	end
	self.counts.closes += 1
	self.counts.focusChanges += 1
	return self
end

function Stage:isOpen(name: string): boolean
	return self.open[name] == true
end

--- The screen that currently holds input, or nil.
---
--- ⚠ The HIGHEST-ORDERED open screen that claims focus -- not the most recently opened. Opening a
--- low screen behind a menu must not steal the menu's input, and "most recent" would.
function Stage:focused(): string?
	local best: string? = nil
	local bestOrder = -math.huge
	for name in self.open do
		local row = self.screens[name]
		if row.focus ~= "none" and row.order > bestOrder then
			best = name
			bestOrder = row.order
		end
	end
	return best
end

--- What is suppressed right now, as a set.
---
--- ⚠⚠ ACCUMULATED FROM EVERY OPEN SCREEN, not taken from the focused one. Two screens can each
--- suppress something different, and reading only the top one silently un-suppresses whatever the
--- one below it had claimed.
---
--- ⚠ An `exclusive` screen additionally suppresses everything every LOWER screen declared, which is
--- what makes it exclusive rather than merely topmost.
function Stage:suppressed(into: { [string]: boolean }?): { [string]: boolean }
	local out = into or {}
	table.clear(out)
	local top = self:focused()
	local topOrder = if top then self.screens[top].order else -math.huge
	local exclusive = top ~= nil and self.screens[top].focus == "exclusive"
	for name in self.open do
		local row = self.screens[name]
		if exclusive and row.order > topOrder then
			continue
		end
		for _, what in row.suppresses do
			out[what] = true
		end
	end
	return out
end

--- Is a screen visible? ⚠ An `exclusive` screen hides nothing: it takes INPUT, not the picture.
--- Conflating the two is why a pause menu ends up hiding the health bar it was meant to sit over.
function Stage:visible(name: string): boolean
	return self.open[name] == true
end

--- The width band a viewport falls into, from the declared breakpoints.
function Stage:bandFor(width: number): string
	if width <= self.breakpoints.phone then
		return "phone"
	elseif width <= self.breakpoints.tablet then
		return "tablet"
	end
	return "desktop"
end

--- Resolve a screen's tree into a flat list of boxes for a viewport.
---
--- ⚠ A FLAT LIST, in draw order. A tree is how a person writes UI and the worst thing to walk every
--- frame, so the tree is flattened here and the caller only ever iterates.
function Stage:resolve(name: string, viewport: any, into: { any }?): { any }
	local row = self.screens[name]
	if row == nil then
		error(("screen '%s' is not declared"):format(name), 2)
	end
	local out = into or self.boxes
	table.clear(out)
	self.counts.layouts += 1
	if row.tree == nil then
		return out
	end

	-- ⚠ Adaptation is a DECLARATION, not a branch: a screen names what changes per band, and the
	-- band is looked up once here rather than tested at every element.
	local band = self:bandFor(viewport.width)
	local adapt = if row.adapt then row.adapt[band] else nil

	self:_place(row.tree, {
		x = viewport.x or 0,
		y = viewport.y or 0,
		width = viewport.width,
		height = viewport.height,
	}, out, adapt)
	return out
end

function Stage:_place(node: any, box: any, out: { any }, adapt: any?)
	local overrides = if adapt and node.id then adapt[node.id] else nil
	local size = (overrides and overrides.size) or node.size
	local anchor = (overrides and overrides.anchor) or node.anchor
	local hidden = overrides ~= nil and overrides.hidden == true

	local width = box.width
	local height = box.height
	if size then
		-- ⚠⚠ AN ABSENT SCALE IS ZERO, NOT ONE -- the engine's own `UDim2` convention. Defaulting it
		-- to one makes a bar written as `{ yOffset = 24 }` full-height, which is the opposite of
		-- what its author wrote and is invisible until something anchors to the bottom. A
		-- full-size element says `xScale = 1, yScale = 1`, and says it once.
		width = box.width * (size.xScale or 0) + (size.xOffset or 0)
		height = box.height * (size.yScale or 0) + (size.yOffset or 0)
	end

	local x = box.x
	local y = box.y
	if anchor then
		x += (box.width - width) * (anchor.x or 0)
		y += (box.height - height) * (anchor.y or 0)
	end

	local mine = { x = x, y = y, width = width, height = height, kind = node.kind, id = node.id, hidden = hidden }
	if node.kind ~= nil and not hidden then
		table.insert(out, mine)
		self.counts.boxesLaid += 1
	end

	local children = node.children
	if children == nil or hidden then
		return
	end
	local strategy = if node.layout then self.layouts[node.layout] else nil
	if strategy then
		strategy(node, children, mine)
	end
	for _, child in children do
		self:_place(child, if child.box then child.box else mine, out, adapt)
	end
end

function Stage:stats(): any
	local out = table.clone(self.counts)
	out.screens = #self.screenOrder
	out.openScreens = #self.openOrder
	return out
end

return Stage
