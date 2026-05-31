defmodule Bid.Room.State do
  @derive {Jason.Encoder,
           only: [:room_id, :round, :players, :current_status, :winner, :bids_history, :products]}
  defstruct [
    :room_id,
    players: %{},
    products: [],
    round: 1,
    # :bidding, :endgame
    current_status: :bidding,
    winner: %{},
    # %{ 1 => %{"ethan" => 100, "luozhen" => 90}, 2 => %{...} }
    bids_history: %{}
  ]

  @multipliers %{
    1 => 2.0,
    2 => 1.75,
    3 => 1.5,
    4 => 1.25,
    5 => 1.0
  }

  def join(_user_id, %__MODULE__{players: players}) when map_size(players) >= 4 do
    {:error, :already_4_players}
  end

  def join(user_id, %__MODULE__{players: players} = state) do
    if Map.has_key?(players, user_id) do
      {:already_in, state}
    else
      new_players = Map.put(players, user_id, user_id)
      new_state = %__MODULE__{state | players: new_players}

      case map_size(new_players) do
        4 ->
          {:game_start, %{new_state | bids_history: prefill_bids(new_players)}}

        _ ->
          {:ok, new_state}
      end
    end
  end

  def prefill_bids(players) do
    each_round_bids =
      players
      |> Map.keys()
      |> Map.new(fn user_id -> {user_id, 0} end)

    Map.new(1..5, fn round -> {round, each_round_bids} end)
  end

  def get_multiplier(round), do: Map.get(@multipliers, round)

  def resolve_round(%__MODULE__{bids_history: bids_history, round: round} = state) do
    multiplier = get_multiplier(round)

    [first, second | _] =
      Map.get(bids_history, round)
      |> Enum.map(fn {user_id, amount} -> %{user_id: user_id, amount: amount} end)
      |> Enum.sort_by(fn bid -> bid.amount end, :desc)

    cond do
      round == 5 && first.amount == 0 ->
        {:no_winner, %{state | current_status: :endgame}}

      round == 5 ->
        {:endgame, %{state | winner: first, current_status: :endgame}}

      first.amount >= second.amount * multiplier ->
        {:endgame, %{state | winner: first, current_status: :endgame}}

      true ->
        {:next_round, %{state | round: state.round + 1}}
    end
  end

  def bid(_bid_data, %__MODULE__{current_status: :endgame} = state), do: state

  def bid({user_id, amount}, %__MODULE__{round: round} = state) do
    round_bids = Map.get(state.bids_history, round, %{})

    case Map.get(round_bids, user_id) do
      0 ->
        put_in(state, [:bids_history, round, user_id], amount)

      _ ->
        state
    end
  end
end
