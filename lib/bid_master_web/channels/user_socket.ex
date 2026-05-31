defmodule BidMasterWeb.UserSocket do
  use Phoenix.Socket

  channel "lobby:*", BidMasterWeb.LobbyChannel
  channel "room:*", BidMasterWeb.RoomChannel

  def connect(_params, socket, _connect_info), do: {:ok, socket}
  def id(_socket), do: nil
end
