defmodule BidMaster.Repo do
  use Ecto.Repo,
    otp_app: :bid_master,
    adapter: Ecto.Adapters.Postgres
end
