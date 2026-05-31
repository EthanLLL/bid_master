defmodule BidMaster.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      BidMasterWeb.Telemetry,
      # BidMaster.Repo,
      {DNSCluster, query: Application.get_env(:bid_master, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: BidMaster.PubSub},
      # Start a worker by calling: BidMaster.Worker.start_link(arg)
      # {BidMaster.Worker, arg},
      # Start to serve requests, typically the last entry
      # {Registry, keys: :unique, name: Bid.RoomRegistry},
      # {DynamicSupervisor, strategy: :one_for_one, name: Bid.RoomSupervisor},
      # Distributed Registry
      {Horde.Registry, [name: Bid.HordeRegistry, keys: :unique, members: :auto]},
      # Distributed Supervisor
      {Horde.DynamicSupervisor,
       [
         name: Bid.HordeSupervisor,
         strategy: :one_for_one,
         members: :auto
       ]},
      BidMasterWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: BidMaster.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    BidMasterWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
