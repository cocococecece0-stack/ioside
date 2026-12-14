#!/usr/bin/env node
/**
 * Isolated remote execution runtime for NEXUS AI.
 * Run this on a Linux/macOS machine you control, then point the iOS app's
 * Terminal → Remote Runtime at http://<host>:<port>.
 *
 * Node >= 20, no npm dependencies.
 */
import http from 'node:http'
import { spawn } from 'node:child_process'
import path from 'node:path'
import os from 'node:os'

const PORT = Number(process.env.PORT || 8788)
const TOKEN = process.env.NEXUS_RUNTIME_TOKEN || ''
const ROOT = path.resolve(process.env.NEXUS_RUNTIME_ROOT || path.join(os.homedir(), 'nexus-workspace'))

const ALLOWED = new Set([
  'ls', 'pwd', 'cat', 'find', 'grep', 'echo', 'git', 'node', 'python3',
  'swift', 'xcodebuild', 'npm', 'bash', 'mkdir', 'touch', 'cp', 'mv', 'rm'
])

function json(res, status, obj) {
  res.writeHead(status, {
    'Content-Type': 'application/json',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': '*',
    'Access-Control-Allow-Methods': 'POST, OPTIONS'
  })
  res.end(JSON.stringify(obj))
}

function resolveCwd(value) {
  const candidate = path.resolve(value && value.length ? value : ROOT)
  if (candidate !== ROOT && !candidate.startsWith(ROOT + path.sep)) return null
  return candidate
}

const server = http.createServer((req, res) => {
  if (req.method === 'OPTIONS') return json(res, 204, {})
  if (req.url !== '/execute' || req.method !== 'POST') return json(res, 404, { error: 'not found' })
  if (TOKEN && req.headers.authorization !== `Bearer ${TOKEN}`) return json(res, 401, { error: 'unauthorized' })

  const chunks = []
  req.on('data', c => chunks.push(c))
  req.on('end', () => {
    let body
    try { body = JSON.parse(Buffer.concat(chunks).toString('utf8')) }
    catch { return json(res, 400, { error: 'invalid JSON' }) }

    // No shell: split on whitespace and pass argv directly. This prevents
    // command chaining and injection through metacharacters.
    const parts = String(body.command || '').trim().split(/\s+/).filter(Boolean)
    if (!parts.length) return json(res, 400, { error: 'empty command' })
    if (!ALLOWED.has(parts[0])) return json(res, 403, { error: `command not allowed: ${parts[0]}` })
    const cwd = resolveCwd(body.cwd)
    if (!cwd) return json(res, 403, { error: 'cwd outside workspace' })

    const child = spawn(parts[0], parts.slice(1), { cwd, env: { ...process.env }, stdio: ['ignore', 'pipe', 'pipe'] })
    let output = ''
    const append = buf => {
      if (output.length < 200_000) output += buf.toString('utf8')
    }
    child.stdout.on('data', append)
    child.stderr.on('data', append)
    child.on('error', error => json(res, 200, { output: `error: ${error.message}`, exitCode: -1, command: body.command }))
    child.on('close', code => json(res, 200, { output, exitCode: code ?? -1, command: body.command }))
    setTimeout(() => child.kill('SIGKILL'), 120_000).unref()
  })
})

server.listen(PORT, '0.0.0.0', () => {
  console.log(`NEXUS runtime listening on http://0.0.0.0:${PORT}`)
  console.log(`Workspace root: ${ROOT}`)
  console.log(`Token: ${TOKEN ? 'configured' : 'NOT SET (development only)'}`)
})
