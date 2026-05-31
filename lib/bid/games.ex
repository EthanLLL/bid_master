defmodule Bid.Games do
  alias Bid.Room.State

  def generate_numeric_id do
    10_000_000..99_999_999
    |> Enum.random()
    |> to_string()
  end

  def create_and_start_room(attempts \\ 3)

  def create_and_start_room(0) do
    {:error, :id_generation_failed}
  end

  def create_and_start_room(attempts) do
    room_id = generate_numeric_id()

    case start_room(room_id) do
      {:ok, _pid} ->
        {:ok, room_id}

      {:error, {:already_started, _pid}} ->
        create_and_start_room(attempts - 1)

      {:error, reason} ->
        {:error, reason}
    end
  end

  def start_room(id) do
    child_spec = %{
      id: id,
      start: {Bid.Room, :start_link, [init_state(id)]},
      restart: :transient
    }

    Horde.DynamicSupervisor.start_child(Bid.HordeSupervisor, child_spec)
  end

  def init_state(room_id) do
    %State{room_id: room_id}
  end
end
