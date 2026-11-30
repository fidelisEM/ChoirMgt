// Deletes the signed-in caller's own account. The user id always comes from
// the caller's verified token, never from the request, so nobody can delete
// anyone else. Needs migration 075.
//
// The auth user is "soft" deleted: Supabase scrubs and disables the login but
// keeps the row, so the database's ON DELETE CASCADE links never fire and
// choirs' attendance and money records survive.
//
// Deploy: supabase functions deploy delete-account
// SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are provided by Supabase.

import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function reply(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") return reply(405, { code: "method_not_allowed" });

  const admin = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false, autoRefreshToken: false } },
  );

  const token = (req.headers.get("Authorization") ?? "")
    .replace(/^Bearer\s+/i, "");
  const { data: auth, error: authError } = await admin.auth.getUser(token);
  if (authError || !auth.user) return reply(401, { code: "not_signed_in" });
  const userId = auth.user.id;

  const { error: dataError } = await admin.rpc("anonymize_account", {
    p_user: userId,
  });
  if (dataError) {
    // P0001 is a deliberate refusal; nothing was changed.
    if (dataError.code === "P0001") {
      const code = dataError.message === "last_super_admin"
        ? "last_super_admin"
        : "last_admin";
      return reply(409, { code });
    }
    console.error("anonymize_account failed", dataError);
    return reply(500, { code: "delete_failed" });
  }

  // Profile photos. A failure here must not leave the login usable.
  const folder = `profiles/${userId}`;
  const { data: files, error: listError } = await admin.storage
    .from("avatars")
    .list(folder);
  if (listError) console.error("listing avatars failed", listError);
  if (files?.length) {
    const { error } = await admin.storage
      .from("avatars")
      .remove(files.map((f) => `${folder}/${f.name}`));
    if (error) console.error("removing avatars failed", error);
  }

  // true = soft delete. A hard delete would cascade into choir records.
  const { error: deleteError } = await admin.auth.admin.deleteUser(
    userId,
    true,
  );
  if (deleteError) {
    // The person is still signed in and can simply try again.
    console.error("deleteUser failed", deleteError);
    return reply(500, { code: "delete_failed" });
  }

  return reply(200, { code: "deleted" });
});
