# RAGE1 In-Game Events System

How to write the rules for the events, and the list of events, are in the
[manual](../manual/11-RULES.md#events). This document says why they exist and
how they work inside.

There was a need to be able to run some actions in response to certain
events during the game. These could have been implemented as FLOW rules to
be run during GAME_LOOP, but this had two big cons:

- First, there was not a global table, so these events needed to be
  configured on each screen they had to be run. This is inefficient with
  regards to memory usage, since the same data would be repeated in several
  screens.

- And second, running them in GAME_LOOP is inefficient performance-wise,
  since all these rules would be run in every game loop. This does not scale
  to a big number of rules and heavily affects game performance.

To solve these problems, the event system has the following characteristics:

- It is global, that is, you configure it once for all the game screens
  (solving the first problem)

- It is run exclusively when there are events available to be processed: the
  game loop only runs this table if the `game_state.game_events` field is
  not zero.  This means that most of the time this rule table is not being
  executed and thus has no impact in game performance (solving the second
  problem)

- As a bonus, it is implemented as a special FLOW table, so it is configured
  using FLOW rule syntax and we can reuse all the checks and actions
  available for writing FLOW rules.

As a first use, and a way of testing the system, all in-game sounds were
migrated to it, so the game author chooses them.

## Inside

- An event is a bit of `game_state.game_events`. The engine sets it with
  `SET_GAME_EVENT()` where the thing happens: `hero.c`, `collision.c` and
  `bullet.c`.

- DATAGEN puts the rules with `WHEN GAME_EVENT` in `game_events_rule_table`,
  always in the home dataset, since they can run with any screen. They have
  no `SCREEN`. The events in the `WHEN` become the first check of the rule, a
  `GAME_EVENT_HAPPENED` with their names joined with `|`; with `ANY` there is
  no such check (#543). So the engine has no code of its own for them.

- `check_game_event_rules()` runs that table, near the end of each turn of the
  game loop, after the rules of the screen.

- All the bits are cleared at the start of each turn. The rules of a screen
  run before the things of that turn happen, so `GAME_EVENT_HAPPENED` can only
  be true in the rules with `WHEN GAME_EVENT`. In the rules of a screen it is an error
  of DATAGEN, that names the file and the line (#539). Only the bits `0x40` and
  `0x80` are accepted there: the engine does not use them, so a function of the
  game can have set one in an earlier rule of the same turn. If the engine
  starts to use one, change `check_flow_rule_events_are_seen()` in
  `lib/RAGE/Datagen/FlowRules.pm` too.
