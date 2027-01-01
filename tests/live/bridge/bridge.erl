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
               {args,["adapter.mjs",integer_to_list(Epoch),integer_to_list(Cap)]}]).

call({Pid,Token}, Command) ->
    Ref = monitor(process,Pid),
    Pid ! {request,self(),Ref,Token,Command},
    receive
        {Ref,Reply} -> demonitor(Ref,[flush]), Reply;
        {'DOWN',Ref,process,Pid,Why} -> {down,Why}
    after 10000 -> error(bridge_timeout)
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
            {1,0} = exchange(P,1,E,Serial,Budget,Values),
            Id = case Cap of 1 -> opened; _ -> {opened,Serial} end,
            {Id,Serial,Slots#{Serial => {S,K,Until}},idle};
        false ->
            abandon(S,K),
            {denied,N,Slots,idle}
    end;
action(P,E,N,1,Slots,Held,Cmd) when Cmd =:= collect; Cmd =:= revoke ->
    action(P,E,N,1,Slots,Held,{Cmd,N});
action(P,E,N,Cap,Slots,Held,{Cmd,Serial}) when Cmd =:= collect; Cmd =:= revoke ->
    case maps:take(Serial,Slots) of
        error -> {denied,N,Slots,Held};
        {{S,K,Until},Rest} ->
            Reply = case Cmd of
                collect ->
                    Result = exchange(P,2,E,Serial,0,[]),
                    Ready = link_policy:call(2,true,E,E,N,Serial,Serial,
                                             Until-now_ms(),map_size(Slots),Cap),
                    case {Result,Ready} of
                        {{2,Value},true} ->
                            gen_server:call(S,{send_before,K,Value,Until});
                        _ when Cap =:= 1 -> exit(expired);
                        _ -> abandon(S,K), expired
                    end;
                revoke ->
                    true = link_policy:call(3,true,E,E,N,Serial,Serial,
                                            Until-now_ms(),map_size(Slots),Cap),
                    {Kind,0} = exchange(P,3,E,Serial,0,[]),
                    true = (Kind =:= 3 orelse Kind =:= 0),
                    abandon(S,K),
                    revoked
            end,
            {Reply,N,Rest,Held}
    end;
action(_,_,N,_,Slots,Held,_) -> {denied,N,Slots,Held}.

abandon(S,K) ->
    State = gen_server:call(S,{abandon,K}),
    true = (State =:= denied orelse State =:= abandoned).

exchange(Port,Op,Epoch,N,Budget,Values) ->
    Words = case Values of
        [] -> <<0:384>>;
        [_,_,_,_,_,_] ->
            true = lists:all(fun(X) -> is_integer(X) andalso
                X >= -(1 bsl 63) andalso X < (1 bsl 63) end,Values),
            << <<X:64/signed>> || X <- Values >>
    end,
    true = port_command(Port, <<Op,Epoch:64,N:64,Budget:64,Words/binary>>),
    receive
        {Port,{data,<<Status,Epoch:64,N:64,Value:64/signed>>}} -> {Status,Value};
        {Port,{data,<<0,_:64,N:64,0:64>>}} -> {0,0};
        {Port,{data,_}} -> exit(invalid_response);
        {Port,{exit_status,Why}} -> exit({node_down,Why})
    after 8000 -> exit(channel_timeout)
    end.
