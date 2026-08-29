# Stage — specification

The UI layer: screens, layers, focus, theme and layout, all declared.

## Focus and suppression are one thing

A screen claiming input and an input system being suppressed are **the same event seen from two
sides**. Keeping them apart is how a game ends up with exactly one line that writes the suppression
flag and no idea who else should have.

⚠ Stage **reports** what is suppressed; it does not reach into an input system. Who owns suppression
is the game's call — and on a predicted game it has to be a side both halves agree on, because a
purely client-local write moves the disagreement to the client/server boundary instead of removing
it.

Three focus modes:

| | |
|---|---|
| `none` | takes no input |
| `claims` | takes input, leaves lower screens alone |
| `exclusive` | takes input and suppresses everything below |

⚠⚠ **`exclusive` hides nothing.** It takes INPUT, not the picture. Conflating the two is why a pause
menu ends up hiding the health bar it was meant to sit over.

⚠ **Focus is the highest-ordered open claimant, not the most recent.** Opening something low behind
a menu must not steal the menu's input, and "most recently opened" would.

⚠ **Suppression accumulates across every open screen**, not just the focused one — two screens can
each suppress something different, and reading only the top one silently un-suppresses what the one
below had claimed.

## Layout is data

`stage:resolve(screen, viewport)` returns a **flat list of boxes** in draw order. A tree is how a
person writes UI and the worst thing to walk every frame, so the tree is flattened once and the
caller only ever iterates.

⚠⚠ **An absent scale is ZERO, matching `UDim2`.** A bar written as `{ yOffset = 24 }` is 24 pixels
tall, not full height. Defaulting to one is the mistake that stays invisible until something anchors
to the bottom.

## Mobile is a declaration, not a branch

```lua
adapt = {
    phone = {
        pool = { size = { xScale = 0.8, yOffset = 40 }, anchor = { x = 0.5, y = 1 } },
        compass = { hidden = true },
    },
}
```

One screen, resolved against a viewport, produces the desktop layout or the phone one. The band
comes from declared breakpoints and is looked up **once per resolve** rather than tested at every
element.

⚠ Safe areas are the engine's: `ScreenGui.ScreenInsets` with `DeviceSafeInsets`, and
`GuiService:GetGuiInset()`. Stage takes a viewport and does not guess at one.

## What it refuses

| refused | because |
|---|---|
| a screen with no order | two defaulting to the same order draw in table order, which is not an order |
| two screens at one order | the same, made explicit |
| an unknown focus mode | it would silently behave as `none` |
| a tree using an unregistered element kind or layout | including deep in the tree, which is the one nobody spots |
| registering an element kind twice | the second would shadow the first invisibly |

## Element kinds and layouts are the game's

Stage places boxes. What a `panel` or a `bar` *is*, and what a `column` *does*, are registered by
the game — so the UI vocabulary belongs to the game and Stage never learns what a health bar is.
