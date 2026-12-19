import Anthropic from "@anthropic-ai/sdk";
import { zodOutputFormat } from "@anthropic-ai/sdk/helpers/zod";
import { z } from "zod";

import { buildUserMessage, capWords, SYSTEM_PROMPT } from "./prompt.ts";
import { MAX_BODY_BYTES, validateRecapRequest } from "./validate.ts";

export interface Env {
  ANTHROPIC_API_KEY: string; // set with `wrangler secret put`, never in a file
  RATE_LIMIT: KVNamespace;
  DAILY_LIMIT_PER_DEVICE: string; // vars are strings
  DAILY_LIMIT_GLOBAL: string;
}

// Small and cheap; recaps are short and only summarise given text.
const MODEL = "claude-haiku-5-5";

const RecapSchema = z.object({
  recap: z.string(),
  question: z.string(),
  answer: z.string(),
});

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8" },
  });
}

function fail(status: number, error: string, message: string): Response {
  return json(status, { error, message });
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (url.pathname !== "/recap") return fail(404, "not_found", "Not found.");
    if (request.method !== "POST") return fail(405, "method_not_allowed", "Use POST.");

    // Reject oversized bodies before reading them fully when the header is
    // present, and again after reading (the header can lie or be missing).
    const declared = Number(request.headers.get("content-length") ?? "0");
    if (declared > MAX_BODY_BYTES) return fail(413, "too_large", "Request too large.");
    const raw = await request.text();
    if (new TextEncoder().encode(raw).length > MAX_BODY_BYTES) {
      return fail(413, "too_large", "Request too large.");
    }

    let body: unknown;
    try {
      body = JSON.parse(raw);
    } catch {
      return fail(400, "bad_request", "Body must be JSON.");
    }
    const v = validateRecapRequest(body);
    if (!v.ok) return fail(v.status, v.error, v.message);
    const req = v.value;

    // --- Rate limits (KV). Per UTC day. KV isn't transactional, so two
    // simultaneous requests could both slip through; fine for 3/day.
    const day = new Date().toISOString().slice(0, 10);
    const deviceKey = `d:${req.deviceId}:${day}`;
    const globalKey = `g:${day}`;
    const perDevice = Number(env.DAILY_LIMIT_PER_DEVICE);
    const global = Number(env.DAILY_LIMIT_GLOBAL);
    const [usedDevice, usedGlobal] = await Promise.all([
      env.RATE_LIMIT.get(deviceKey).then((x) => Number(x ?? "0")),
      env.RATE_LIMIT.get(globalKey).then((x) => Number(x ?? "0")),
    ]);
    if (usedDevice >= perDevice) {
      return fail(
        429,
        "daily_limit",
        `You've used today's ${perDevice} recaps. Your progress is still saved; new recaps tomorrow.`,
      );
    }
    // Backstop so a script inventing deviceIds can't run up the bill.
    if (usedGlobal >= global) {
      return fail(429, "busy", "Recaps are busy today. Your progress is still saved; try tomorrow.");
    }

    // --- Model call
    const client = new Anthropic({ apiKey: env.ANTHROPIC_API_KEY, maxRetries: 1, timeout: 25_000 });
    let message;
    try {
      message = await client.messages.parse({
        model: MODEL,
        max_tokens: 2048,
        // Low effort: this is short summarisation, not reasoning-heavy.
        output_config: { effort: "low", format: zodOutputFormat(RecapSchema) },
        system: SYSTEM_PROMPT,
        messages: [{ role: "user", content: buildUserMessage(req) }],
      });
    } catch (e) {
      if (e instanceof Anthropic.RateLimitError) {
        return fail(503, "busy", "Recaps are busy right now. Try again in a minute.");
      }
      if (e instanceof Anthropic.APIError) {
        console.error("anthropic error", e.status, e.message);
        return fail(502, "upstream", "Couldn't make a recap right now. Try again later.");
      }
      throw e;
    }

    // Check stop_reason before reading content (refusal → empty/partial output).
    if (message.stop_reason === "refusal" || !message.parsed_output) {
      console.error("no recap", message.stop_reason);
      return fail(502, "no_recap", "Couldn't make a recap from these pages.");
    }
    const out = message.parsed_output;

    // Count only successful recaps, so errors don't eat the user's quota.
    // TTL 2 days: keys clean themselves up.
    await Promise.all([
      env.RATE_LIMIT.put(deviceKey, String(usedDevice + 1), { expirationTtl: 172800 }),
      env.RATE_LIMIT.put(globalKey, String(usedGlobal + 1), { expirationTtl: 172800 }),
    ]);

    return json(200, {
      recap: capWords(out.recap, 25),
      question: out.question.trim(),
      answer: capWords(out.answer, 15),
      remainingToday: Math.max(0, perDevice - usedDevice - 1),
    });
  },
} satisfies ExportedHandler<Env>;
