-module(placement_test).
-export([run/0]).

bytes(Path) ->
    {ok, Value} = file:read_file(Path),
    Value.

artifact(Dir, Mod, Entry) ->
    Manifest = bytes(Dir ++ "/manifest.json"),
    #{<<"entry">> := Entry, <<"signature">> := <<"Int Int">>} = json:decode(Manifest),
    Beam = bytes(Dir ++ "/" ++ atom_to_list(Mod) ++ ".beam"),
    {placement_store:definition(Mod, Manifest, Beam), {Mod, Manifest}, Beam}.

%% Private stdio is the controller connection. Install the harness alone
%% before declaring the trusted identities. The node has no shipped code
%% available by module lookup and no service until this bootstrap.
with_peer(Policy, Test) ->
    {ok, Peer, _} = peer:start_link(#{connection => standard_io,
                                      args => ["+S", "2"]}),
    try
        Os = peer:call(Peer, os, getpid, []),
        true = Os =/= os:getpid(),
        Store = filename:absname("store"),
        ok = peer:call(Peer, file, set_cwd, [Store]),
        [non_existing, non_existing, non_existing] =
            [peer:call(Peer, code, which, [M]) || M <- [rate, bill, checkout]],
        {module, placement_store} = peer:call(Peer, code, load_binary,
            [placement_store, "controller", bytes("placement_store.beam")]),
        {ok, _} = peer:call(Peer, gen_server, start,
            [{local, receiver}, placement_store, Policy, []]),
        Request = fun(Command) ->
            peer:call(Peer, gen_server, call, [receiver, Command])
        end,
        Test(Request)
    after peer:stop(Peer) end.

%% Compare the two independently loaded, hash-selected definitions with
%% the compiler's own transitive closure for the Wavelet composition.
compare(Dir, Req, Name, Id) ->
    true = code:soft_purge(checkout),
    {module, checkout} = code:load_binary(checkout, "oracle",
        bytes(Dir ++ "/checkout/checkout.beam")),
    lists:foreach(fun(N) ->
        Expected = checkout:call(N),
        {ok, Expected} = Req({execute, Name, Id, N})
    end, [-1234567, -8, -1, 0, 17, 1234567]),
    rejected = Req({execute, Name, Id, 9223372036854775807}).

run() ->
    {A, Old, OldBytes} = artifact("old/rate", rate, <<"Rate.adjust">>),
    {A, Old, OldBytes} = artifact("alias/rate", rate, <<"Rate.adjust">>),
    {B, New, NewBytes} = artifact("new/rate", rate, <<"Rate.adjust">>),
    {C, Bill, BillBytes} = artifact("bill", bill, <<"Bill.total">>),
    V1 = placement_store:closure([A, C]),
    V2 = placement_store:closure([B, C]),
    true = A =/= B andalso V1 =/= V2,
    Unlisted = placement_store:closure([C, A]),
    Triple = placement_store:closure([A, C, C]),
    Policy = {filename:absname("store"), #{A => Old, B => New, C => Bill},
              #{V1 => [A, C], V2 => [B, C], Triple => [A,C,C]},
              #{retail => #{V1=>true,V2=>true}, stable => #{V1=>true},
                weekly => #{Triple=>true}}},
    with_peer(Policy, fun(Q) ->
        [A, C] = Q({missing, V1}),
        denied = Q({publish, retail, empty, Unlisted}),
        denied = Q({offer, Unlisted, BillBytes}),
        denied = Q({publish, arbitrary, empty, V1}),
        unpinned = Q({execute, retail, V1, 17}),
        mismatch = Q({offer, A, NewBytes}),
        stored = Q({offer, A, OldBytes}),
        incomplete = Q({publish, retail, empty, V1}),
        unpinned = Q({execute, retail, V1, 17})
        %% Interrupt after only one complete dependency.
    end),
    with_peer(Policy, fun(Q) ->
        [C] = Q({missing, V1}),
        present = Q({offer, A, OldBytes}),
        mismatch = Q({offer, C, OldBytes}),
        stored = Q({offer, C, BillBytes}),
        published = Q({publish, retail, empty, V1}),
        published = Q({publish, stable, empty, V1}),
        compare("old", Q, retail, V1),
        incomplete = Q({publish, retail, V1, V2}),
        [B] = Q({missing, V2}),
        stored = Q({offer, B, NewBytes}),
        conflict = Q({publish, retail, empty, V2}),
        unpinned = Q({execute, retail, V2, 17}),
        {ok, 42} = Q({execute, retail, V1, 17})
        %% Interrupt with all new bytes present, before publication.
    end),
    with_peer(Policy, fun(Q) ->
        [] = Q({missing, V2}),
        {ok, 42} = Q({execute, retail, V1, 17}),
        published = Q({publish, retail, V1, V2})
        %% Simulate lost acknowledgment by retrying on a new peer.
    end),
    with_peer(Policy, fun(Q) ->
        present = Q({publish, retail, V1, V2}),
        conflict = Q({publish, retail, empty, V1}),
        unpinned = Q({execute, retail, V1, 17}),
        denied = Q({publish, stable, V1, V2}),
        denied = Q({execute, stable, V2, 17}),
        denied = Q({publish, retail, V2, Triple}),
        published = Q({publish, weekly, empty, Triple}),
        {ok, 84} = Q({execute, weekly, Triple, 17}),
        compare("new", Q, retail, V2),
        compare("old", Q, stable, V1),
        {ok, 44} = Q({execute, retail, V2, 17}),
        {ok, 42} = Q({execute, stable, V1, 17}),
        %% Deliberately corrupt a stored object without changing its path.
        Path = filename:join("store", binary:encode_hex(B)),
        ok = file:write_file(Path, OldBytes),
        incomplete = Q({execute, retail, V2, 17}),
        [B] = Q({missing, V2}),
        {ok, 42} = Q({execute, stable, V1, 17}),
        stored = Q({offer, B, NewBytes}),
        {ok, 44} = Q({execute, retail, V2, 17})
    end),
    io:format("Four BEAM peers: closure placement, interruption, pins, conflict and repair passed~n").
