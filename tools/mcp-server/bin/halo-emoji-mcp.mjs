#!/usr/bin/env node
// Minimal zero-dependency stdio JSON-RPC 2.0 MCP server for Halo Emoji AI authoring (ADR-0029, ADR-0030, ADR-0032).
import { createInterface } from 'node:readline';
import { TOOL_DEFINITIONS, ToolInputError, callTool, formatMcpContent, isKnownTool } from '../src/tools.mjs';

const SUPPORTED_PROTOCOLS = ['2025-11-25', '2025-06-18', '2025-03-26', '2024-11-05'];
const send = (msg) => process.stdout.write(JSON.stringify(msg) + '\n');
const rpcError = (id, code, message) => send({ jsonrpc: '2.0', id, error: { code, message } });

const rl = createInterface({ input: process.stdin, crlfDelay: Infinity });
rl.on('line', (line) => {
  const trimmed = line.trim();
  if (!trimmed) return;
  let req;
  try {
    req = JSON.parse(trimmed);
  } catch {
    rpcError(null, -32700, 'Parse error: each line must be one JSON-RPC message');
    return;
  }
  const { id, method, params } = req;
  if (id === undefined) return; // Notification — no response required.

  if (method === 'initialize') {
    const requested = params?.protocolVersion;
    send({
      jsonrpc: '2.0',
      id,
      result: {
        protocolVersion: SUPPORTED_PROTOCOLS.includes(requested) ? requested : SUPPORTED_PROTOCOLS[0],
        capabilities: { tools: {} },
        serverInfo: { name: 'halo-emoji-mcp', version: '0.2.0' },
        instructions: 'Halo Emoji recipe authoring. Discover (list_capabilities, get_recipe_schema, list_showcase_examples, get_reference_recipe), compose (patch_recipe), check (validate_recipe, fingerprint_recipe), evaluate (evaluate_recipe: plan, determinism, renders, gates, creative scores, diversity), refine (patch_recipe + compare_recipes), deliver (publish_recipe).',
      },
    });
  } else if (method === 'ping') {
    send({ jsonrpc: '2.0', id, result: {} });
  } else if (method === 'tools/list') {
    send({ jsonrpc: '2.0', id, result: { tools: TOOL_DEFINITIONS } });
  } else if (method === 'tools/call') {
    const name = params?.name;
    if (typeof name !== 'string' || !isKnownTool(name)) {
      rpcError(id, -32602, `Unknown tool: ${name}`);
      return;
    }
    try {
      const output = callTool(name, params?.arguments ?? {});
      const result = { content: formatMcpContent(name, output), isError: false };
      if (output && typeof output === 'object' && !Array.isArray(output)) result.structuredContent = output;
      else result.structuredContent = { items: output };
      send({ jsonrpc: '2.0', id, result });
    } catch (err) {
      // Tool execution and input errors go back as results with isError so the model can self-correct (MCP spec).
      const message = String(err?.message ?? err);
      send({
        jsonrpc: '2.0',
        id,
        result: {
          content: [{ type: 'text', text: message }],
          structuredContent: { error: message, details: err instanceof ToolInputError ? err.details : [] },
          isError: true,
        },
      });
    }
  } else {
    rpcError(id, -32601, `Method not found: ${method}`);
  }
});
