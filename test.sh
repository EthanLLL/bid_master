wscat -c "ws://localhost:4000/socket/websocket?vsn=2.0.0"

[null, "1", "lobby:global", "phx_join", {"user_id": "user_1"}]
[null, "1", "lobby:global", "phx_join", {"user_id": "user_2"}]
[null, "1", "lobby:global", "phx_join", {"user_id": "user_3"}]
[null, "1", "lobby:global", "phx_join", {"user_id": "user_4"}]

[null, "2", "lobby:global", "start_room", {}]

[null, "3", "room:96848327", "phx_join", {"user_id": "user_1"}]
[null, "3", "room:96848327", "phx_join", {"user_id": "user_2"}]
[null, "3", "room:96848327", "phx_join", {"user_id": "user_3"}]
[null, "3", "room:96848327", "phx_join", {"user_id": "user_4"}]

[null, "4", "room:96848327", "bid", {"amount": 150}]
[null, "4", "room:96848327", "bid", {"amount": 100}]
[null, "4", "room:96848327", "bid", {"amount": 200}]
[null, "4", "room:96848327", "bid", {"amount": 180}]
