-module(bridge_test).
-export([run/0,crash/0,stalled/0,wrong_type/0]).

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
    {ok,true} = outcome(C1),
    denied = bridge:call(B,collect),
    denied = gen_server:call(S,{cancel,C1}),
    {_,C2} = open(S,B,[8,1,12,6,1,12],5000),
    sent = bridge:call(B,collect),
    {ok,false} = outcome(C2),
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
    {ok,true} = outcome(C6),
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
    {2,true} = bridge:exchange(P,2,72,1,0,[]),
    {0,0} = bridge:exchange(P,2,72,1,0,[]),
    {0,0} = bridge:exchange(P,1,72,1,5000,values()),
    {1,0} = bridge:exchange(P,1,72,2,5000,values()),
    {3,0} = bridge:exchange(P,3,72,2,0,[]),
    {0,0} = bridge:exchange(P,2,72,2,0,[]),
    true = port_close(P),
    Fresh = bridge:connect(73),
    {0,0} = bridge:exchange(Fresh,1,72,3,5000,values()),
    {1,0} = bridge:exchange(Fresh,1,73,1,5000,values()),
    {2,true} = bridge:exchange(Fresh,2,73,1,0,[]),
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

reserve(S,B={Pid,_},Input,Budget) ->
    Address = alias([reply]),
    {Control,Key} = gen_server:call(S,{open,Address}),
    moved = gen_server:call(S,{move,Key,Pid}),
    {bridge:call(B,{open,Input,Budget}),Control}.

concurrent(S) ->
    {ok,T} = reply_port:start_link(self()),
    {ok,U} = reply_port:start_link(self()),
    receive {ready,T} -> ok end,
    receive {ready,U} -> ok end,
    B={Pid,_} = bridge:start(2),
    No = [8,1,12,6,1,12],
    {{opened,1},A} = reserve(S,B,values(),8000),
    {{opened,2},B2} = reserve(T,B,No,8000),
    {denied,Full} = reserve(U,B,No,8000),
    abandoned = outcome(Full),
    denied = bridge:call(B,collect),
    denied = bridge:call(B,{collect,3}),
    sent = bridge:call(B,{collect,2}),
    {ok,false} = outcome(B2),
    denied = bridge:call(B,{collect,2}),
    {{opened,3},C} = reserve(U,B,No,8000),
    sent = bridge:call(B,{collect,1}),
    {ok,true} = outcome(A),
    revoked = bridge:call(B,{revoke,3}),
    abandoned = outcome(C),
    denied = bridge:call(B,{collect,3}),
    {{opened,4},D} = reserve(S,B,values(),1),
    {{opened,5},E} = reserve(T,B,No,8000),
    sent = bridge:call(B,{collect,5}),
    {ok,false} = outcome(E),
    expired = bridge:call(B,{collect,4}),
    abandoned = outcome(D),
    {{opened,6},F} = reserve(S,B,values(),8000),
    {{opened,7},G} = reserve(T,B,No,8000),
    exit(Pid,kill),
    {owner_down,killed} = outcome(F),
    {owner_down,killed} = outcome(G),
    gen_server:stop(T),
    gen_server:stop(U),
    quiet(),
    io:format("Concurrent decisions, capacity, reordering, expiry and monitor fan-out passed~n").

wire_window() ->
    P = bridge:connect(18,2),
    {1,0} = bridge:exchange(P,1,18,1,5000,values()),
    {1,0} = bridge:exchange(P,1,18,2,5000,[6,1,12,8,1,12]),
    {0,0} = bridge:exchange(P,1,18,3,5000,values()),
    {0,0} = bridge:exchange(P,3,17,1,0,[]),
    {2,false} = bridge:exchange(P,2,18,2,0,[]),
    {0,0} = bridge:exchange(P,1,18,2,5000,values()),
    {0,0} = bridge:exchange(P,2,18,2,0,[]),
    {1,0} = bridge:exchange(P,1,18,3,5000,values()),
    {3,0} = bridge:exchange(P,3,18,1,0,[]),
    {2,true} = bridge:exchange(P,2,18,3,0,[]),
    true = port_close(P),
    ok.

