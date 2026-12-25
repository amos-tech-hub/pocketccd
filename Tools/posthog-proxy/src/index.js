const UPSTREAM = "https://us.i.posthog.com";

export default {
  async fetch(request) {
    const url = new URL(request.url);
    if (url.pathname === "/health") {
      return new Response("ok", { status: 200 });
    }
    // Only forward PostHog ingestion endpoints to prevent open-proxy abuse.
    if (!url.pathname.startsWith("/capture") && !url.pathname.startsWith("/batch") && !url.pathname.startsWith("/e")) {
      return new Response("Not Found", { status: 404 });
    }
    const target = new URL(url.pathname + url.search, UPSTREAM);
    const headers = new Headers(request.headers);
    headers.set("host", "us.i.posthog.com");
    headers.delete("cf-connecting-ip");
    headers.delete("x-forwarded-for");

    const resp = await fetch(target.toString(), {
      method: request.method,
      headers,
      body: request.method === "GET" || request.method === "HEAD" ? undefined : request.body,
    });
    return new Response(resp.body, {
      status: resp.status,
      headers: {
        "content-type": resp.headers.get("content-type") || "application/json",
        "access-control-allow-origin": "*",
      },
    });
  },
};
