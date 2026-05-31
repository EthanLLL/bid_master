defmodule BidMasterWeb.LobbyChannel do
  use BidMasterWeb, :channel

  def join("lobby:global", %{"user_id" => user_id} = _payload, socket) do
    socket = socket |> assign(:user_id, user_id)
    {:ok, socket}
  end

  def handle_in("start_room", _payload, socket) do
    case Bid.Games.create_and_start_room() do
      {:ok, room_id} ->
        {:reply, {:ok, %{"room_id" => room_id}}, socket}

      {:error, reason} ->
        {:reply, {:error, %{"reason" => reason}}, socket}
    end
  end
end
