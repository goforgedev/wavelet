-module(bridge_test).
-export([run/0,crash/0]).

values() -> [6,1,12,6,1,12].

open(S,B={Pid,_},Input,Budget) ->
    Address = alias([reply]),
    {Control,Key} = gen_server:call(S,{open,Address}),
    moved = gen_server:call(S,{move,Key,Pid}),
    denied = gen_server:call(S,{send,Key,123}),
    opened = bridge:call(B,{open,Input,Budget}),
    {Address,Control}.

outcome(Control) ->
    receive {outcome,Control,Result} -> Result
    after 3000 -> error(missing_outcome)
    end.

quiet() ->
    receive {outcome,_,Payload} -> error({duplicate,Payload})
    after 0 -> ok
    end.

owner(S) ->
    B={Pid,_} = bridge:start(),
    {_,C1} = open(S,B,values(),5000),
    denied = bridge:call({Pid,make_ref()},collect),
    Client = self(),
    Other = spawn(fun() -> Client ! {self(),bridge:call(B,collect)} end),
    receive {Other,denied} -> ok after 3000 -> error(forgery) end,
    sent = bridge:call(B,collect),
    {ok,1} = outcome(C1),
    denied = bridge:call(B,collect),
    denied = gen_server:call(S,{cancel,C1}),
    {_,C2} = open(S,B,[8,1,12,6,1,12],5000),
    sent = bridge:call(B,collect),
    {ok,0} = outcome(C2),
    {A,C3} = open(S,B,values(),5000),
    cancelled = gen_server:call(S,{cancel,C3}),
    revoked = bridge:call(B,revoke),
    denied = bridge:call(B,collect),
    true = unalias(A),
    {A4,C4} = open(S,B,values(),5000),
    true = erlang:suspend_process(Pid),
    cancelled = gen_server:call(S,{cancel,C4}),
    true = erlang:resume_process(Pid),
    denied = bridge:call(B,collect),
    true = unalias(A4),
    {_,Drop} = open(S,B,values(),5000),
    revoked = bridge:call(B,revoke),
    abandoned = outcome(Drop),
    {_,C5} = open(S,B,values(),5000),
    exit(Pid,kill),
    {owner_down,killed} = outcome(C5),
    Fresh={Next,_} = bridge:start(),
    {_,C6} = open(S,Fresh,values(),5000),
    denied = bridge:call({Next,element(2,B)},collect),
    sent = bridge:call(Fresh,collect),
    {ok,1} = outcome(C6),
    bridge:stop(Fresh),
    quiet().

expiry(S) ->
    B = bridge:start(),
    {_,Control} = open(S,B,values(),1),
    {down,expired} = bridge:call(B,collect),
    {owner_down,expired} = outcome(Control),
    quiet().

replay() ->
    P = bridge:connect(72),
    {0,0} = bridge:exchange(P,1,71,1,5000,values()),
    {1,0} = bridge:exchange(P,1,72,1,5000,values()),
    {0,0} = bridge:exchange(P,1,72,2,5000,values()),
    {0,0} = bridge:exchange(P,2,72,2,0,[]),
    {0,0} = bridge:exchange(P,2,71,1,0,[]),
    {2,1} = bridge:exchange(P,2,72,1,0,[]),
    {0,0} = bridge:exchange(P,2,72,1,0,[]),
    {0,0} = bridge:exchange(P,1,72,1,5000,values()),
    {1,0} = bridge:exchange(P,1,72,2,5000,values()),
    {3,0} = bridge:exchange(P,3,72,2,0,[]),
    {0,0} = bridge:exchange(P,2,72,2,0,[]),
    true = port_close(P),
    Fresh = bridge:connect(73),
    {0,0} = bridge:exchange(Fresh,1,72,3,5000,values()),
    {1,0} = bridge:exchange(Fresh,1,73,1,5000,values()),
    {2,1} = bridge:exchange(Fresh,2,73,1,0,[]),
    true = port_close(Fresh),
    ok.

crash() ->
    {ok,S} = reply_port:start_link(self()),
    receive {ready,S} -> ok end,
    B = bridge:start(),
    {_,C} = open(S,B,values(),5000),
    {down,{node_down,17}} = bridge:call(B,collect),
    {owner_down,{node_down,17}} = outcome(C),
    quiet(),
    gen_server:stop(S),
    ok.

late(S) ->
    A = alias([reply]),
    {Control,K} = gen_server:call(S,{open,A}),
    Until = erlang:monotonic_time(millisecond),
    denied = gen_server:call(S,{send_before,make_ref(),42,Until}),
    expired = gen_server:call(S,{send_before,K,42,Until}),
    expired = outcome(Control),
    denied = gen_server:call(S,{send,K,42}),
    quiet().

run() ->
    {ok,S} = reply_port:start_link(self()),
    receive {ready,S} -> ok end,
    owner(S),
    expiry(S),
    late(S),
    replay(),
    gen_server:stop(S),
    ok.
