%% Local owner of the private Node pipe. Only the controller has the
%% handle. A reply_port key never leaves this VM.
-module(bridge).
-export([start/0, call/2, stop/1, connect/1, exchange/6]).

start() ->
    Client = self(),
    Token = make_ref(),
    Epoch = erlang:unique_integer([positive, monotonic]),
    Pid = spawn(fun() ->
        Port = connect(Epoch),
        Ref = monitor(process, Client),
        loop(Port, Epoch, Token, Client, Ref, 0, idle)
    end),
    {Pid,Token}.

connect(Epoch) ->
    open_port({spawn_executable,os:find_executable("node")},
              [binary,{packet,2},exit_status,use_stdio,
               {args,["adapter.mjs",integer_to_list(Epoch)]}]).

call({Pid,Token}, Command) ->
    Ref = monitor(process,Pid),
    Pid ! {request,self(),Ref,Token,Command},
    receive
        {Ref,Reply} -> demonitor(Ref,[flush]), Reply;
        {'DOWN',Ref,process,Pid,Why} -> {down,Why}
    after 10000 -> error(bridge_timeout)
    end.

stop(Handle) -> stopped = call(Handle,stop).

loop(Port,E,Token,Client,Ref,N,State) ->
    receive
        {'DOWN',Ref,process,Client,_} -> port_close(Port);
        {Port,{exit_status,Why}} -> exit({node_down,Why});
        {request,Client,Tag,Token,stop} ->
            port_close(Port),
            Client ! {Tag,stopped};
        {request,Client,Tag,Token,Cmd} ->
            {Reply,Next,After} = action(Port,E,N,State,Cmd),
            Client ! {Tag,Reply},
            loop(Port,E,Token,Client,Ref,Next,After);
        {request,Other,Tag,_,_} ->
            Other ! {Tag,denied},
            loop(Port,E,Token,Client,Ref,N,State);
        {grant,Service,Key} when State =:= idle ->
            loop(Port,E,Token,Client,Ref,N,{held,Service,Key})
    end.

now_ms() -> erlang:monotonic_time(millisecond).

action(P,E,N,{held,Service,Key},{open,Values,Budget})
  when is_integer(Budget), Budget > 0, Budget =< 60000 ->
    true = link_policy:call(1,false,true,E,E,N,N+1,Budget),
    Until = now_ms()+Budget,
    {1,0} = exchange(P,1,E,N+1,Budget,Values),
    {opened,N+1,{waiting,Service,Key,Until}};
action(P,E,N,{waiting,S,K,Until},collect) ->
    Result = exchange(P,2,E,N,0,[]),
    case {Result,link_policy:call(2,true,true,E,E,N,N,Until-now_ms())} of
        {{2,Value},true} ->
            Sent = gen_server:call(S,{send_before,K,Value,Until}),
            {Sent,N,idle};
        _ -> exit(expired)
    end;
action(P,E,N,{waiting,S,K,Until},revoke) ->
    true = link_policy:call(3,true,true,E,E,N,N,Until-now_ms()),
    {Kind,0} = exchange(P,3,E,N,0,[]),
    true = (Kind =:= 3 orelse Kind =:= 0),
    State = gen_server:call(S,{abandon,K}),
    true = (State =:= denied orelse State =:= abandoned),
    {revoked,N,idle};
action(_,_,N,State,_) -> {denied,N,State}.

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
