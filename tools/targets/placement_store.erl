%% This is the trusted, serial receiver for a dedicated BEAM peer. Its bootstrap
%% supplies metadata and permitted compositions, never executable bytes.
-module(placement_store).
-behaviour(gen_server).
-export([definition/3, closure/1, init/1, handle_call/3, handle_cast/2]).

digest(Term) ->
    crypto:hash(sha256, term_to_binary(Term, [deterministic])).

definition(Module, Manifest, Beam) ->
    digest({wavelet_definition_1, Module, Manifest, Beam}).
closure(Ids) ->
    digest({wavelet_chain_1, Ids}).

%% The caller is trusted to select the store directory, target modules,
%% manifests, compositions and authorized pins. Each name has its own
%% allowlist. Never intern atoms from requests or use them as raw paths.
init({Directory, Definitions, Plans, Pins}) ->
    true = filelib:is_dir(Directory),
    true = lists:all(fun({Id, {Module, Manifest}}) ->
        is_binary(Id) andalso byte_size(Id) =:= 32 andalso
        is_atom(Module) andalso is_binary(Manifest) andalso
        maps:get(<<"signature">>,json:decode(Manifest)) =:= <<"Int Int">>
    end, maps:to_list(Definitions)),
    true = lists:all(fun({Name, Allowed}) ->
        is_atom(Name) andalso
        re:run(atom_to_list(Name), "^[a-z][a-z0-9_]{0,63}\\z",
               [{capture,none}]) =:= match andalso
        is_map(Allowed) andalso map_size(Allowed)>0 andalso
        lists:all(fun(K) -> maps:is_key(K, Plans) end, maps:keys(Allowed))
    end, maps:to_list(Pins)),
    true = lists:all(fun({Id, Stages}) ->
        Id =:= closure(Stages) andalso Stages =/= [] andalso
            lists:all(fun(D) -> maps:is_key(D, Definitions) end, Stages)
    end, maps:to_list(Plans)),
    {ok, {Directory, Definitions, Plans, Pins}}.

handle_call(Command, _From, State) ->
    {reply, run(Command, State), State}.

handle_cast(_, State) -> {noreply, State}.

path(Dir, Id) -> filename:join(Dir, binary:encode_hex(Id)).
pin(Dir, Name) -> filename:join(Dir, "pin-" ++ atom_to_list(Name)).

%% Only verified, complete definitions and pins are visible. A stray part
%% from a stopped transfer can be overwritten by the next authorized copy.
write(Path, Bytes) ->
    Part = <<(iolist_to_binary(Path))/binary, ".part">>,
    ok = file:write_file(Part, Bytes, [sync]),
    ok = file:rename(Part, Path).

resolve(Name, {Dir, _, Plans, _}) ->
    case file:read_file(pin(Dir, Name)) of
        {error, enoent} -> empty;
        {ok, Id} when is_map_key(Id, Plans) -> Id;
        _ -> damaged
    end.

read(Id, {Dir, Definitions, _, _}) ->
    {Module, Manifest} = maps:get(Id, Definitions),
    case file:read_file(path(Dir, Id)) of
        {ok, Bytes} ->
            case definition(Module, Manifest, Bytes) of
                Id -> {Module, Bytes};
                _ -> missing
            end;
        _ -> missing
    end.

run({offer, Id, Bytes}, {Dir, Definitions, _, _} = State)
  when is_map_key(Id, Definitions), is_binary(Bytes) ->
    {Module, Manifest} = maps:get(Id, Definitions),
    case definition(Module, Manifest, Bytes) of
        Id ->
            case read(Id, State) of
                missing -> ok = write(path(Dir, Id), Bytes), stored;
                _ -> present
            end;
        _ -> mismatch
    end;
run({missing, Id}, {_, _, Plans, _} = State) when is_map_key(Id, Plans) ->
    [D || D <- maps:get(Id, Plans), read(D, State) =:= missing];
run({publish, Name, Old, New}, {Dir, _, _, Pins} = State)
  when is_map_key(New, map_get(Name, Pins)) ->
    case {resolve(Name, State), run({missing, New}, State)} of
        {New, []} -> present;
        {Old, []} -> ok = write(pin(Dir, Name), New), published;
        {Old, _} -> incomplete;
        _ -> conflict
    end;
run({execute, Name, Expected, N}, {_, _, Plans, Pins} = State)
  when is_map_key(Expected, map_get(Name, Pins)),
       is_integer(N) ->
    case resolve(Name, State) of
        Expected ->
            Code = [read(D, State) || D <- maps:get(Expected, Plans)],
            case lists:member(missing, Code) of
                true -> incomplete;
                false -> execute(Code, N)
            end;
        _ -> unpinned
    end;
run(_, _) -> denied.

%% The generated export checks scalar width and arithmetic itself. One
%% serialized call installs only the exact verified buffers it read.
execute(Code, N) ->
    try
        {ok, lists:foldl(fun({Module, Bytes}, Input) ->
            true = code:soft_purge(Module),
            {module, Module} = code:load_binary(Module, "pinned", Bytes),
            Module:call(Input)
        end, N, Code)}
    catch
        error:wavelet_trap -> rejected
    end.
