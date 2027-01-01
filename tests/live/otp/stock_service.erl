-module(stock_service).
-behaviour(gen_server).
-export([start_link/0, choose/1, init/1, handle_call/3, handle_cast/2,
         code_change/3]).

start_link() -> gen_server:start_link(?MODULE, [], []).

init([]) -> {ok, {1, 0}}.

%% Select only the requested tag. Stale and unrelated mail must remain.
choose(Tag) ->
    receive
        {Tag, Count, Held} when is_integer(Count), is_integer(Held) ->
            stock:call(Count, Held)
    after 3000 -> error({no_match, Tag})
    end.

handle_call({stock, N, R}, _From, {Epoch, Seen})
  when is_integer(N), is_integer(R), N >= 0, R >= 0,
       N < (1 bsl 63), R < (1 bsl 63) ->
    {reply, {Epoch, stock:call(N, R)}, {Epoch, Seen + 1}};
handle_call(state, _From, State) -> {reply, State, State};
handle_call(_, _From, State) -> {reply, rejected, State}.

handle_cast(_, State) -> {noreply, State}.

code_change(previous, {Epoch, Seen}, migrate) ->
    {ok, {Epoch + 1, Seen}}.
