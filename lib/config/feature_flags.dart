/// Whether the music library offers "Search the web" (finding songs on
/// swahilimusicnotes.com through the `search-swahili-music` and
/// `fetch-music-file` Edge Functions). Off unless the build is given
/// `MUSIC_WEB_SEARCH=true`, because it only works when those functions are
/// deployed to the Supabase project and the site can be reached.
const bool musicWebSearchEnabled = bool.fromEnvironment('MUSIC_WEB_SEARCH');
