# BidMaster

A real-time multiplayer bidding game built with Elixir and Phoenix — a **learn-by-building** project to explore how elegantly Elixir/OTP handles stateful, distributed systems.

---

## Why This Exists

Elixir is often praised for making distributed, concurrent systems feel simple. The best way to internalize that claim is to build something that would be painful in other stacks: a multi-room, stateful game where every room is a live process, clients connect over WebSockets, and the whole thing runs across multiple nodes without a shared database or external cache.

BidMaster is that experiment. The backend is intentionally minimal — no UI, no auth, no persistence. The point is to see how much you get for free from the BEAM.

---

## The Game

Four players join a room and compete across up to **5 rounds** to win a bid.

Each round lasts **60 seconds**. When the timer fires, the server resolves the round:

- The top bidder wins immediately if their bid meets the **multiplier threshold** for that round
- Otherwise the game continues to the next round with a lower threshold
- If no one has won by round 5, the highest bidder wins outright (or no one wins if all bids are zero)

| Round | Multiplier |
|-------|------------|
| 1     | 2.0×       |
| 2     | 1.75×      |
| 3     | 1.5×       |
| 4     | 1.25×      |
| 5     | 1.0× (final) |

**Round resolution rule**: `top_bid >= second_bid * multiplier` → game ends, top bidder wins.

Each player can only bid once per round. Bids cannot be changed after submission.

---

## Design

### One Process Per Room

The central insight: each game room is a `GenServer`. Player joins, bids, and round ticks are all messages sent to that process. State lives in memory — no database, no locking, no race conditions.

```
Bid.Games.create_and_start_room/0
  └─ generates a unique 8-digit room ID
  └─ starts Bid.Room (GenServer) under Horde.DynamicSupervisor
       └─ registered in Horde.Registry as {:room, room_id}
```

The `Bid.Room.State` struct is a plain Elixir struct — pure data, pure functions. `Bid.Room` is the process boundary that holds that state and drives transitions.

```elixir
# State machine transitions
:join   → {:ok, state} | {:game_start, state} | {:already_in, state} | {:error, reason}
:bid    → state (silently ignored if already bid or game ended)
:tick   → {:next_round, state} | {:endgame, state}
```

### Channels as the Transport Layer

Clients communicate over Phoenix Channels (WebSocket). Two channels:

- **`lobby:global`** — shared lobby where any client can create a room
- **`room:<id>`** — per-room channel; joining this channel also joins the game process

The channel is thin: it validates the incoming message, calls into the game process, and lets the GenServer broadcast back to all subscribers via `Phoenix.PubSub`.

```
Client (wscat)
  │  phx_join "room:abc123"
  ▼
BidMasterWeb.RoomChannel
  │  Bid.Room.join(room_id, user_id)
  ▼
Bid.Room (GenServer)
  │  State.join(user_id, state)
  │  BidMasterWeb.Endpoint.broadcast!("room:abc123", "game_start", new_state)
  ▼
All subscribers on "room:abc123"
```

### Broadcast Events

| Event          | Trigger                                     |
|----------------|---------------------------------------------|
| `room_state`   | A player joins (< 4 players)                |
| `game_start`   | 4th player joins, game begins               |
| `next_round`   | Round timer fires, no winner yet            |
| `winner_found` | A winner is determined, GenServer stops     |

---

## Distributed Deployment

### The Problem

In a clustered deployment, a `room:abc123` process might start on **node A**, but the next client request might hit **node B**. Standard OTP `Registry` is node-local — it won't find a process registered on a different node.

### The Solution: Horde

