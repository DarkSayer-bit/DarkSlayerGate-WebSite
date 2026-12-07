import { Hono } from "hono";
import { secureHeaders } from "hono/secure-headers";

type Bindings = {
  ASSETS: Fetcher;
};

const app = new Hono<{ Bindings: Bindings }>();

// Security headers applied to all responses
app.use(
  "*",
  secureHeaders({
    contentSecurityPolicy: {
      defaultSrc: ["'self'"],
      scriptSrc: ["'self'"],
      styleSrc: ["'self'"],
      imgSrc: ["'self'", "data:"],
      connectSrc: ["'self'"],
      objectSrc: ["'none'"],
      frameAncestors: ["'none'"],
      baseUri: ["'self'"],
      formAction: ["'self'"],
    },
    strictTransportSecurity: "max-age=31536000; includeSubDomains; preload",
    xFrameOptions: "DENY",
    xContentTypeOptions: "nosniff",
    referrerPolicy: "strict-origin-when-cross-origin",
  })
);

// Dynamic API: health check
app.get("/api/health", (c) => {
  return c.json({
    ok: true,
    service: "darkslayer-website",
    timestamp: new Date().toISOString(),
  });
});

// Dynamic API: contact form handler with basic input validation
app.post("/api/contact", async (c) => {
  const contentLength = Number(c.req.header("content-length") ?? 0);
  if (contentLength > 16_384) {
    return c.json({ ok: false, error: "Payload too large" }, 413);
  }

  let body: unknown;
  try {
    body = await c.req.json();
  } catch {
    return c.json({ ok: false, error: "Invalid JSON body" }, 400);
  }

  if (typeof body !== "object" || body === null) {
    return c.json({ ok: false, error: "Invalid request payload" }, 400);
  }

  const { name, email, message } = body as Record<string, unknown>;
  if (
    typeof name !== "string" ||
    typeof email !== "string" ||
    typeof message !== "string"
  ) {
    return c.json({ ok: false, error: "Missing required fields" }, 400);
  }

  const trimmedName = name.trim();
  const trimmedEmail = email.trim();
  const trimmedMessage = message.trim();

  if (
    trimmedName.length < 2 ||
    trimmedName.length > 100 ||
    !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(trimmedEmail) ||
    trimmedMessage.length < 5 ||
    trimmedMessage.length > 2000
  ) {
    return c.json({ ok: false, error: "Invalid field values" }, 400);
  }

  // TODO: Add Cloudflare Turnstile verification & D1/Email persistence here
  console.log(
    JSON.stringify({
      event: "contact_submission",
      nameLength: trimmedName.length,
      timestamp: new Date().toISOString(),
    })
  );

  return c.json({
    ok: true,
    message: "Message reçu avec succès.",
  });
});

// Serve static assets from ./public for all non-API routes.
// The assets response has immutable headers: copy it so the security headers
// middleware can add CSP/HSTS. Unknown paths get the branded 404 page.
app.all("*", async (c) => {
  if (c.req.path.startsWith("/api/")) {
    return c.json({ ok: false, error: "Not found" }, 404);
  }
  const asset = await c.env.ASSETS.fetch(c.req.raw);
  if (asset.status === 404) {
    const lang = c.req.path.startsWith("/fr") ? "/fr/404" : "/404";
    const page = await c.env.ASSETS.fetch(new URL(lang, c.req.url));
    return new Response(page.body, {
      status: 404,
      headers: { "content-type": "text/html; charset=utf-8" },
    });
  }
  return new Response(asset.body, asset);
});

export default app;
