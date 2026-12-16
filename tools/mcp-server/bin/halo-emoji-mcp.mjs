#!/usr/bin/env node
// Minimal zero-dependency stdio JSON-RPC 2.0 MCP server for Halo Emoji AI authoring (ADR-0029, ADR-0030).
import { createInterface } from 'node:readline';
import { TOOL_DEFINITIONS, callTool } from '../src/tools.mjs';

const send = (msg) => process.stdout.write(JSON.stringify(msg) + '\n');

const rl = createInterface({ input: process.stdin, crlfDelay: Infinity });
rl.on('line', (line) => {
  const trimmed = line.trim();
  if (!trimmed) return;
  let req;
  try {
    req = JSON.parse(trimmed);
  } catch {
    return;
  }
  const { id, method, params } = req;
  if (id === undefined) return; // Notification — no response required.

  try {
    if (method === 'initialize') {
      send({
        jsonrpc: '2.0',
        id,
        result: {
          protocolVersion: '2024-11-05',
          capabilities: { tools: {} },
          serverInfo: { name: 'halo-emoji-mcp', version: '0.1.0' },
        },
      });
    } else if (method === 'tools/list') {
      send({ jsonrpc: '2.0', id, result: { tools: TOOL_DEFINITIONS } });
    } else if (method === 'tools/call') {
      const output = callTool(params?.name, params?.arguments ?? {});
      send({
        jsonrpc: '2.0',
        id,
        result: {
          content: [{ type: 'text', text: JSON.stringify(output, null, 2) }],
          isError: false,
        },
      });
    } else {
      send({ jsonrpc: '2.0', id, error: { code: -32601, message: `Method not found: ${method}` } });
    }
  } catch (err) {
    send({
      jsonrpc: '2.0',
      id,
      result: {
        content: [{ type: 'text', text: String(err?.message ?? err) }],
        isError: true,
      },
    });
  }
});
