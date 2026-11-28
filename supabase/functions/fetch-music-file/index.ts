// Proxies a single file download from one of the music web search sources
// so the Flutter web app can fetch PDF/MIDI bytes without hitting the
// browser's CORS block (confirmed: direct `http.get`/`fetch` calls to
// these sites fail with "No 'Access-Control-Allow-Origin' header is
// present").
//
// Locked down to these specific (host, path prefix) pairs, so this can't
// be used as an open proxy for arbitrary URLs. IMSLP isn't listed here on
// purpose: its results are marked `downloadable: false` in
// search-swahili-music and the app never calls this for them.
const ALLOWED_SOURCES: { host: string; pathPrefix: string }[] = [
  { host: "www.swahilimusicnotes.com", pathPrefix: "/song/download/" },
  {
    host: "catholic-music-nota-14aa4fe.ingress-bonde.ewp.live",
    pathPrefix: "/wp-content/uploads/",
  },
];

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const reqUrl = new URL(req.url);
    let fileUrl = reqUrl.searchParams.get("url");

    if (!fileUrl && req.method === "POST") {
      const body = await req.json().catch(() => ({}));
      fileUrl = typeof body?.url === "string" ? body.url : null;
    }

    if (!fileUrl) {
      return new Response(
        JSON.stringify({ error: "Query parameter 'url' is required" }),
        {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    let parsed: URL;
    try {
      parsed = new URL(fileUrl);
    } catch {
      return new Response(JSON.stringify({ error: "Invalid url" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const isAllowed = ALLOWED_SOURCES.some(
      (s) => parsed.host === s.host && parsed.pathname.startsWith(s.pathPrefix),
    );
    if (!isAllowed) {
      return new Response(
        JSON.stringify({ error: "url is not an allowed download link" }),
        {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    const upstream = await fetch(parsed.toString(), {
      headers: {
        "User-Agent":
          "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 " +
          "(KHTML, like Gecko) Chrome/120.0 Safari/537.36",
      },
    });

    if (!upstream.ok) {
      return new Response(
        JSON.stringify({
          error: `Upstream request failed with status ${upstream.status}`,
        }),
        {
          status: 502,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    const bytes = await upstream.arrayBuffer();

    // Always application/octet-stream regardless of the real file type: the
    // Flutter client's functions_client only passes the response through as
    // raw bytes for this content type -- anything else gets UTF-8 decoded
    // as text, which would corrupt binary PDF/MIDI data.
    return new Response(bytes, {
      headers: { ...corsHeaders, "Content-Type": "application/octet-stream" },
    });
  } catch (error) {
    return new Response(
      JSON.stringify({
        error: error instanceof Error ? error.message : "Unknown error",
      }),
      {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      },
    );
  }
});
