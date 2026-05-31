defmodule BidMasterWeb.PageController do
  use BidMasterWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
