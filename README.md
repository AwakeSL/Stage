# Stage

The UI — every screen and menu: how they open, stack, get styled, and take input while they are up.

## What it owns

A **screen** is one top-level layer. Stage owns the registry of them, mounting and naming, display
order, theme tokens, the cursor, hiding Roblox's own CoreGui elements, guarding the reset button, and
**focus** — which screen currently holds input, and what that suppresses.

## What the game keeps

Which screens exist, what is on them, and what they mean.

## ⚠ It overlaps Nerve at suppression

A screen claiming input and an input system being suppressed are the same event seen from two sides,
and the usual outcome is exactly one line writing the suppression flag. That line is also the
cause of a live bug: a UI claim disables the context on the client, the client predicts a stop, and
the server goes on resolving movement from the action it still holds.

**So whoever owns focus claims and whoever owns suppression have to agree**, and the agreement has to
be authoritative rather than a client-local property write. Design the seam with Nerve, not after it.

## Built standalone

Written against its own harness and adopted second. Moving a game's code into a package
carries that game's assumptions with it, so nothing here was lifted from one.
