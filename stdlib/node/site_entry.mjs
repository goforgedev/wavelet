#!/usr/bin/env node
import * as app from './app.mjs'
import { run } from './site.mjs'
await run(app, new URL('../', import.meta.url), process.argv.slice(2))
