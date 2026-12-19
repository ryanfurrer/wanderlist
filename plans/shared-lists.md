# Plan: shared and collaborative lists

Status: planned for later (decided 2026-12-18).

## Goal

Let a player share a list with other players, and let a group keep one list
together: anyone in it can add, edit and check off tasks, and everyone sees the
changes.

## Constraints

- **No internet.** Addons can't reach a server, so there is no cloud copy. Players
  only sync with each other, in game, while both are online. (A companion app
  outside the game could sync later, but that's out of scope here.)
- **Addon messages.** `C_ChatInfo.SendAddonMessage` reaches party, raid, guild or a
  whispered player. `BNSendGameData` reaches Battle.net friends across realms and
  factions. Messages are capped at 255 bytes and throttled, so lists have to be
  split into chunks and sent slowly. Check which of these exist and behave the
  same on Forever (interface 16001). The Midnight client limits addon messages in
  some situations, such as instances and combat.
- **SND has no messaging module.** Either write a small `Comm.lua` (prefix
  registration, chunking, throttling, reassembly) or vendor a small library.
  Check its license before vendoring it.
- **Task IDs collide.** `TaskStore` numbers tasks with `db.nextID`, so two players'
  task 5 are different tasks. Shared tasks need IDs that are unique across
  players, such as `<author Name-Realm>:<counter>`.

## Phases

1. **Share a copy (export and import).** Turn a list or section into a text
   string you can copy into Discord or a whisper. Importing it adds a new list.
   Nothing stays linked. This is cheap and works without anyone being online.
2. **Send to a player.** Same copy, sent over addon messages to a group member,
   guildmate or friend. They get a prompt to accept or decline it.
3. **Collaborative lists.** A shared list has an ID, a name, an owner and
   members. Edits sync live when members are online together, and catch up the
   next time they are.

## Approach for collaborative lists

- **Data.** Add `lists` to `WanderlistDB`. Each task belongs to a list, and the
  current personal tasks become the default list. Shared tasks record who added
  them and who completed them.
- **Merging (pure Lua, `Core/Sync.lua`).** Each field (text, place, done) keeps
  its last change, stamped with a Lamport clock plus the author as a tiebreak, so
  every member ends up with the same list whatever order the edits arrive in.
  Deletes leave a tombstone, which is pruned once every member has seen it or
  after a set number of days. Unit tests: random delivery orders converge, and
  stale edits never overwrite newer ones.
- **Sync.** When a member comes online, joins your group or whispers you, say
  "hello" with each shared list's ID and latest clock. The side that's behind
  asks for the changes since that clock.
- **Who can do what.** Only the owner invites and removes members. Any member
  can edit tasks (open question below).
- **UI.** A list switcher in the list window, a Share button, an invite dialog
  and a members panel. The popup shows shared tasks for the place you're in,
  with who added them. Follow the house style: no accent bars, native-looking
  controls.

## Security

Everything that arrives over addon messages is untrusted.

- Accept changes to a list only from its members. Accept invites only after the
  player clicks Accept. Never join anything automatically.
- Validate every incoming field with the same rules `TaskStore` uses, and cap
  text length, task count and list count.
- Rate-limit each sender and drop malformed or oversized messages.
- Never run received text as code (no `loadstring`).
- A task's place is public game data, but the shared list itself shows
  what the player plans to do. Warn about that once, the first time they share.

## Tests

- Unit tests for `Core/Sync.lua`: merging, tombstones, clock ordering, and
  rejecting edits from non-members.
- A smoke step with two simulated clients talking through a fake transport:
  invite, accept, edit on both sides, then converge.
- These offline tests don't prove the real addon message channels or their
  throttling. Test with two accounts in game.

## Open questions

- **What does "done" mean in a shared list?** One person finishes it for everyone
  (a shopping list), or each member checks it off for themselves (a group
  checklist)? This could be a per-list setting.
- Can every member edit, or can some members only view?
- Should a guild have a list that every member gets automatically?
- Do we need cross-faction sharing? Only Battle.net friends can do that.
- Should you be notified when someone else completes a task?