digest(Name) ->
    {ok,Bytes} = file:read_file(Name ++ "/manifest.json"),
    #{<<"files">> := Files} = json:decode(Bytes),
    Path = list_to_binary("public/" ++ Name ++ ".wasm"),
    [Hex] = [H || #{<<"file">> := F, <<"sha256">> := H} <- Files, F =:= Path],
    binary:decode_hex(Hex).

catalog(S) ->
    B = bridge:start(2),
    {ok,T} = reply_port:start_link(self()),
    receive {ready,T} -> ok end,
    Choose = digest("choice"),
    Twice = digest("scale"),
    %% Misses and malformed words consume neither a slot nor a serial.
    lists:foreach(fun(Bad) ->
        {denied,Rejected} = reserve(S,B,Bad,8000),
        abandoned = outcome(Rejected)
    end,[{<<0:256>>,int,[21]},{<<0:248>>,int,[21]},{Twice,int,[0,0]},
         {Twice,int,[]},{Twice,int,[1 bsl 63]},{Twice,bool,[0]},
         {Twice,char,[1]},{Twice,int,[true]},{Twice,int,[<<1>>]},
         {Twice,unknown,[1]},{Twice,[1]},
         {Choose,char,[1,<<65>>,<<66>>]},{Choose,char,[true,65,<<66>>]},
         {Choose,char,[true,<<1>>,<<>>]},{Choose,char,[true,<<65,66>>,<<1>>]},
         {Choose,char,[true,<<16#ed,16#bf,16#bf>>,<<66>>]},
         {Choose,int,[true,<<1>>,<<2>>]}]),
    Turtle = <<16#1f422/utf8>>,
    Beta = <<16#3b2/utf8>>,
    {{opened,1},First} = reserve(S,B,{Choose,char,[true,Turtle,Beta]},8000),
    {{opened,2},Second} = reserve(T,B,{Twice,int,[21]},8000),
    sent = bridge:call(B,{collect,2}),
    {ok,42} = outcome(Second),
    42 = scale:call(21),
    sent = bridge:call(B,{collect,1}),
    {ok,Turtle} = outcome(First),
    <<16#1f422/utf8>> = choice:call(true,<<16#1f422/utf8>>,<<16#3b2/utf8>>),
    true = typed_policy:call(2,2,16#10ffff),
    false = typed_policy:call(2,2,16#d800),
    %% The same wire word must retain its declared type at delivery.
    {{opened,3},Char} = reserve(S,B,{Choose,char,[false,Turtle,<<0>>]},8000),
    {{opened,4},Int} = reserve(T,B,{Twice,int,[0]},8000),
    sent = bridge:call(B,{collect,4}),
    {ok,0} = outcome(Int),
    sent = bridge:call(B,{collect,3}),
    {ok,<<0>>} = outcome(Char),
    bridge:stop(B),
    gen_server:stop(T),
    quiet(),
    io:format("Digest-selected typed calculations matched BEAM in reverse order~n").

run() ->
    {ok,S} = reply_port:start_link(self()),
    receive {ready,S} -> ok end,
    owner(S),
    expiry(S),
    late(S),
    replay(),
    concurrent(S),
    catalog(S),
    wire_window(),
    gen_server:stop(S),
    ok.

%% The test adapter withholds the first answer until cancellation. A blocking
%% collect cannot satisfy this trace even on a fast machine.
stalled() ->
    {ok,S} = reply_port:start_link(self()),
    {ok,T} = reply_port:start_link(self()),
    receive {ready,S} -> ok end,
    receive {ready,T} -> ok end,
    B = bridge:start(2),
    {{opened,1},First} = reserve(S,B,values(),30000),
    pending = bridge:call(B,{poll,1}),
    denied = bridge:call(B,{poll,2}),
    {{opened,2},Second} = reserve(T,B,{digest("scale"),int,[21]},8000),
    sent = bridge:call(B,{collect,2}),
    {ok,42} = outcome(Second),
    pending = bridge:call(B,{poll,1}),
    revoked = bridge:call(B,{revoke,1}),
    abandoned = outcome(First),
    denied = bridge:call(B,{poll,1}),
    {{opened,3},Third} = reserve(S,B,values(),8000),
    sent = bridge:call(B,{collect,3}),
    {ok,true} = outcome(Third),
    bridge:stop(B),
    gen_server:stop(S),
    gen_server:stop(T),
    quiet(),
    io:format("Pending grant, independent completion and revocation passed~n").

%% Tampering after a valid admission never commits to the reply port.
wrong_type() ->
    {ok,S} = reply_port:start_link(self()),
    receive {ready,S} -> ok end,
    B = bridge:start(),
    {_,C} = open(S,B,values(),5000),
    {down,invalid_response} = bridge:call(B,collect),
    {owner_down,invalid_response} = outcome(C),
    quiet(),
    gen_server:stop(S),
    ok.