[Horde](https://github.com/derekkraan/horde) provides a distributed `Registry` and `DynamicSupervisor` built on CRDT-based state. Every node shares the same view of which processes exist and where they live.

```elixir
# application.ex
{Horde.Registry, [name: Bid.HordeRegistry, keys: :unique, members: :auto]},
{Horde.DynamicSupervisor, [name: Bid.HordeSupervisor, strategy: :one_for_one, members: :auto]},
```

`members: :auto` tells Horde to automatically include any node that joins the Erlang cluster.

Process lookup uses a `via` tuple — the same pattern as local `Registry`, but cluster-aware:

```elixir
def via(room_id) do
  {:via, Horde.Registry, {Bid.HordeRegistry, {:room, room_id}}}
end
```

A `GenServer.call(via(room_id), ...)` from any node will route to wherever that room process is actually running.

### Node Discovery: DNSCluster

Nodes need to find each other to form an Erlang cluster. BidMaster uses [`dns_cluster`](https://github.com/phoenixframework/dns_cluster): it periodically resolves a DNS name and connects to every IP returned.

```elixir
# application.ex
{DNSCluster, query: Application.get_env(:bid_master, :dns_cluster_query) || :ignore},
```

```elixir
# runtime.exs
config :bid_master, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")
```

In a container orchestration environment (Kubernetes, Fly.io, Nomad), set `DNS_CLUSTER_QUERY` to a headless service DNS name that resolves to all pod IPs. The nodes connect automatically, Horde syncs its distributed state, and the cluster is ready — no service mesh, no Redis, no external coordinator.

```
DNS_CLUSTER_QUERY=bid-master.internal

bid-master.internal → [10.0.0.1, 10.0.0.2, 10.0.0.3]
                            │            │            │
                         node@A       node@B       node@C
                            └────────────┴────────────┘
                                  Erlang cluster
                                  Horde synced state
```

### What Happens When a Node Goes Down

Because rooms use `restart: :transient`, a room process that exits normally (game over) is not restarted. If a node crashes mid-game, Horde will restart those transient processes on a surviving node — the in-memory state is lost, but the room process comes back. For a learning project, this is an acceptable trade-off and a natural segue into exploring persistence strategies (ETS snapshots, event sourcing, etc.).

---

## Running Locally

```bash
mix setup
mix phx.server
```

The server listens on `ws://localhost:4000`.

---

## Testing with wscat

Install wscat:

```bash
npm install -g wscat
```

Open a connection:

```bash
wscat -c "ws://localhost:4000/socket/websocket?vsn=2.0.0"
```

Phoenix Channel messages follow the format:

```
[join_ref, ref, topic, event, payload]
```

### Full game walkthrough

**Step 1 — Join the lobby and create a room**

```json
[null, "1", "lobby:global", "phx_join", {"user_id": "user_1"}]
```

```json
[null, "2", "lobby:global", "start_room", {}]
```

The server replies with the new room ID:

```json
[null, "2", "lobby:global", "phx_reply", {"status": "ok", "response": {"room_id": "96848327"}}]
```

**Step 2 — Four players join the room**

Open four separate wscat sessions (or send all four joins in quick succession). Replace `96848327` with your actual room ID.

```json
[null, "3", "room:96848327", "phx_join", {"user_id": "user_1"}]
[null, "3", "room:96848327", "phx_join", {"user_id": "user_2"}]
[null, "3", "room:96848327", "phx_join", {"user_id": "user_3"}]
[null, "3", "room:96848327", "phx_join", {"user_id": "user_4"}]
```

After the 4th join, all connected clients receive a `game_start` broadcast with the full room state.

**Step 3 — Players submit bids**

```json
[null, "4", "room:96848327", "bid", {"amount": 150}]
[null, "4", "room:96848327", "bid", {"amount": 100}]
[null, "4", "room:96848327", "bid", {"amount": 200}]
[null, "4", "room:96848327", "bid", {"amount": 180}]
```

Each bid gets an immediate reply:

```json
[null, "4", "room:96848327", "phx_reply", {"status": "ok", "response": {"msg": "Got it!"}}]
```

**Step 4 — Wait for the round to resolve**

After 60 seconds, the server broadcasts either `next_round` or `winner_found` to all room subscribers. With round 1's 2.0× multiplier, `200 >= 180 * 2.0` is false, so the game proceeds to round 2.

### Quick early-win test

To trigger an immediate win without waiting 60 seconds, bid such that the top bid is at least 2× the second-highest:

```json
[null, "4", "room:96848327", "bid", {"amount": 400}]
[null, "4", "room:96848327", "bid", {"amount": 100}]
[null, "4", "room:96848327", "bid", {"amount": 50}]
[null, "4", "room:96848327", "bid", {"amount": 80}]
```

`400 >= 100 * 2.0` → `winner_found` fires when the round timer resolves.

---

## Key Takeaways

- **A `GenServer` is a natural fit for game state.** Message passing serializes concurrent actions without locks.
- **`via` tuples make location transparency trivial.** Swapping local `Registry` for `Horde.Registry` is a one-line change that makes the whole thing cluster-aware.
- **`dns_cluster` removes the need for external coordination.** Nodes find each other through DNS — the same mechanism your load balancer already uses.
- **Phoenix PubSub handles fan-out.** Broadcasting room events to all connected clients requires no extra infrastructure.

The entire stateful, distributed game backend is ~100 lines of Elixir.
