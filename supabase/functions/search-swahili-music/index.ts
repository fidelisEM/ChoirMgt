// Searches swahilimusicnotes.com, IMSLP and KATOLIKI MUZIKI NOTA (KMN)
// server-side and returns matching songs with their PDF/MIDI download
// links as clean JSON.
//
// This exists because neither site sends CORS headers, so the Flutter web
// build can never call them directly from the browser (confirmed: requests
// from the running app failed with "Failed to fetch"). Running the fetch
// here, server-to-server, sidesteps that entirely.
//
// IMSLP results are flagged `downloadable: false`. IMSLP deliberately gates
// every file behind a copyright-disclaimer page the person must accept
// themselves (confirmed: fetching a resolved file URL server-side returns
// that HTML disclaimer, not the PDF bytes, even with a normal browser
// User-Agent) -- its copyright status varies by country, so the site
// requires a human to confirm it before downloading. The app only opens
// IMSLP results in the browser for the person to accept that themselves;
// it never fetches or stores the bytes on their behalf.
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
  source: "swahilimusicnotes" | "imslp" | "kmn";
  // false only for IMSLP (see the file header); the app must not try to
  // fetch and store these bytes itself.
  downloadable: boolean;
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
      source: "swahilimusicnotes",
      downloadable: true,
    };
  } catch (_error) {
    // Skip songs whose detail page failed to load; the rest still return.
    return null;
  }
}

// ----------------------------------------------------------------- IMSLP --
//
// IMSLP runs on MediaWiki. Its Special:Search HTML page is behind a
// Cloudflare bot check, but api.php is not (confirmed live) -- it's the
// officially supported programmatic interface, not a scrape of the HTML.
//
// A work's file(s) aren't in the search result itself: resolving one takes
// two more calls per candidate --
//   1. action=parse&prop=wikitext on the work page, to read the
//      `|File Name 1=...` entries the {{#fte:imslpfile}} template embeds
//      (confirmed shape by fetching a real work page's wikitext).
//   2. action=query&prop=imageinfo on that File: title, to resolve the
//      actual file URL (confirmed: this returns a real
//      //imslp.org/images/.../*.pdf URL; the title alone doesn't give one).
// Kept to a small candidate count since that's two extra requests each.

const IMSLP_API = "https://imslp.org/api.php";
const IMSLP_CANDIDATE_LIMIT = 8;

interface ImslpSearchHit {
  title: string;
}

async function imslpApi(params: Record<string, string>): Promise<any> {
  const url = new URL(IMSLP_API);
  for (const [key, value] of Object.entries(params)) {
    url.searchParams.set(key, value);
  }
  const text = await fetchText(url.toString());
  return JSON.parse(text);
}

// IMSLP work titles are consistently "Work Title (Composer Name)"; no
// extra fetch is needed just to split them.
function splitImslpTitle(title: string): { work: string; composer: string | null } {
  const match = title.match(/^(.*)\s\(([^()]+)\)$/);
  if (!match) return { work: title, composer: null };
  return { work: match[1].trim(), composer: match[2].trim() };
}

async function fetchImslpFileUrl(fileName: string): Promise<string | null> {
  try {
    const data = await imslpApi({
      action: "query",
      titles: `File:${fileName}`,
      prop: "imageinfo",
      iiprop: "url",
      format: "json",
    });
    const pages = data?.query?.pages ?? {};
    const page = Object.values(pages)[0] as any;
    const url = page?.imageinfo?.[0]?.url;
    return typeof url === "string" ? new URL(url, IMSLP_API).toString() : null;
  } catch (_error) {
    return null;
  }
}

async function fetchImslpResult(hit: ImslpSearchHit): Promise<SongResult | null> {
  try {
    const data = await imslpApi({
      action: "parse",
      page: hit.title,
      prop: "wikitext",
      format: "json",
    });
    const wikitext: string = data?.parse?.wikitext?.["*"] ?? "";
    // The first `File Name N=...pdf` under the FILES section is the main
    // score; later numbered entries are usually parts, engraving sources
    // or other formats, which this doesn't need.
    const fileMatch = wikitext.match(/File Name \d*\s*=\s*([^\n|]+\.pdf)/i);
    if (!fileMatch) return null;

    const pdfUrl = await fetchImslpFileUrl(fileMatch[1].trim());
    if (!pdfUrl) return null;

    const { work, composer } = splitImslpTitle(hit.title);
    return {
      title: work,
      sourceUrl: `https://imslp.org/wiki/${encodeURIComponent(hit.title.replace(/ /g, "_"))}`,
      composer,
      pdfUrl,
      midiUrl: null,
      source: "imslp",
      downloadable: false,
    };
  } catch (_error) {
    return null;
  }
}

