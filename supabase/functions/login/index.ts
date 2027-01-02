import { login } from "./handler.ts";

// Την καλεί όποιος δεν έχει συνδεθεί ακόμα (verify_jwt = false στο config.jsonc).
// Σκέτες κλήσεις χωρίς βιβλιοθήκες: μόνο ό,τι χρειάζεται το handler.ts.
const url = Deno.env.get("SUPABASE_URL")!;
const key = (keys: string, old: string): string => {
  const many = Deno.env.get(keys);
  return (many ? JSON.parse(many).default : undefined) ?? Deno.env.get(old)!;
};
const secret = key("SUPABASE_SECRET_KEYS", "SUPABASE_SERVICE_ROLE_KEY");
const open = key("SUPABASE_PUBLISHABLE_KEYS", "SUPABASE_ANON_KEY");

const post = async (path: string, apikey: string, body: unknown) => {
  const res = await fetch(url + path, {
    method: "POST",
    // τα παλιά κλειδιά είναι JWT και μπαίνουν και εδώ, τα καινούργια όχι
    headers: { apikey, "Content-Type": "application/json", ...(apikey.startsWith("ey") ? { Authorization: `Bearer ${apikey}` } : {}) },
    body: JSON.stringify(body),
  });
  const text = await res.text();
  return { ok: res.ok, status: res.status, data: text ? JSON.parse(text) : null };
};

const supabaseAdmin = {
  rpc(name: string, args: unknown) {
    const call = post(`/rest/v1/rpc/${name}`, secret, args);
    const result = call.then((r) => ({ data: r.data, error: r.ok ? null : { status: r.status } }));
    return Object.assign(result, {
      single: () => call.then((r) => ({ data: r.data?.[0], error: r.ok && r.data?.length === 1 ? null : { status: r.status } })),
    });
  },
};
const supabase = {
  auth: {
    async signInWithPassword(who: { email: string; password: string }) {
      const r = await post("/auth/v1/token?grant_type=password", open, who);
      return { data: { session: r.ok ? r.data : null }, error: r.ok ? null : { status: r.status } };
    },
  },
};

Deno.serve((req) => login(req, { supabase, supabaseAdmin }));
