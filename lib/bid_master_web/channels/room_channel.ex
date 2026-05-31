defmodule BidMasterWeb.RoomChannel do
  use BidMasterWeb, :channel

  def join("room:" <> room_id, %{"user_id" => user_id} = _payload, socket) do
    case Bid.Room.join(room_id, user_id) do
      {:ok, state} ->
        socket =
          socket
          |> assign(:user_id, user_id)
          |> assign(:room_id, room_id)

        {:ok, state, socket}

      {:already_in, state} ->
        {:ok, state, socket}

      {:error, reason} ->
        {:error, %{"reason" => to_string(reason)}}
    end
  end

  def handle_in("bid", %{"amount" => amount}, socket) do
    # def bid(id, user_id, amount), do: GenServer.call(via(id), {:bid, user_id, amount})
    %{user_id: user_id, room_id: room_id} = socket.assigns

    Bid.Room.bid(room_id, user_id, amount)

    {:reply, {:ok, %{msg: "Got it!"}}, socket}
  end

  # def handle_info(:after_join, socket) do
  #   state = Bid.Room.state(socket.assigns.room_id)
  #   push(socket, "room_state", state)
  #   broadcast_from!(socket, "user_joined", %{user_id: socket.assigns.user_id})
  #   {:noreply, socket}
  # end
end
