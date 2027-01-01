%% OTP adapter for one outstanding request. The service keeps the actual
%% reply alias private. A worker receives a revocable reference, never the
%% alias. All peers in the VM trust the calling conventions of gen_server.
-module(reply_port).
-behaviour(gen_server).
-export([start_link/1, init/1, handle_call/3, handle_cast/2, handle_info/2]).

-record(port, {client, cancel, address, client_ref, owner, key, owner_ref}).

start_link(Observer) -> gen_server:start_link(?MODULE, Observer, []).

init(Observer) ->
    Observer ! {ready, self()},
    {ok, idle}.

handle_call({open, Address}, {Client, _}, idle) when is_reference(Address) ->
    Control = make_ref(),
    Key = make_ref(),
    Port = #port{client=Client, cancel=Control, address=Address,
                 client_ref=monitor(process, Client),
                 owner=Client, key=Key, owner_ref=monitor(process, Client)},
    {reply, {Control, Key}, Port};
handle_call({move, Key, Dest}, {Caller, _}, P=#port{}) ->
    Valid = is_pid(Dest) andalso node(Dest) =:= node()
        andalso Dest =/= Caller andalso Dest =/= self()
        andalso is_process_alive(Dest),
    Act = decide(P, 1, Caller, Key, Valid, false, false),
    apply_action(Act, Dest, P);
handle_call({send, Key, Payload}, {Caller, _}, P=#port{}) ->
    Act = decide(P, 2, Caller, Key, false, false, false),
    apply_action(Act, Payload, P);
%% The bridge is asynchronous. Recheck authority and the local clock
%% at this serialized delivery point, even if the caller was suspended.
handle_call({send_before, Key, Payload, Until}, {Caller, _}, P=#port{})
  when is_integer(Until) ->
    case decide(P, 2, Caller, Key, false, false, false) of
        2 ->
            case erlang:monotonic_time(millisecond) < Until of
                true -> apply_action(2, Payload, P);
                false -> expire(P,expired)
            end;
        0 -> {reply, denied, P}
    end;
handle_call({abandon, Key}, {Caller, _}, P=#port{}) ->
    case decide(P, 2, Caller, Key, false, false, false) of
        2 -> expire(P,abandoned);
        0 -> {reply, denied, P}
    end;
handle_call({cancel, Token}, {Caller, _}, P=#port{}) ->
    Controls = Caller =:= P#port.client andalso Token =:= P#port.cancel,
    Act = decide(P, 3, Caller, undefined, false, Controls, false),
    apply_action(Act, cancelled, P);
handle_call(_, _, P) -> {reply, denied, P}.

decide(P, Event, Caller, Key, Recipient, Controls, Down) ->
    wavelet_program:call(true, Event, Caller =:= P#port.owner,
                         Key =:= P#port.key, Recipient, Controls, Down).

apply_action(0, _, P) -> {reply, denied, P};
apply_action(1, Dest, P) ->
    Next = make_ref(),
    Ref = monitor(process, Dest),
    demonitor(P#port.owner_ref, [flush]),
    Dest ! {grant, self(), Next},
    {reply, moved, P#port{owner=Dest, key=Next, owner_ref=Ref}};
apply_action(2, Value, P) ->
    P#port.address ! {outcome, P#port.cancel, {ok, Value}},
    {reply, sent, close(P)};
apply_action(3, _, P) -> {reply, cancelled, close(P)}.

expire(P,Why) ->
    P#port.address ! {outcome, P#port.cancel, Why},
    {reply, Why, close(P)}.

close(P) ->
    demonitor(P#port.owner_ref, [flush]),
    demonitor(P#port.client_ref, [flush]),
    idle.

handle_cast(_, P) -> {noreply, P}.
handle_info({'DOWN', Ref, process, Client, _},
            P=#port{client_ref=Ref,client=Client}) ->
    {noreply, close(P)};
handle_info({'DOWN', Ref, process, Owner, Reason}, P=#port{}) ->
    Matches = Ref =:= P#port.owner_ref andalso Owner =:= P#port.owner,
    case decide(P, 4, Owner, undefined, false, false, Matches) of
        4 ->
            P#port.address ! {outcome, P#port.cancel, {owner_down, Reason}},
            {noreply, close(P)};
        0 -> {noreply, P}
    end;
handle_info(_, P) -> {noreply, P}.
