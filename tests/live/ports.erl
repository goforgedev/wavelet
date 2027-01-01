-module(ports).
-export([run/0]).

%% The initiator never hands out its PID as the return address. A broker
%% can forward the fresh name to a worker, which replies to the owner.
forward(Port, Ticket) ->
    spawn_monitor(fun() ->
        {Pid, Monitor} = spawn_monitor(fun() ->
            Port ! {response, Ticket},
            Port ! {duplicate, Ticket}
        end),
        done(Pid, Monitor)
    end).

done(Pid, Monitor) ->
    receive
        {'DOWN', Monitor, process, Pid, normal} -> ok
    after 2000 -> error(timeout)
    end.

take(Port, Epoch, Seq, Revision) ->
    receive
        {response, {Id, E, S, B, R}} ->
            false = unalias(Port),
            wavelet_program:call(true, 1, Epoch, Seq, Id, E, S, Revision, B, R)
    after 2000 -> error(missing)
    end.

call(Epoch, Seq, Revision, Ticket) ->
    Port = alias([reply]),
    {P, M} = forward(Port, Ticket),
    done(P, M),
    take(Port, Epoch, Seq, Revision).

run() ->
    %% Surviving messages exercise selective receive. Cancelling an alias
    %% only suppresses future sends, so a queued reply still needs a check.
    self() ! other,
    A = {1, 1, 1, 0, 8},
    B = {1, 1, 2, 8, 9},
    true = call(1, 1, 0, A),
    true = call(1, 2, 8, B),
    false = call(1, 3, 8, A),
    false = call(2, 1, 0, A),
    false = call(1, 2, 7, B),
    false = call(1, 1, 0, {2, 1, 1, 0, 8}),
    Gone = alias([reply]),
    true = unalias(Gone),
    {P, M} = forward(Gone, A),
    done(P, M),
    Queued = alias([reply]),
    {Q, N} = forward(Queued, A),
    done(Q, N),
    false = take(Queued, 2, 1, 0),
    receive other -> ok after 0 -> error(lost) end,
    receive Unexpected -> error({leaked, Unexpected}) after 0 -> ok end.
