#!/usr/bin/env bash
set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
d=tests/resources/outbox
mkdir -p "$work/node_modules/outbox-fixture"
cp "$d/store.mjs" "$work/node_modules/outbox-fixture/"
cp "$d/producer-store.mjs" "$work/node_modules/outbox-fixture/"
"$1" web RequestProducer stdlib/resources/{receipts,request_identity}.rs.wvl \
    "${3:-stdlib/resources/producer.rs.wvl}" "$d/producer.rs.wvl" -o "$work/producer.mjs"
cp "$d/"{run,site,producer-site,producer-check,workers,resume}.mjs "$work/"
"$1" web DeliverySession stdlib/resources/{receipts,outbox,outbox_admission}.rs.wvl \
    "$d/port.rs.wvl" "${2:-$d/session.rs.wvl}" -o "$work/session.mjs"
(cd "$work"; node run.mjs; mkdir resumed; cd resumed; node ../resume.mjs)
