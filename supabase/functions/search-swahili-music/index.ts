// Searches swahilimusicnotes.com server-side and returns matching songs
// with their PDF/MIDI download links as clean JSON.
//
// This exists because the site sends no CORS headers, so the Flutter web
// build can never call it directly from the browser (confirmed: requests
// from the running app failed with "Failed to fetch"). Running the fetch
// here, server-to-server, sidesteps that entirely.
//
// Site structure (confirmed by fetching the live site directly):
//   song page: https://www.swahilimusicnotes.com/wimbo/{slug}/{id}
//     -> download links shaped
//        /song/download/{id}/pdf/{file}.pdf
//        /song/download/{id}/midi/{file}.mid
//
// This originally used the site's own /search?q=<query> page as the data
// source, filtering its embedded results by title. That page turned out to
// be a dead end twice over:
//   1. Its "q" param does nothing server-side -- /search?q=<real term> and
//      /search?q=<nonsense> returned byte-identical HTML. The site filters
//      client-side in JS.
//   2. The HTML it does return only embeds a fixed catalog of 913 songs --
//      confirmed against sitemap.xml, which lists 65,898 individual
//      /wimbo/{slug}/{id} song pages. Real songs on the site (e.g.
//      "Wimbo Wangu") were simply never in that 913-song subset, so no
//      amount of tuning the title match or result cap could find them.
//
// Fix: index against sitemap.xml instead, which is the actual full catalog
// and needs no JS execution to read. It has no title text, only slugs, so
// candidates are matched by de-slugified substring match against the
// query, and the real display title comes from each candidate's detail
// page <h1> once fetched.

const BASE_URL = "https://www.swahilimusicnotes.com";
const SITEMAP_URL = `${BASE_URL}/sitemap.xml`;

// sitemap.xml is ~12MB; fetching and parsing 65k+ entries on every request
// would make every search slow. Cache it in module scope -- Supabase Edge
// Functions reuse the same Deno isolate across invocations while it stays
// warm, so this only pays the fetch cost occasionally rather than per
// request.
const SITEMAP_CACHE_TTL_MS = 6 * 60 * 60 * 1000;
let sitemapCache: SitemapSong[] | null = null;
let sitemapCacheAt = 0;

// The catalog has no relevance ranking, so a popular term can slug-match
// hundreds of songs. Fetching detail pages for every match isn't worth it,
// but slicing to the final result count *before* checking which matches
// actually have a download link under-returns badly -- confirmed against
// the old 913-song catalog: querying "mungu" returned only 9 results even
// though 89 songs matched, because most of the slots given to the top 10
// were spent on songs whose detail page had no parseable PDF/MIDI link.
// CANDIDATE_LIMIT gives the detail-page check a wider pool to draw from
// before the final MAX_RESULTS cut.
const CANDIDATE_LIMIT = 40;
const MAX_RESULTS = 25;

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};

interface SitemapSong {
  href: string;
  slug: string;
}

interface SongResult {
  title: string;
  sourceUrl: string;
  composer: string | null;
  pdfUrl: string | null;
  midiUrl: string | null;
}

function decodeHtmlEntities(text: string): string {
  return text
    .replace(/&amp;/g, "&")
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/\s+/g, " ")
    .trim();
}

async function fetchText(url: string): Promise<string> {
  const res = await fetch(url, {
    headers: {
      "User-Agent":
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 " +
        "(KHTML, like Gecko) Chrome/120.0 Safari/537.36",
    },
  });
  if (!res.ok) {
    throw new Error(`Request to ${url} failed with status ${res.status}`);
  }
  return await res.text();
}

async function getSitemapSongs(): Promise<SitemapSong[]> {
  const isStale = Date.now() - sitemapCacheAt > SITEMAP_CACHE_TTL_MS;
  if (sitemapCache && !isStale) return sitemapCache;

  const xml = await fetchText(SITEMAP_URL);
  const locPattern = /<loc>([^<]*\/wimbo\/([a-z0-9-]+)\/\d+)<\/loc>/gi;
  const seen = new Set<string>();
  const songs: SitemapSong[] = [];

  for (const match of xml.matchAll(locPattern)) {
    const href = match[1];
    if (seen.has(href)) continue;
    seen.add(href);
    songs.push({ href, slug: match[2] });
  }

  sitemapCache = songs;
  sitemapCacheAt = Date.now();
  return songs;
}

function extractDownloadLinks(
  html: string,
): { pdfUrl: string | null; midiUrl: string | null } {
  const pdfMatch = html.match(/(\/song\/download\/\d+\/pdf\/[^"'\s]+\.pdf)/i);
  const midiMatch = html.match(
    /(\/song\/download\/\d+\/midi\/[^"'\s]+\.mid)/i,
  );

  return {
    pdfUrl: pdfMatch ? new URL(pdfMatch[1], BASE_URL).toString() : null,
    midiUrl: midiMatch ? new URL(midiMatch[1], BASE_URL).toString() : null,
  };
}

function extractComposer(html: string): string | null {
  const match = html.match(
    /(?:Composer|Mtunzi)[^:<]*:?\s*<[^>]*>\s*([^<]+)</i,
  );
  return match ? decodeHtmlEntities(match[1]) : null;
}

function extractTitle(html: string): string | null {
  const match = html.match(/<h1[^>]*>([^<]+)<\/h1>/i);
  return match ? decodeHtmlEntities(match[1]) : null;
}

function titleCaseFromSlug(slug: string): string {
  return slug
    .split("-")
    .filter((word) => word.length > 0)
    .map((word) => word[0].toUpperCase() + word.slice(1))
    .join(" ");
}

async function fetchSongDetails(
  candidate: SitemapSong,
): Promise<SongResult | null> {
  try {
    const html = await fetchText(candidate.href);
    const { pdfUrl, midiUrl } = extractDownloadLinks(html);
    if (!pdfUrl && !midiUrl) return null;

    return {
      title: extractTitle(html) ?? titleCaseFromSlug(candidate.slug),
      sourceUrl: candidate.href,
      composer: extractComposer(html),
      pdfUrl,
      midiUrl,
    };
  } catch (_error) {
    // Skip songs whose detail page failed to load; the rest still return.
    return null;
  }
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const url = new URL(req.url);
    let query = url.searchParams.get("q");

    if (!query && req.method === "POST") {
      const body = await req.json().catch(() => ({}));
      query = typeof body?.q === "string" ? body.q : null;
    }

    if (!query || query.trim().length < 2) {
      return new Response(
        JSON.stringify({
          error: "Query parameter 'q' must be at least 2 characters",
        }),
        {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    const trimmedQuery = query.trim();
    const normalizedQuery = trimmedQuery.toLowerCase();

    const allSongs = await getSitemapSongs();
    const candidates = allSongs
      .filter((song) =>
        song.slug.replace(/-/g, " ").includes(normalizedQuery)
      )
      .slice(0, CANDIDATE_LIMIT);

    const detailResults = await Promise.all(
      candidates.map((candidate) => fetchSongDetails(candidate)),
    );

    const results = detailResults
      .filter((r): r is SongResult => r !== null)
      .slice(0, MAX_RESULTS);

    return new Response(JSON.stringify({ query: trimmedQuery, results }), {
      headers: { ...corsHeaders, "Content-Type": "application/json" },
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
