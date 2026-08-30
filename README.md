# stage

**Screens: what is open, what holds input, and where everything lands on this viewport.**

You declare screens with a draw order, a focus behaviour and a tree of elements. Stage tells you
which screen holds input and what that suppresses, and resolves a screen against a viewport into a
flat list of boxes — the same declaration laying out for a desktop and a phone.

```lua
local Stage = require(path.to.Stage)

local stage = Stage.new({ breakpoints = { phone = 600, tablet = 1024 } })

stage:element("panel")
stage:element("bar")
stage:layout("column", function(container, children, box)
    local each = box.height / #children
    for i, child in children do
        child.box = { x = box.x, y = box.y + (i - 1) * each, width = box.width, height = each }
    end
end)

stage:screen("hud", {
    order = 10,
    focus = "none",
    tree = {
        id = "root", kind = "panel", size = { xScale = 1, yScale = 1 },
        children = {
            { id = "pool", kind = "bar", size = { xScale = 0.3, yOffset = 24 },
              anchor = { x = 0, y = 1 } },
        },
    },
    adapt = {
        phone = { pool = { size = { xScale = 0.8, yOffset = 40 }, anchor = { x = 0.5, y = 1 } } },
    },
})

stage:screen("menu", {
    order = 100, focus = "exclusive", suppresses = { "movement", "combat" },
})

stage:show("hud")
stage:show("menu")

stage:focused()        --> "menu"
stage:suppressed()     --> { movement = true, combat = true }
stage:visible("hud")   --> true, because exclusive takes input, not the picture

for _, box in stage:resolve("hud", { width = 390, height = 844 }) do
    -- box.id, box.kind, box.x, box.y, box.width, box.height
end
```

- **Focus is the highest-ordered open claimant, not the most recent** — opening something low behind
  a menu must not steal the menu's input.
- **Suppression accumulates across every open screen**, not just the focused one, because two screens
  can each suppress something different.
- **`exclusive` takes input, not the picture** — the hud stays visible under a pause menu.
- **Layout resolves to a flat list in draw order** — a tree is how a person writes UI and the worst
  thing to walk every frame.
- **An absent scale is zero, matching `UDim2`** — a bar written as `{ yOffset = 24 }` is 24 pixels
  tall, not full height.
- **Adaptation is a declaration, not a branch** — one screen, an `adapt` table per band, and the band
  is looked up once per resolve rather than tested at every element.
- **Element kinds and layouts are yours** — Stage places boxes and never learns what a health bar is.

`docs/Spec.md` is the build spec the implementation is held to.

## Install

```toml
[dependencies]
Stage = "awakesl/stage@0.1.0"
```

## Development

```
lune run scripts/headless      # the suite
selene src test scripts        # lint
```
