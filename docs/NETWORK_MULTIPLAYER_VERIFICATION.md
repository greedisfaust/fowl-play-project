# Local Multiplayer Verification — Current Title-Screen Flow

This checklist describes the production Main scene and title-screen Host/Join flow on the current V2 branch. It replaces older instructions that used the Apartment's Lobby Host / Join terminal as the primary session startup.

## Before testing

1. Pull the current `feature/day-end-performance-report-v2` branch.
2. Close all running Fowl Play instances.
3. Launch `fowl-play/project.godot` and press F5.
4. The title screen should appear before any player spawns.

## Host and join

1. In the first instance, choose **HOST GAME**.
2. Wait for **THE HOUSE IS OPEN**.
3. Confirm the displayed LAN IPv4 address and actual port. Default is 7777; host startup can select one of the next four ports if needed.
4. Use **COPY FIRST IP**. The copied value includes the selected port, for example `192.168.1.25:7778`.
5. In another instance, choose **JOIN GAME** and paste the address. Join accepts IPv4 with optional `:port`.
6. Host chooses **ENTER GAME**; the client enters after its network status becomes connected.
7. Verify both instances enter the Apartment and see each other exactly once.

## Multiplayer lifecycle checklist

- [ ] Host and client see the same player set and player identity colors.
- [ ] Both peers can move; remote movement is visible and smooth.
- [ ] Client can interact with lobby devices and player identity selection replicates.
- [ ] A client disconnect removes that player's model on the remaining peers.
- [ ] A player who disconnects while carrying/being carried does not leave the remaining session in a broken state.
- [ ] Host departure returns remaining clients to offline/local Apartment play.
- [ ] A client can rejoin a newly hosted session without duplicate player nodes.
- [ ] A fifth instance is rejected; maximum capacity is four players.
- [ ] No stale session or immediate false "SESSION ENDED" screen appears during Host startup.

## Run-flow multiplayer checklist

- [ ] Start a fresh run by gathering all players in the Apartment elevator and pressing DEPART.
- [ ] Departure is rejected if the actor or any expected peer is outside.
- [ ] Carried players count toward elevator occupancy; transition preparation drops carry and waits for recovery.
- [ ] All peers transition to Casino together.
- [ ] Casino timer starts only after the first player exits the destination elevator.
- [ ] Shared wallet, quota, timer and daily game selection agree on all peers.
- [ ] Quota unlocks early departure; falling below quota relocks it.
- [ ] At deadline, all players are gathered and returned; the daily report is shown to all peers.
- [ ] Repeat Apartment Rest → Casino for another day.
- [ ] Check Day 10 success, first-failure replay, and final failure paths separately.

## Host/network diagnostics

If the DebugHub console is available, useful commands include:
- `net_status` — local connection status, port and peer list.
- `identity_status` — identity roster.
- `net_disconnect` — leave the current local session.
- `run_status` — run/day/phase and wallet snapshot.
- `casino_day_status` — inspect day state if registered by the current build.

For an ENet host-bind error, capture the exact Output line. Host tries the configured port and the next four ports; repeated failure should be investigated as an OS/network binding issue rather than hidden by the title UI.

## Evidence

Record each item as **PASS**, **FAIL**, or **NOT RUN**, and note which instance produced the error. A code trace or single-player test is not a substitute for a real multi-process ENet check. The project owner reports current Host/Join and disconnect recovery working, but this checklist must be rerun for a fresh release candidate.
