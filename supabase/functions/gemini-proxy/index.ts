import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const CORS_HEADERS: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const ALLOWED_MODELS = [
  "gemini-flash-lite-latest",
  "gemini-3.5-flash-lite",
  "gemini-3.8-flash",
  "gemini-3.6-flash",
];

const MAX_BODY_BYTES = 6 * 1024 * 1024;
const RATE_WINDOW_MS = 10 * 60 * 1000;
const RATE_MAX_REQUESTS = 45;
const KEY_CACHE_TTL_MS = 5 * 60 * 1000;

const rateBuckets = new Map<string, { count: number; resetAt: number }>();
let cachedKeys: string[] = [];
let keysLoadedAt = 0;
let roundRobinIdx = 0;

function jsonResponse(
  body: unknown,
  status = 200,
  extraHeaders: Record<string, string> = {},
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...CORS_HEADERS,
      "Content-Type": "application/json",
      ...extraHeaders,
    },
  });
}

function extractCallerKey(req: Request): string {
  const auth = req.headers.get("authorization") ?? "";
  if (auth.toLowerCase().startsWith("bearer ")) {
    const token = auth.slice(7).trim();
    const parts = token.split(".");
    if (parts.length === 3) {
      try {
        const padded = parts[1].replace(/-/g, "+").replace(/_/g, "/");
        const payloadJson = atob(
          padded + "=".repeat((4 - (padded.length % 4)) % 4),
        );
        const payload = JSON.parse(payloadJson) as Record<string, unknown>;
        const role = payload.role;
        const sub = payload.sub;
        if (
          typeof sub === "string" &&
          sub.length > 0 &&
          role !== "anon"
        ) {
          return `user:${sub}`;
        }
      } catch {
        // Ignore malformed JWT and fall back to client IP
      }
    }
  }

  const forwarded = req.headers.get("x-forwarded-for") ?? "";
  const ip = forwarded.split(",")[0]?.trim() ||
    req.headers.get("cf-connecting-ip")?.trim() ||
    "anonymous";
  return `ip:${ip}`;
}

function checkRateLimit(callerKey: string): {
  allowed: boolean;
  retryAfterSec: number;
} {
  const now = Date.now();
  if (rateBuckets.size > 5000) {
    for (const [k, v] of rateBuckets.entries()) {
      if (v.resetAt <= now) rateBuckets.delete(k);
    }
  }

  const entry = rateBuckets.get(callerKey);
  if (!entry || entry.resetAt <= now) {
    rateBuckets.set(callerKey, { count: 1, resetAt: now + RATE_WINDOW_MS });
    return { allowed: true, retryAfterSec: 0 };
  }

  if (entry.count >= RATE_MAX_REQUESTS) {
    const retryAfterSec = Math.max(
      1,
      Math.ceil((entry.resetAt - now) / 1000),
    );
    return { allowed: false, retryAfterSec };
  }

  entry.count += 1;
  return { allowed: true, retryAfterSec: 0 };
}

