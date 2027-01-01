%% Local owner of the private Node pipe. Only the controller has the
%% handle. A reply_port key never leaves this VM.
-module(bridge).
-export([start/0, start/1, call/2, stop/1, connect/1, connect/2, exchange/6]).

start() -> start(1).

start(Cap) when is_integer(Cap), Cap >= 1, Cap =< 8 ->
    Client = self(),
    Token = make_ref(),
    Epoch = erlang:unique_integer([positive, monotonic]),
    Pid = spawn(fun() ->
        Port = connect(Epoch,Cap),
        Ref = monitor(process, Client),
        loop(Port, Epoch, Token, Client, Ref, 0, Cap, #{}, idle)
    end),
    {Pid,Token}.

connect(Epoch) -> connect(Epoch,1).

connect(Epoch,Cap) ->
    open_port({spawn_executable,os:find_executable("node")},
              [binary,{packet,2},exit_status,use_stdio,
               {args,["adapter.mjs",integer_to_list(Epoch),integer_to_list(Cap),
                     "fit","choice","scale"]}]).

%% A blocking client is a convenience over a single nonblocking attempt.
%% The owner can still process monitor signals between calls.
call(B,collect) -> collect(B,poll);
call(B,{collect,N}) -> collect(B,{poll,N});
call({Pid,Token}, Command) ->
    Ref = monitor(process,Pid),
    Pid ! {request,self(),Ref,Token,Command},
    receive
        {Ref,Reply} -> demonitor(Ref,[flush]), Reply;
        {'DOWN',Ref,process,Pid,Why} -> {down,Why}
    after 10000 -> error(bridge_timeout)
    end.

collect(B,Cmd) ->
    case call(B,Cmd) of
        pending -> receive after 5 -> collect(B,Cmd) end;
        Result -> Result
    end.

stop(Handle) -> stopped = call(Handle,stop).

%% Only one grant transfer is negotiated at a time. Each accepted request
%% keeps its own service, rotated key and local deadline until disposition.
loop(Port,E,Token,Client,Ref,N,Cap,Slots,Held) ->
    receive
        {'DOWN',Ref,process,Client,_} -> port_close(Port);
        {Port,{exit_status,Why}} -> exit({node_down,Why});
        {request,Client,Tag,Token,stop} ->
            port_close(Port),
            Client ! {Tag,stopped};
        {request,Client,Tag,Token,Cmd} ->
            {Reply,Next,After,Grant} = action(Port,E,N,Cap,Slots,Held,Cmd),
            Client ! {Tag,Reply},
            loop(Port,E,Token,Client,Ref,Next,Cap,After,Grant);
        {request,Other,Tag,_,_} ->
            Other ! {Tag,denied},
            loop(Port,E,Token,Client,Ref,N,Cap,Slots,Held);
        {grant,Service,Key} when Held =:= idle ->
            loop(Port,E,Token,Client,Ref,N,Cap,Slots,{held,Service,Key})
    end.

now_ms() -> erlang:monotonic_time(millisecond).

action(P,E,N,Cap,Slots,{held,S,K},{open,Values,Budget})
  when is_integer(Budget), Budget > 0, Budget =< 60000 ->
    Serial = N+1,
    case link_policy:call(1,true,E,E,N,Serial,0,Budget,map_size(Slots),Cap) of
        true ->
            Until = now_ms()+Budget,
            Expected = expected(Values),
            case exchange(P,1,E,Serial,Budget,Values) of
                {1,0} ->
                    Id = case Cap of 1 -> opened; _ -> {opened,Serial} end,
                    {Id,Serial,Slots#{Serial => {S,K,Until,Expected}},idle};
                {0,0} ->
                    abandon(S,K),
                    {denied,N,Slots,idle}
            end;
        false ->
            abandon(S,K),
            {denied,N,Slots,idle}
    end;
action(P,E,N,1,Slots,Held,Cmd) when Cmd =:= poll; Cmd =:= revoke ->
    action(P,E,N,1,Slots,Held,{Cmd,N});
action(P,E,N,Cap,Slots,Held,{Cmd,Serial}) when Cmd =:= poll; Cmd =:= revoke ->
    case maps:take(Serial,Slots) of
        error -> {denied,N,Slots,Held};
        {{S,K,Until,Expected},Rest} when Cmd =:= poll ->
            {Kind,Value} = frame(P,2,E,Serial,0,<<>>,Expected),
            Authorized = link_policy:call(2,true,E,E,N,Serial,Serial,
                                          Until-now_ms(),map_size(Slots),Cap),
            case poll_policy:call(Authorized,Kind =/= 4,Kind =:= 2) of
                4 -> {pending,N,Slots,Held};
                2 ->
                    Sent = gen_server:call(S,{send_before,K,Value,Until}),
                    {Sent,N,Rest,Held};
                0 when Cap =:= 1 -> exit(expired);
                0 ->
                    %% Our local deadline can precede the remote deadline.
                    %% Retire even a still-running remote worker.
                    case Kind of
                        4 -> exchange(P,3,E,Serial,0,[]);
                        _ -> ok
                    end,
                    abandon(S,K),
                    {expired,N,Rest,Held}
            end;
        {{S,K,Until,_},Rest} ->
            true = link_policy:call(3,true,E,E,N,Serial,Serial,
                                    Until-now_ms(),map_size(Slots),Cap),
            {Kind,0} = exchange(P,3,E,Serial,0,[]),
            true = (Kind =:= 3 orelse Kind =:= 0),
            abandon(S,K),
            {revoked,N,Rest,Held}
    end;
action(_,_,N,_,Slots,Held,_) -> {denied,N,Slots,Held}.

abandon(S,K) ->
    State = gen_server:call(S,{abandon,K}),
    true = (State =:= denied orelse State =:= abandoned).

%% Local deployment files are trusted. A remote name cannot select a file.
default_ref() ->
    {ok,Bytes} = file:read_file("fit/manifest.json"),
    #{<<"files">> := Files} = json:decode(Bytes),
    [Hex] = [H || #{<<"file">> := <<"public/fit.wasm">>, <<"sha256">> := H} <- Files],
    binary:decode_hex(Hex).

%% Default facet lookup returns Bool. Other calls state their expected
%% result independently of the registered digest.
expected(Values) when is_list(Values) -> 1;
expected({_,int,_}) -> 0;
expected({_,bool,_}) -> 1;
expected({_,char,_}) -> 2;
expected(_) -> invalid.

encode([],Bytes) -> Bytes;
encode([X|Xs],Bytes) when is_integer(X), X >= -(1 bsl 63), X < (1 bsl 63) ->
    encode(Xs,<<Bytes/binary,0,X:64/signed>>);
encode([true|Xs],Bytes) -> encode(Xs,<<Bytes/binary,1,1:64>>);
encode([false|Xs],Bytes) -> encode(Xs,<<Bytes/binary,1,0:64>>);
encode([<<X/utf8>>|Xs],Bytes) -> encode(Xs,<<Bytes/binary,2,X:64>>);
encode(_,_) -> invalid.

decode(0,X) -> X;
decode(1,X) -> X =:= 1;
decode(2,X) -> <<X/utf8>>.

exchange(Port,1,Epoch,N,Budget,Values) when is_list(Values) ->
    exchange(Port,1,Epoch,N,Budget,{default_ref(),bool,Values});
exchange(Port,1,Epoch,N,Budget,Request={Id,_,Values})
  when is_binary(Id), byte_size(Id) =:= 32, is_list(Values), length(Values) =< 255 ->
    case {expected(Request),encode(Values,<<>>)} of
        {invalid,_} -> {0,0};
        {_,invalid} -> {0,0};
        {Tag,Args} ->
            frame(Port,1,Epoch,N,Budget,<<Id/binary,Tag,Args/binary>>,none)
    end;
exchange(Port,Op,Epoch,N,Budget,[]) when Op =:= 2; Op =:= 3 ->
    case frame(Port,Op,Epoch,N,Budget,<<>>,1) of
        {4,0} when Op =:= 2 ->
            receive after 5 -> exchange(Port,Op,Epoch,N,Budget,[]) end;
        Result -> Result
    end;
exchange(_,_,_,_,_,_) -> {0,0}.

frame(Port,Op,Epoch,N,Budget,Words,Expected) ->
    true = port_command(Port, <<Op,Epoch:64,N:64,Budget:64,Words/binary>>),
    receive
        {Port,{data,<<2,Epoch:64,N:64,Value:64/signed,Tag>>}} when Op =:= 2 ->
            case typed_policy:call(Expected,Tag,Value) of
                true -> {2,decode(Tag,Value)};
                false -> exit(invalid_response)
            end;
        {Port,{data,<<Status,Epoch:64,N:64,0:64>>}}
          when (Status =:= Op andalso Op =/= 2) orelse
               (Status =:= 4 andalso Op =:= 2) -> {Status,0};
        {Port,{data,<<0,_:64,N:64,0:64>>}} -> {0,0};
        {Port,{data,_}} -> exit(invalid_response);
        {Port,{exit_status,Why}} -> exit({node_down,Why})
    after 8000 -> exit(channel_timeout)
    end.
