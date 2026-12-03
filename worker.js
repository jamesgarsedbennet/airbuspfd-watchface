const MODELS = [
  "epix2",
  "epix2pro42mm",
  "epix2pro47mm",
  "epix2pro51mm",
  "fenix847mm",
  "fr165",
  "fr165m",
  "fr265",
  "fr965",
  "venu3",
  "vivoactive5",
  "vivoactive6",
];

const MODEL_SET = new Set(MODELS);

const BOT_RE =
  /(?:bot|crawler|crawl|spider|slurp|bingpreview|facebookexternal|linkedinbot|twitterbot|slackbot|discordbot|telegrambot|whatsapp|applebot|semrush|ahrefs|dotbot|bytespider|gptbot|claudebot|amazonbot|yandex|baiduspider|duckduckbot|ia_archiver)/i;

function modelFromPath(pathname) {
  const m = pathname.match(/^\/downloads\/AirbusPFD-([A-Za-z0-9]+)\.prg$/);
  if (!m) return null;
  return MODEL_SET.has(m[1]) ? m[1] : null;
}

function shouldCount(request) {
  if (request.method !== "GET") return false;
  const purpose = request.headers.get("Purpose") || request.headers.get("Sec-Purpose") || "";
  if (/\bprefetch\b/i.test(purpose)) return false;
  const range = request.headers.get("Range");
  if (range && !/^bytes=0-(\d+)?$/i.test(range.trim())) return false;
  const ua = request.headers.get("User-Agent") || "";
  if (!ua || BOT_RE.test(ua)) return false;
  return true;
}

async function increment(env, model) {
  await env.DB.batch([
    env.DB.prepare(
      "INSERT INTO counts (key, n) VALUES (?, 1) ON CONFLICT(key) DO UPDATE SET n = n + 1"
    ).bind(model),
    env.DB.prepare(
      "INSERT INTO counts (key, n) VALUES ('total', 1) ON CONFLICT(key) DO UPDATE SET n = n + 1"
    ),
  ]);
}

function json(body, status) {
  return new Response(JSON.stringify(body), {
    status: status || 200,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store",
    },
  });
}

async function stats(env) {
  const models = Object.fromEntries(MODELS.map((id) => [id, 0]));
  let total = 0;
  try {
    const { results } = await env.DB.prepare("SELECT key, n FROM counts").all();
    for (const row of results || []) {
      const n = Number(row.n) || 0;
      if (row.key === "total") total = n;
      else if (Object.prototype.hasOwnProperty.call(models, row.key)) models[row.key] = n;
    }
  } catch (err) {
    return json({ error: "unavailable" }, 503);
  }
  return json({ total, models });
}

function withNoStore(res) {
  const headers = new Headers(res.headers);
  headers.set("Cache-Control", "private, no-store");
  headers.set("CDN-Cache-Control", "no-store");
  return new Response(res.body, {
    status: res.status,
    statusText: res.statusText,
    headers,
  });
}

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);

    if (url.pathname === "/api/stats") {
      if (request.method === "HEAD") {
        return new Response(null, {
          headers: {
            "content-type": "application/json; charset=utf-8",
            "cache-control": "no-store",
          },
        });
      }
      if (request.method !== "GET") {
        return new Response("Method Not Allowed", {
          status: 405,
          headers: { Allow: "GET, HEAD" },
        });
      }
      return stats(env);
    }

    if (url.pathname.startsWith("/downloads/") && url.pathname.endsWith(".prg")) {
      const res = await env.ASSETS.fetch(request);
      const model = modelFromPath(url.pathname);
      if (res.ok && model && shouldCount(request)) {
        ctx.waitUntil(
          increment(env, model).catch((err) => {
            console.log("count failed", String(err && err.message ? err.message : err));
          })
        );
      }
      return withNoStore(res);
    }

    return env.ASSETS.fetch(request);
  },
};
