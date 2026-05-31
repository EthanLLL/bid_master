defmodule Bid.Room do
  use GenServer
  alias Bid.Room.State

  def start_link(%State{room_id: room_id} = state) do
    GenServer.start_link(__MODULE__, state, name: via(room_id))
  end

  def state(id), do: GenServer.call(via(id), :state)

  def bid(id, user_id, amount), do: GenServer.call(via(id), {:bid, user_id, amount})

  def join(id, user_id), do: GenServer.call(via(id), {:join, user_id})

  @impl true
  def init(state) do
    # State assertion TODO
    {:ok, state}
  end

  @impl true
  def handle_call(:state, _from, state) do
    {:reply, state, state}
  end

  @impl true
  def handle_call({:join, user_id}, _from, state) do
    case State.join(user_id, state) do
      {:ok, new_state} ->
        broadcast(new_state.room_id, "room_state", new_state)
        {:reply, {:ok, new_state}, new_state}

      {:game_start, new_state} ->
        broadcast(new_state.room_id, "game_start", new_state)

        # Start ticking
        Process.send_after(self(), :tick, 60 * 1000)
        {:reply, {:ok, new_state}, new_state}

      {:already_in, state} ->
        {:reply, {:ok, state}, state}

      {:error, reason} ->
        {:reply, {:error, reason}, state}
    end
  end

  @impl true
  def handle_call({:bid, user_id, amount}, _from, state) do
    {:reply, :ok, State.bid({user_id, amount}, state)}
  end

  @impl true
  def handle_info(:tick, state) do
    case State.resolve_round(state) do
      {:endgame, new_state} ->
        broadcast(new_state.room_id, "winner_found", new_state)

        {:stop, :normal, new_state}

      {:next_round, new_state} ->
        broadcast(new_state.room_id, "next_round", new_state)
        Process.send_after(self(), :tick, 60 * 1000)

        {:noreply, new_state}
    end
  end

  def via(room_id) do
    {:via, Horde.Registry, {Bid.HordeRegistry, {:room, room_id}}}
  end

  def broadcast(room_id, event, msg) do
    BidMasterWeb.Endpoint.broadcast!(
      "room:#{room_id}",
      event,
      msg
    )
  end
end
