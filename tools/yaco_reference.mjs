#!/usr/bin/env node
// Build the reference table that pins our Swift port to YACO's own code.
//
// Runs the scaling and quality functions straight out of OrnaCodex's src/utils/assess.ts
// (MIT, Copyright (c) 2024-2026 67au, https://github.com/67au/OrnaCodex) over a grid of inputs and
// writes the results. Tests/GogglesCoreTests reads the table and checks every row against the port.
//
// Usage:
//   gh api repos/67au/OrnaCodex/contents/src/utils/assess.ts -q .content | base64 -d > local/assess.ts
//   tools/yaco_reference.mjs local/assess.ts [Tests/GogglesCoreTests/Fixtures/yaco_reference.json]
//
// Rows are [base, level, bossScaling (0/1), quality, stat, recoveredQuality, celestial (0/1)].
// YACO's getItemQuality has no celestial case, so celestial rows carry -1 as recoveredQuality.

import { readFileSync, writeFileSync, mkdirSync } from 'node:fs'
import { execFileSync } from 'node:child_process'
import { dirname } from 'node:path'
import { stripTypeScriptTypes } from 'node:module'
import { fileURLToPath } from 'node:url'

const usage = 'usage: yaco_reference.mjs <assess.ts> [output.json]'
const flag = process.argv.slice(2).find((argument) => argument.startsWith('-'))
if (flag) {
  const asksForHelp = process.argv.includes('-h') || process.argv.includes('--help')
  console[asksForHelp ? 'log' : 'error'](usage)
  process.exit(asksForHelp ? 0 : 2)
}

const [source, asked = 'Tests/GogglesCoreTests/Fixtures/yaco_reference.json'] = process.argv.slice(2)
if (!source) {
  console.error(usage)
  process.exit(2)
}

let output
try {
  const guard = fileURLToPath(new URL('guard_write.sh', import.meta.url))
  output = execFileSync(guard, [asked], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'inherit'] }).replace(/\n$/, '')
} catch {
  process.exit(1)
}

// Only the pure functions are needed; the rest of the file depends on the web app.
function slice(text, from, to) {
  const start = text.indexOf(from)
  const end = text.indexOf(to, start)
  if (start < 0 || end < 0) throw new Error(`cannot find "${from}" … "${to}" in ${source}`)
  return text.slice(start, end)
}
const text = readFileSync(source, 'utf8')
const code = stripTypeScriptTypes(
  slice(text, 'function getBaseDelta', 'const anguishedSkipKeySet') +
    slice(text, 'const APPROXIMATION_MAX_DEEP', 'export function getAdditionalSlots'),
).replaceAll('export function', 'function')
const { getUpgradedStat, getItemQuality } = new Function(`${code}; return { getUpgradedStat, getItemQuality }`)()

const rows = []
for (const base of [7, 43, 90, 131, 175, 216, 280, 1200, -5, -8, -10, -12, -20, -150]) {
  for (const level of [1, 2, 5, 10, 11, 12, 13]) {
    for (const boss of [0, 1]) {
      for (let quality = 70; quality <= 200; quality += 5) {
        const stat = getUpgradedStat(base, level, quality, boss === 1)
        rows.push([base, level, boss, quality, stat, getItemQuality(stat, base, level, boss === 1), 0])
      }
    }
  }
}
for (const base of [43, 131, 280, 1200, -150]) {
  for (const level of [1, 5, 10, 11, 13, 15, 20]) {
    for (let quality = 70; quality <= 200; quality += 5) {
      rows.push([base, level, 0, quality, getUpgradedStat(base, level, quality, false, true), -1, 1])
    }
  }
}
mkdirSync(dirname(output), { recursive: true })
writeFileSync(output, JSON.stringify({ source: 'OrnaCodex src/utils/assess.ts, MIT, 67au', rows }) + '\n')
console.log(`${rows.length} rows written to ${output}`)
