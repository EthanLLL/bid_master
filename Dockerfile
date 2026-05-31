ARG BASE_IMAGE=hexpm/elixir:1.19.4-erlang-28.4.1-debian-bookworm-20260518-slim

# Builder state
FROM ${BASE_IMAGE} AS builder

RUN apt-get update -y && apt-get install -y build-essential git \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

WORKDIR /app
RUN mix local.hex --force && mix local.rebar --force
ENV MIX_ENV=prod

COPY mix.exs mix.lock ./
RUN mix deps.get --only prod && mix deps.compile

COPY config config
COPY lib lib
COPY priv priv 
COPY rel rel

RUN mix compile && mix release

# Runner stage
FROM ${BASE_IMAGE} AS runner

RUN apt-get update -y && apt-get install -y curl locales \
    && apt-get clean && find /var/lib/apt/lists -type f -delete

RUN sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
ENV LANG=en_US.UTF-8
ENV LANGUAGE=en_US:en
ENV LC_ALL=en_US.UTF-8

WORKDIR /app
ENV MIX_ENV=prod

COPY --from=builder /app/_build/prod/rel/bid_master ./
RUN chmod +x bin/bid_master

CMD ["bin/bid_master", "start"]