async function searchImslp(query: string): Promise<SongResult[]> {
  try {
    const data = await imslpApi({
      action: "query",
      list: "search",
      srsearch: query,
      srlimit: String(IMSLP_CANDIDATE_LIMIT),
      format: "json",
    });
    const hits: ImslpSearchHit[] = data?.query?.search ?? [];
    const results = await Promise.all(hits.map(fetchImslpResult));
    return results.filter((r): r is SongResult => r !== null);
  } catch (_error) {
    // IMSLP being unreachable shouldn't take the other source down with it.
    return [];
  }
}

// ------------------------------------------------------------------ KMN --
//
// KATOLIKI MUZIKI NOTA: a Swahili Catholic sheet-music site. Third-party,
// not ours. Its WordPress search (`?s=`) genuinely filters server-side
// (confirmed: different queries return different byte counts and
// matching song links, unlike swahilimusicnotes' search page) and its PDFs
// are plain `/wp-content/uploads/...` files with no auth or bot-check in
// front of them (confirmed with a direct fetch).
//
// NOTE: this was found at a WP Engine staging address
// (ingress-bonde.ewp.live), not the site's own domain. That kind of URL is
// usually temporary -- if searches here start failing, check whether the
// site has moved to a real domain and update KMN_BASE_URL.
//
// Each song page embeds a MusicComposition JSON-LD block
// (<script type="application/ld+json" class="rank-math-schema">) with
// structured name/composer/file fields -- far steadier to read than
// scraping visible HTML, so that's the only thing parsed from the page.

const KMN_BASE_URL = "https://catholic-music-nota-14aa4fe.ingress-bonde.ewp.live";
const KMN_CANDIDATE_LIMIT = 15;

function extractJsonLd(html: string): any[] {
  const out: any[] = [];
  const pattern =
    /<script type="application\/ld\+json"[^>]*>([\s\S]*?)<\/script>/gi;
  for (const match of html.matchAll(pattern)) {
    try {
      const parsed = JSON.parse(match[1]);
      const graph = Array.isArray(parsed?.["@graph"])
        ? parsed["@graph"]
        : [parsed];
      out.push(...graph);
    } catch (_error) {
      // Some blocks on this site aren't valid JSON on their own; skip them.
    }
  }
  return out;
}

async function fetchKmnResult(href: string): Promise<SongResult | null> {
  try {
    const html = await fetchText(href);
    const graph = extractJsonLd(html);
    const entry = graph.find((n) => n?.["@type"] === "MusicComposition");
    const pdfUrl = entry?.associatedMedia?.contentUrl;
    if (typeof pdfUrl !== "string" || !pdfUrl.endsWith(".pdf")) return null;

    return {
      title: typeof entry.name === "string" ? entry.name : href,
      sourceUrl: href,
      composer: typeof entry.composer?.name === "string"
        ? entry.composer.name
        : null,
      pdfUrl,
      midiUrl: null,
      source: "kmn",
      downloadable: true,
    };
  } catch (_error) {
    return null;
  }
}

async function searchKmn(query: string): Promise<SongResult[]> {
  try {
    const url = `${KMN_BASE_URL}/?s=${encodeURIComponent(query)}`;
    const html = await fetchText(url);
    // The '.' in KMN_BASE_URL must be escaped, or it matches any character
    // in the regex instead of a literal dot.
    const escapedBase = KMN_BASE_URL.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    const hrefPattern = new RegExp(
      `href="(${escapedBase}/nota/[a-z0-9-]+/)"`,
      "gi",
    );
    const seen = new Set<string>();
    for (const match of html.matchAll(hrefPattern)) {
      seen.add(match[1]);
    }
    const candidates = Array.from(seen).slice(0, KMN_CANDIDATE_LIMIT);
    const results = await Promise.all(candidates.map(fetchKmnResult));
    return results.filter((r): r is SongResult => r !== null);
  } catch (_error) {
    // KMN being unreachable shouldn't take the other sources down with it.
    return [];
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

    // All three sources run together, and none's failure holds up the
    // others (searchImslp, searchKmn and fetchSongDetails already swallow
    // their own errors).
    const [swahiliResults, imslpResults, kmnResults] = await Promise.all([
      Promise.all(candidates.map((candidate) => fetchSongDetails(candidate))),
      searchImslp(trimmedQuery),
      searchKmn(trimmedQuery),
    ]);

    // Capped separately, not after merging: a popular Swahili term alone
    // can fill MAX_RESULTS (confirmed up to 89 matches for one word), which
    // would otherwise push every IMSLP/KMN result out before it's even seen.
    const results = [
      ...swahiliResults.filter((r): r is SongResult => r !== null).slice(
        0,
        MAX_RESULTS,
      ),
      ...imslpResults,
      ...kmnResults,
    ];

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
