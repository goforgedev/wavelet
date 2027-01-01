-module(actor_test).
-behaviour(supervisor).
-export([run/0, init/1]).

init(Observer) ->
    Child = #{id => service, start => {reply_port,start_link,[Observer]}},
    {ok, {#{strategy => one_for_one, intensity => 2, period => 5}, [Child]}}.

call(P, Request) -> gen_server:call(P, Request, 3000).

ready() -> receive {ready, P} -> P after 3000 -> error(no_service) end.

worker() ->
    spawn(fun() ->
        receive {grant, P, Token} -> serve(P, Token) end
    end).

stop(W) ->
    Ref = monitor(process,W),
    W ! stop,
    receive {'DOWN',Ref,process,W,normal} -> ok
    after 3000 -> error(worker_did_not_stop)
    end.

serve(P, Token) ->
    receive
        {From, Command} ->
            Request = case Command of
                {move, To} -> {move, Token, To};
                {send, Payload} -> {send, Token, Payload};
                {raw, Raw} -> Raw
            end,
            From ! {self(), call(P, Request)},
            serve(P, Token);
        stop -> ok
    end.

ask(W, Command) ->
    W ! {self(), Command},
    receive {W, Result} -> Result after 3000 -> error(no_worker) end.

outcome(Control) ->
    receive {outcome, Control, Result} -> Result after 3000 -> error(no_reply) end.

handoff(P) ->
    A = alias([reply]),
    {Control, Key} = call(P, {open,A}),
    denied = call(P, {open,A}),
    denied = call(P, {move,Key,self()}),
    W = worker(),
    V = worker(),
    moved = call(P, {move,Key,W}),
    denied = call(P, {send,Key,stale}),
    denied = ask(W, {raw,{send,Key,old_key}}),
    denied = ask(W, {raw,{cancel,Control}}),
    moved = ask(W, {move,V}),
    stop(W),
    denied = call(P, {cancel,make_ref()}),
    sent = ask(V, {send,42}),
    denied = ask(V, {send,second}),
    {ok,42} = outcome(Control),
    false = unalias(A),
    stop(V).

cancel(P) ->
    A = alias([reply]),
    {C,K} = call(P, {open,A}),
    W = worker(),
    moved = call(P, {move,K,W}),
    cancelled = call(P, {cancel,C}),
    true = unalias(A),
    denied = ask(W, {send,late}),
    stop(W).

failure(P) ->
    A = alias([reply]),
    {C,K} = call(P, {open,A}),
    W = worker(),
    moved = call(P, {move,K,W}),
    exit(W,kill),
    {owner_down,killed} = outcome(C),
    false = unalias(A),
    denied = call(P, {send,K,late}).

race(P) ->
    A = alias([reply]),
    {Control, Key} = call(P, {open,A}),
    W = worker(),
    moved = call(P,{move,Key,W}),
    W ! {self(), {send,42}},
    Cancel = call(P, {cancel,Control}),
    Sent = receive {W, Result} -> Result after 3000 -> error(no_worker) end,
    case {Cancel, Sent} of
        {cancelled, denied} -> true = unalias(A);
        {denied, sent} ->
            {ok,42} = outcome(Control),
            false = unalias(A)
    end,
    stop(W).

restart(P) ->
    A = alias([reply]),
    {C,K} = call(P, {open,A}),
    Ref = monitor(process,P),
    exit(P,kill),
    receive {'DOWN',Ref,process,P,killed} -> ok
    after 3000 -> error(missed_restart)
    end,
    true = unalias(A),
    Next = ready(),
    true = Next =/= P,
    B = alias([reply]),
    {New, Valid} = call(Next,{open,B}),
    denied = call(Next,{cancel,C}),
    denied = call(Next,{send,K,stale}),
    sent = call(Next,{send,Valid,fresh}),
    {ok,fresh} = outcome(New),
    false = unalias(B).

run() ->
    {ok, Sup} = supervisor:start_link(?MODULE,self()),
    P = ready(),
    handoff(P),
    cancel(P),
    failure(P),
    [race(P) || _ <- lists:seq(1,32)],
    restart(P),
    unlink(Sup),
    exit(Sup,shutdown),
    receive Unexpected -> error({unexpected,Unexpected}) after 0 -> ok end.