async function loadActiveGeminiKeys(): Promise<string[]> {
  const now = Date.now();
  if (cachedKeys.length > 0 && now - keysLoadedAt < KEY_CACHE_TTL_MS) {
    return cachedKeys;
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL")?.trim() ?? "";
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")?.trim() ?? "";

  if (supabaseUrl && serviceKey) {
    try {
      const admin = createClient(supabaseUrl, serviceKey, {
        auth: { persistSession: false, autoRefreshToken: false },
      });
      const { data, error } = await admin
        .from("ai_api_keys")
        .select("api_key")
        .eq("is_active", true)
        .order("created_at", { ascending: true });

      if (!error && Array.isArray(data)) {
        const fetched = data
          .map((r) => String(r?.api_key ?? "").trim())
          .filter((k) => k.length > 0);
        if (fetched.length > 0) {
          cachedKeys = fetched;
          keysLoadedAt = now;
          return cachedKeys;
        }
      }
    } catch (err) {
      console.error("gemini-proxy key load error:", err);
    }
  }

  const envFallback = Deno.env.get("GEMINI_API_KEY")?.trim() ?? "";
  if (envFallback.length > 0) {
    cachedKeys = [envFallback];
    keysLoadedAt = now;
    return cachedKeys;
  }

  return [];
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: CORS_HEADERS });
  }

  if (req.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }

  const apiKeyHeader = req.headers.get("apikey")?.trim() ?? "";
  const authHeader = req.headers.get("authorization")?.trim() ?? "";
  if (!apiKeyHeader && !authHeader) {
    return jsonResponse({ error: "Missing authorization headers" }, 401);
  }

  const contentLengthHeader = req.headers.get("content-length");
  if (contentLengthHeader) {
    const declaredSize = Number(contentLengthHeader);
    if (Number.isFinite(declaredSize) && declaredSize > MAX_BODY_BYTES) {
      return jsonResponse({ error: "Payload too large (max 6 MB)" }, 413);
    }
  }

  const rawText = await req.text();
  const byteLength = new TextEncoder().encode(rawText).byteLength;
  if (byteLength > MAX_BODY_BYTES) {
    return jsonResponse({ error: "Payload too large (max 6 MB)" }, 413);
  }

  const callerKey = extractCallerKey(req);
  const rate = checkRateLimit(callerKey);
  if (!rate.allowed) {
    return jsonResponse(
      {
        error:
          "Przekroczono limit zapytań AI. Odczekaj chwilę i spróbuj ponownie.",
      },
      429,
      { "Retry-After": String(rate.retryAfterSec) },
    );
  }

  let parsed: Record<string, unknown>;
  try {
    parsed = JSON.parse(rawText) as Record<string, unknown>;
  } catch {
    return jsonResponse({ error: "Invalid JSON body" }, 400);
  }

  const requestBody = (
    parsed.requestBody && typeof parsed.requestBody === "object"
      ? parsed.requestBody
      : parsed.contents
      ? parsed
      : null
  ) as Record<string, unknown> | null;

  if (!requestBody || !Array.isArray(requestBody.contents)) {
    return jsonResponse(
      { error: "Missing Gemini requestBody with contents" },
      400,
    );
  }

  const requestedModels = Array.isArray(parsed.models)
    ? parsed.models.filter(
        (m): m is string =>
          typeof m === "string" && ALLOWED_MODELS.includes(m),
      )
    : [];
  const modelsToTry =
    requestedModels.length > 0 ? requestedModels : ALLOWED_MODELS;

  const keys = await loadActiveGeminiKeys();
  if (keys.length === 0) {
    return jsonResponse(
      { error: "Brak aktywnych kluczy Gemini API na serwerze." },
      503,
    );
  }

  const serializedBody = JSON.stringify(requestBody);
  let lastStatus = 502;
  let lastErrorText = "Upstream Gemini API error";

  for (const model of modelsToTry) {
    for (let k = 0; k < keys.length; k++) {
      const key = keys[(roundRobinIdx + k) % keys.length];
      const url =
        `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${encodeURIComponent(key)}`;

      const controller = new AbortController();
      const timer = setTimeout(() => controller.abort(), 25000);
      try {
        const upstream = await fetch(url, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: serializedBody,
          signal: controller.signal,
        });
        clearTimeout(timer);

        if (upstream.ok) {
          roundRobinIdx = (roundRobinIdx + k + 1) % keys.length;
          const upstreamText = await upstream.text();
          return new Response(upstreamText, {
            status: 200,
            headers: {
              ...CORS_HEADERS,
              "Content-Type": "application/json",
            },
          });
        }

        lastStatus = upstream.status;
        lastErrorText = await upstream.text();

        if (upstream.status === 429) {
          continue;
        }
        if (upstream.status === 503 || upstream.status === 500) {
          break;
        }
        break;
      } catch (err) {
        clearTimeout(timer);
        lastStatus = 504;
        lastErrorText = String(err);
        break;
      }
    }
  }

  return jsonResponse(
    {
      error: "Nie udało się uzyskać odpowiedzi z API Gemini.",
      upstreamStatus: lastStatus,
      detail: lastErrorText.slice(0, 500),
    },
    lastStatus >= 400 && lastStatus < 600 ? lastStatus : 502,
  );
});
